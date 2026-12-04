import Foundation

/// One past draft, kept in the History list.
nonisolated struct HistoryEntry: Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var text: String
}

/// Persists the current draft and its History as plain files.
///
/// Launch speed is the whole point of the app, so the current draft is one
/// UTF-8 text file read synchronously before the first frame (a few hundred
/// microseconds), and History is a separate JSON file that launch never reads.
///
/// The type holds no mutable state, so it is safe to call from any thread.
/// Callers serialise writes on one queue (see `EditorViewController.writer`)
/// so read-modify-write History updates never interleave.
nonisolated final class DraftStore: Sendable {
    static let historyLimit = 200

    let draftURL: URL
    let historyURL: URL
    /// Where every save is copied for the Mac (iCloud Drive); nil keeps it local.
    let mirror: CloudMirror?

    init(directory: URL, mirror: CloudMirror? = nil) {
        draftURL = directory.appendingPathComponent("draft.txt")
        historyURL = directory.appendingPathComponent("history.json")
        self.mirror = mirror
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The app's own store, in Application Support (backed up, never purged),
    /// mirrored to iCloud Drive.
    static func appDefault() -> DraftStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DraftStore(
            directory: base.appendingPathComponent("Draftiny", isDirectory: true),
            mirror: .iCloudDrive()
        )
    }

    /// Copies the draft and all of History to the mirror. Run once per launch,
    /// off the main thread, so pages written before iCloud was reachable (or
    /// before the mirror existed) still reach the Mac.
    func syncMirror() {
        guard let mirror else { return }
        mirror.saveDraft(loadDraft())
        mirror.syncHistory(loadHistory())
    }

    // MARK: Draft

    func loadDraft() -> String {
        (try? String(contentsOf: draftURL, encoding: .utf8)) ?? ""
    }

    func saveDraft(_ text: String) {
        try? Data(text.utf8).write(to: draftURL, options: [.atomic])
        mirror?.saveDraft(text)
    }

    // MARK: History

    func loadHistory() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: historyURL) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    private func saveHistory(_ entries: [HistoryEntry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: historyURL, options: [.atomic])
        mirror?.syncHistory(entries)
    }

    /// Puts `text` at the top of History. Blank text, and text identical to the
    /// newest entry, are skipped so repeated clears don't pile up duplicates.
    @discardableResult
    func archive(_ text: String, date: Date = Date()) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        var entries = loadHistory()
        if entries.first?.text == text { return false }
        entries.insert(HistoryEntry(id: UUID(), date: date, text: text), at: 0)
        if entries.count > Self.historyLimit { entries.removeLast(entries.count - Self.historyLimit) }
        saveHistory(entries)
        return true
    }

    func removeHistoryEntry(id: UUID) {
        var entries = loadHistory()
        entries.removeAll { $0.id == id }
        saveHistory(entries)
    }
}
