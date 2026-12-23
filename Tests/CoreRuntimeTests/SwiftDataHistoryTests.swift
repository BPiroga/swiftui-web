// SwiftData's history: every save that changes rows records a transaction of its inserts,
// updates and deletes, with the context's author and a token that orders it after the ones
// before it.
//
// What the tests prove: an insert, an update and a delete each come back as their own
// transaction, in order, with the changed model's identifier; an update names the properties it
// changed by the model's key paths; a delete's tombstone keeps the attribute values; a predicate
// on the token fetches only the later transactions; and `deleteHistory` removes what it selects.
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

@Model
final class HistoryNote {
    var title: String
    var count: Int
    init(title: String, count: Int) {
        self.title = title
        self.count = count
    }
}

@Suite(.serialized) struct SwiftDataHistoryTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: HistoryNote.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.autosaveEnabled = false
        context.author = "editor"
        return context
    }

    @Test func savesRecordInsertsUpdatesAndDeletes() throws {
        let context = try makeContext()
        let note = HistoryNote(title: "Groceries", count: 1)
        context.insert(note)
        try context.save()
        note.count = 2
        try context.save()
        let identifier = note.persistentModelID
        context.delete(note)
        try context.save()

        let transactions = try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>())
        #expect(transactions.count == 3)
        #expect(transactions.allSatisfy { $0.author == "editor" })
        #expect(transactions.map(\.transactionIdentifier) == transactions.map(\.transactionIdentifier).sorted())
        #expect(transactions[0].token < transactions[1].token)

        guard case .insert(let insert)? = transactions[0].changes.first else { Issue.record("no insert"); return }
        #expect(insert.changedPersistentIdentifier == identifier)

        guard case .update(let anyUpdate)? = transactions[1].changes.first,
              let update = anyUpdate as? DefaultHistoryUpdate<HistoryNote> else { Issue.record("no update"); return }
        #expect(update.updatedAttributes.map { $0 as AnyKeyPath } == [\HistoryNote.count as AnyKeyPath])

        guard case .delete(let anyDelete)? = transactions[2].changes.first,
              let delete = anyDelete as? DefaultHistoryDelete<HistoryNote> else { Issue.record("no delete"); return }
        #expect(delete.changedPersistentIdentifier == identifier)
        #expect(delete.tombstone[\HistoryNote.title] as? String == "Groceries")
        #expect(delete.tombstone[\HistoryNote.count] as? Int == 2)
    }

    @Test func aTokenPredicateFetchesLaterTransactionsAndDeleteTrims() throws {
        let context = try makeContext()
        let note = HistoryNote(title: "Plan", count: 0)
        context.insert(note)
        try context.save()
        let first = try #require(try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).last)
        note.title = "Plan B"
        try context.save()
        note.count = 5
        try context.save()

        let later = WebFoundation.Predicate<DefaultHistoryTransaction> { $0.token > first.token }
        #expect(try context.fetchHistory(HistoryDescriptor(predicate: later)).count == 2)

        var newestFirst = HistoryDescriptor<DefaultHistoryTransaction>(sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)])
        newestFirst.fetchLimit = 1
        let newest = try context.fetchHistory(newestFirst)
        #expect(newest.count == 1)
        #expect(newest.first?.transactionIdentifier == first.transactionIdentifier + 2)

        try context.deleteHistory(HistoryDescriptor<DefaultHistoryTransaction>(predicate: WebFoundation.Predicate { $0.token <= first.token }))
        #expect(try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).count == 2)
    }

    @Test @MainActor func aTokenSavedBeforeAReopenStillFindsLaterChanges() throws {
        // An app keeps its last token on disk and, next launch, fetches what changed after it
        // (review issue 963). History itself starts empty again, but the new transactions must
        // order after the saved token, or the first update after the reopen is missed.
        nonisolated(unsafe) var saved: [String: String] = [:]
        _ModelStore.Host.store = (load: { saved[$0] }, save: { name, json in saved[name] = json })
        defer { _ModelStore.Host.store = nil }
        let name = "history-reopen-\(Int.random(in: 0..<1_000_000))"
        func opened() throws -> ModelContext {
            let schema = Schema([HistoryNote.self])
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(name, schema: schema, isStoredInMemoryOnly: false)])
            let context = ModelContext(container)
            context.autosaveEnabled = false
            return context
        }
        let token: Data
        do {
            let context = try opened()
            context.insert(HistoryNote(title: "Draft", count: 1))
            try context.save()
            let last = try #require(try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).last)
            token = try JSONEncoder().encode(last.token)
        }
        let context = try opened()
        let note = try #require(try context.fetch(FetchDescriptor<HistoryNote>()).first)
        note.count = 2
        try context.save()
        let savedToken = try JSONDecoder().decode(DefaultHistoryToken.self, from: token)
        let later = try context.fetchHistory(HistoryDescriptor(predicate: WebFoundation.Predicate<DefaultHistoryTransaction> { $0.token > savedToken }))
        #expect(later.count == 1)
        guard case .update? = later.first?.changes.first else { Issue.record("no update after the reopen"); return }
    }

    @Test func aSaveWithNoChangesRecordsNothing() throws {
        let context = try makeContext()
        try context.save()
        #expect(try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).isEmpty)
    }
}
#endif
