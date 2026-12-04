import Foundation
import Testing
@testable import Draftiny

struct DraftStoreTests {
    private let store: DraftStore

    init() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DraftStoreTests-\(UUID().uuidString)", isDirectory: true)
        store = DraftStore(directory: dir)
    }

    @Test
    func aFreshStoreOpensOnAnEmptyPage() {
        #expect(store.loadDraft() == "")
        #expect(store.loadHistory().isEmpty)
    }

    @Test
    func theDraftSurvivesARelaunch() {
        store.saveDraft("hola\nmundo ✍️")
        let reopened = DraftStore(directory: store.draftURL.deletingLastPathComponent())
        #expect(reopened.loadDraft() == "hola\nmundo ✍️")
    }

    @Test
    func archivingPutsTheNewestPageFirst() {
        store.archive("first", date: Date(timeIntervalSince1970: 1))
        store.archive("second", date: Date(timeIntervalSince1970: 2))
        #expect(store.loadHistory().map(\.text) == ["second", "first"])
    }

    @Test
    func blankPagesAndRepeatsAreNotArchived() {
        #expect(store.archive("  \n ") == false)
        #expect(store.archive("same") == true)
        #expect(store.archive("same") == false)
        #expect(store.loadHistory().map(\.text) == ["same"])
    }

    @Test
    func historyIsCapped() {
        for i in 0..<(DraftStore.historyLimit + 5) { store.archive("page \(i)") }
        let history = store.loadHistory()
        #expect(history.count == DraftStore.historyLimit)
        #expect(history.first?.text == "page \(DraftStore.historyLimit + 4)")
    }

    @Test
    func removingAnEntryKeepsTheRest() {
        store.archive("keep")
        store.archive("drop")
        let drop = store.loadHistory()[0]
        store.removeHistoryEntry(id: drop.id)
        #expect(store.loadHistory().map(\.text) == ["keep"])
    }

    @Test
    func theMirrorGetsTheDraftAndOneFilePerHistoryEntry() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CloudMirror-\(UUID().uuidString)", isDirectory: true)
        let mirrored = DraftStore(
            directory: dir.appendingPathComponent("local"),
            mirror: CloudMirror(directory: dir.appendingPathComponent("cloud"))
        )
        let cloud = dir.appendingPathComponent("cloud")
        let history = cloud.appendingPathComponent(CloudMirror.historyFolder)

        mirrored.saveDraft("current page")
        mirrored.archive("Shopping list\nmilk", date: Date(timeIntervalSince1970: 1))
        mirrored.archive("a/b: notes", date: Date(timeIntervalSince1970: 2))

        let draft = try String(contentsOf: cloud.appendingPathComponent(CloudMirror.draftName), encoding: .utf8)
        #expect(draft == "current page")
        let names = CloudMirror.presentNames(in: history)
        #expect(names.count == 2)
        #expect(names.contains { $0.hasSuffix(" Shopping list milk.txt") })
        #expect(names.contains { $0.hasSuffix(" a-b- notes.txt") })

        let gone = try #require(mirrored.loadHistory().first { $0.text == "a/b: notes" })
        mirrored.removeHistoryEntry(id: gone.id)
        let left = CloudMirror.presentNames(in: history)
        #expect(left.count == 1)
        let text = try String(contentsOf: history.appendingPathComponent(left.first!), encoding: .utf8)
        #expect(text == "Shopping list\nmilk")
    }

    @Test
    func entriesFromTheSameSecondGetDistinctFiles() {
        let date = Date(timeIntervalSince1970: 5)
        let entries = [
            HistoryEntry(id: UUID(), date: date, text: "same"),
            HistoryEntry(id: UUID(), date: date, text: "same"),
        ]
        #expect(CloudMirror.fileNames(for: entries).count == 2)
    }

    @Test
    func placeholdersOfUndownloadedFilesCountAsPresent() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Placeholders-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data().write(to: dir.appendingPathComponent(".old page.txt.icloud"))
        try Data().write(to: dir.appendingPathComponent("new page.txt"))
        #expect(CloudMirror.presentNames(in: dir) == ["old page.txt", "new page.txt"])
    }

    @Test
    func historyPreviewCollapsesLinesAndSkipsBlankOnes() {
        #expect(HistoryPreview.title(for: "\n  Title  \n\nbody line\n") == "Title body line")
    }
}
