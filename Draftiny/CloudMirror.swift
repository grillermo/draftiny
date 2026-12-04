import Foundation

/// Copies the draft and History into the app's iCloud Drive folder as plain
/// text files, so the Mac sees every page in Finder under iCloud Drive › Draftiny:
///
///     Draft.txt                                  the current page
///     History/2026-12-04 15.34.10 First line.txt one file per History entry
///
/// It is a one-way mirror: the local files in Application Support stay the
/// source of truth (launch never waits on iCloud), and every save rewrites the
/// mirror. Edits made to these files on the Mac are overwritten by the phone.
///
/// Resolving the iCloud container can block, so nothing happens at init: the
/// folder is looked up on the first write, which runs on the editor's writer
/// queue. When iCloud is off (or not signed in) every call is a no-op, and the
/// lookup is retried on the next write.
nonisolated final class CloudMirror: @unchecked Sendable {
    static let draftName = "Draft.txt"
    static let historyFolder = "History"

    private let resolveRoot: @Sendable () -> URL?
    private let lock = NSLock()
    private var root: URL?

    init(resolveRoot: @escaping @Sendable () -> URL?) {
        self.resolveRoot = resolveRoot
    }

    /// A mirror into a fixed folder (tests).
    convenience init(directory: URL) {
        self.init(resolveRoot: { directory })
    }

    /// The app's iCloud Drive folder: the Documents directory of the first
    /// ubiquity container in the entitlements, which Info.plist's
    /// NSUbiquitousContainers makes public as "Draftiny".
    static func iCloudDrive() -> CloudMirror {
        CloudMirror {
            FileManager.default.url(forUbiquityContainerIdentifier: nil)?
                .appendingPathComponent("Documents", isDirectory: true)
        }
    }

    private func folder() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        if root == nil, let url = resolveRoot() {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            root = url
        }
        return root
    }

    // MARK: Writing

    func saveDraft(_ text: String) {
        guard let root = folder() else { return }
        coordinatedWrite(Data(text.utf8), to: root.appendingPathComponent(Self.draftName))
    }

    /// Makes History/ hold exactly one file per entry: writes the missing ones,
    /// deletes files whose entry is gone. Entries never change once archived,
    /// so a file that already exists is left alone.
    func syncHistory(_ entries: [HistoryEntry]) {
        guard let root = folder() else { return }
        let dir = root.appendingPathComponent(Self.historyFolder, isDirectory: true)
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let wanted = Self.fileNames(for: entries)
        let present = Self.presentNames(in: dir)

        for name in present where wanted[name] == nil {
            coordinatedDelete(dir.appendingPathComponent(name))
        }
        for (name, entry) in wanted where !present.contains(name) {
            let url = dir.appendingPathComponent(name)
            coordinatedWrite(Data(entry.text.utf8), to: url)
            // Finder sorts by these, so a page carries the date it was archived.
            try? fm.setAttributes([.creationDate: entry.date, .modificationDate: entry.date], ofItemAtPath: url.path)
        }
    }

    // MARK: Names

    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter
    }()

    /// "2026-12-04 15.34.10 First words of the page.txt", unique per entry.
    static func fileNames(for entries: [HistoryEntry]) -> [String: HistoryEntry] {
        var names: [String: HistoryEntry] = [:]
        for entry in entries {
            let title = String(HistoryPreview.title(for: entry.text).prefix(40))
                .map { "/:\\".contains($0) ? "-" : $0 }
            let base = (stamp.string(from: entry.date) + " " + String(title))
                .trimmingCharacters(in: .whitespaces)
            var name = base + ".txt"
            var n = 2
            while names[name] != nil {
                name = "\(base) (\(n)).txt"
                n += 1
            }
            names[name] = entry
        }
        return names
    }

    /// The .txt names in `dir`. A file iCloud hasn't downloaded yet shows up
    /// as a ".Name.txt.icloud" placeholder; it counts as present.
    static func presentNames(in dir: URL) -> Set<String> {
        let listed = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        var names = Set<String>()
        for item in listed {
            var name = item
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                name = String(name.dropFirst().dropLast(".icloud".count))
            }
            if name.hasSuffix(".txt") { names.insert(name) }
        }
        return names
    }

    // MARK: File coordination

    // iCloud's daemon reads these files while it uploads them; coordinating
    // tells it a write is in progress so it never syncs half a file.

    private func coordinatedWrite(_ data: Data, to url: URL) {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { url in
            try? data.write(to: url, options: [.atomic])
        }
    }

    private func coordinatedDelete(_ url: URL) {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &error) { url in
            try? FileManager.default.removeItem(at: url)
        }
    }
}
