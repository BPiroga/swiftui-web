// CKSyncEngine in a browser: with no iCloud account, fetching and sending throw as every
// CloudKit request does, while the state keeps the app's pending changes, reports each change
// to the delegate as a state update, and comes back whole from what the app saved.
import Foundation
import Testing
import CloudKit

// On wasm the SDK's Foundation and WebFoundation both declare the JSON coders; CloudKit's are
// WebFoundation's.
#if os(WASI)
import WebFoundation
private typealias StateEncoder = WebFoundation.JSONEncoder
private typealias StateDecoder = WebFoundation.JSONDecoder
#else
private typealias StateEncoder = JSONEncoder
private typealias StateDecoder = JSONDecoder
#endif

/// A delegate that keeps the events it hears.
private actor EventLog: CKSyncEngineDelegate {
    private(set) var recorded: [CKSyncEngine.Event] = []

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        recorded.append(event)
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        nil
    }
}

@Suite struct SyncEngineTests {
    private let zone = CKRecordZone.ID(zoneName: "Notes")

    @Test func stateKeepsPendingChangesAndReportsThem() async throws {
        let log = EventLog()
        let engine = CKSyncEngine(.init(database: CKContainer(identifier: "iCloud.test").privateCloudDatabase,
                                        stateSerialization: nil, delegate: log))
        let first = CKRecord.ID(recordName: "first", zoneID: zone)
        let second = CKRecord.ID(recordName: "second", zoneID: zone)

        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zone))])
        engine.state.add(pendingRecordZoneChanges: [.saveRecord(first), .saveRecord(second), .saveRecord(first)])
        engine.state.remove(pendingRecordZoneChanges: [.saveRecord(second)])
        engine.state.add(pendingRecordZoneChanges: [.deleteRecord(second)])

        #expect(engine.state.pendingRecordZoneChanges == [.saveRecord(first), .deleteRecord(second)])
        #expect(engine.state.pendingDatabaseChanges == [.saveZone(CKRecordZone(zoneID: zone))])
        #expect(engine.state.zoneIDsWithUnfetchedServerChanges.isEmpty)

        await engine._waitForEvents()
        let events = await log.recorded
        let updates = events.compactMap { event -> CKSyncEngine.State.Serialization? in
            if case .stateUpdate(let update) = event { return update.stateSerialization }
            return nil
        }
        #expect(updates.count == 4)

        // The last saved state starts the next engine with the same pending changes.
        let saved = try StateEncoder().encode(try #require(updates.last))
        let restored = try StateDecoder().decode(CKSyncEngine.State.Serialization.self, from: saved)
        let next = CKSyncEngine(.init(database: engine.database, stateSerialization: restored, delegate: log))
        #expect(next.state.pendingRecordZoneChanges == [.saveRecord(first), .deleteRecord(second)])
        #expect(next.state.pendingDatabaseChanges.map(\.description) == ["saveZone(Notes)"])
    }

    @Test func theLastStateUpdateHoldsChangesMadeAtOnce() async throws {
        let log = EventLog()
        let engine = CKSyncEngine(.init(database: CKContainer(identifier: "iCloud.test").privateCloudDatabase,
                                        stateSerialization: nil, delegate: log))
        let zone = self.zone
        let ids = (0..<40).map { CKRecord.ID(recordName: "note\($0)", zoneID: zone) }
        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { engine.state.add(pendingRecordZoneChanges: [.saveRecord(id)]) }
            }
        }
        await engine._waitForEvents()
        let updates = await log.recorded.compactMap { event -> CKSyncEngine.State.Serialization? in
            if case .stateUpdate(let update) = event { return update.stateSerialization }
            return nil
        }
        #expect(updates.count == ids.count)
        // Whatever order the callers ran in, the update saved last restores all forty.
        let last: CKSyncEngine.State.Serialization = try #require(updates.last)
        let next = CKSyncEngine(.init(database: engine.database, stateSerialization: last, delegate: log))
        #expect(Set(next.state.pendingRecordZoneChanges) == Set(ids.map { .saveRecord($0) }))
    }

    @Test func fetchingAndSendingNeedAnAccount() async {
        let log = EventLog()
        let engine = CKSyncEngine(.init(database: CKContainer(identifier: "iCloud.test").privateCloudDatabase,
                                        stateSerialization: nil, delegate: log))
        await #expect(throws: CKError.self) { try await engine.fetchChanges() }
        await #expect(throws: CKError.self) { try await engine.sendChanges(.init(scope: .zoneIDs([zone]))) }
        do {
            try await engine.sendChanges()
            Issue.record("sending should throw")
        } catch {
            #expect((error as? CKError)?.code == .notAuthenticated)
        }
        await engine.cancelOperations()
    }

    @Test func batchesTakeRecordsFromTheProvider() async throws {
        let kept = CKRecord.ID(recordName: "kept", zoneID: zone)
        let missing = CKRecord.ID(recordName: "missing", zoneID: zone)
        let gone = CKRecord.ID(recordName: "gone", zoneID: zone)
        let made = await CKSyncEngine.RecordZoneChangeBatch(
            pendingChanges: [.saveRecord(kept), .saveRecord(missing), .deleteRecord(gone)],
            recordProvider: { id in id.recordName == "kept" ? CKRecord(recordType: "Note", recordID: id) : nil })
        let batch = try #require(made)
        #expect(batch.recordsToSave.map(\.recordID) == [kept])
        #expect(batch.recordIDsToDelete == [gone])
        #expect(!batch.atomicByZone)

        let empty = await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: [.saveRecord(missing)], recordProvider: { _ in nil })
        #expect(empty == nil)
    }

    @Test func scopesCoverWhatTheyName() {
        let other = CKRecordZone.ID(zoneName: "Other")
        let record = CKRecord.ID(recordName: "a", zoneID: zone)
        #expect(CKSyncEngine.SendChangesOptions.Scope.zoneIDs([zone]).contains(record))
        #expect(!CKSyncEngine.SendChangesOptions.Scope.allExcluding([zone]).contains(record))
        #expect(CKSyncEngine.SendChangesOptions.Scope.recordIDs([record]).contains(.deleteRecord(record)))
        #expect(CKSyncEngine.FetchChangesOptions.Scope.allExcluding([zone]).contains(other))
        #expect(CKSyncEngine.FetchChangesOptions().scope == .all)

        let group = CKOperationGroup()
        group.name = "Initial sync"
        group.expectedSendSize = .megabytes
        let options = CKSyncEngine.FetchChangesOptions(scope: .zoneIDs([zone]), operationGroup: group)
        #expect(options.operationGroup?.name == "Initial sync")
        #expect(CKOperationGroup.TransferSize(rawValue: 2) == .megabytes)
        #expect(CKSyncEngineAccountChangeType(rawValue: 1) == .signOut)

        let user = CKRecord.ID(recordName: "user")
        #expect(CKSyncEngine.Event.AccountChange.ChangeType.signIn(currentUser: user) == .signIn(currentUser: user))
        #expect(CKSyncEngine.SyncReason.manual != .scheduled)
    }
}
