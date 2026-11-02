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
    func historyPreviewCollapsesLinesAndSkipsBlankOnes() {
        #expect(HistoryPreview.title(for: "\n  Title  \n\nbody line\n") == "Title body line")
    }
}
