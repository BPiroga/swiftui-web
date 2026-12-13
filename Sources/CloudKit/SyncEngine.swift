// CKSyncEngine and operation groups. On iOS the sync engine keeps an app's records in step
// with iCloud: the app tells its state what changed, and the engine sends those changes and
// fetches others, reporting each step to its delegate as an event. The browser has no iCloud
// account, so fetching and sending throw `CKError.notAuthenticated`, as every CloudKit request
// does here. The state still works: it keeps the pending changes the app adds, and each change
// reaches the delegate as a state update, so an app that saves its state there keeps its
// pending changes across reloads and sends them once it runs where an account is signed in.
@_exported import WebFoundation

// MARK: - Operation groups

/// Operations that belong together, as the CloudKit console shows them.
open class CKOperationGroup: CustomStringConvertible, @unchecked Sendable {
    /// Roughly how much data the group sends or receives.
    public enum TransferSize: Int, Sendable {
        case unknown = 0, kilobytes, megabytes, tensOfMegabytes, hundredsOfMegabytes, gigabytes, tensOfGigabytes, hundredsOfGigabytes
    }

    /// A unique identifier of the group.
    public let operationGroupID: String = UUID().uuidString
    /// The configuration its operations start from.
    open var defaultConfiguration = CKOperation.Configuration()
    /// A name for the group in the console.
    open var name: String?
    /// How many items the group works on.
    open var quantity = 0
    open var expectedSendSize = TransferSize.unknown
    open var expectedReceiveSize = TransferSize.unknown

    public init() {}

    open var description: String { "<CKOperationGroup: \(name ?? operationGroupID)>" }
}

// MARK: - Sync engine

/// How a sync engine's account changed.
public enum CKSyncEngineAccountChangeType: Int, Sendable {
    case signIn = 0, signOut, switchAccounts
}

/// The kind of an event, as Objective-C code names it.
public enum CKSyncEngineEventType: Int, Sendable {
    case stateUpdate = 0, accountChange, fetchedDatabaseChanges, fetchedRecordZoneChanges, sentDatabaseChanges,
         sentRecordZoneChanges, willFetchChanges, willFetchRecordZoneChanges, didFetchRecordZoneChanges, didFetchChanges,
         willSendChanges, didSendChanges
}

/// Why the engine syncs, as Objective-C code names it.
public enum CKSyncEngineSyncReason: Int, Sendable {
    case scheduled = 0, manual
}

/// Why a zone went away, as Objective-C code names it.
public enum CKSyncEngineZoneDeletionReason: Int, Sendable {
    case deleted = 0, purged, encryptedDataReset
}

/// The kind of a pending record change, as Objective-C code names it.
public enum CKSyncEnginePendingRecordZoneChangeType: Int, Sendable {
    case saveRecord = 0, deleteRecord
}

/// The kind of a pending zone change, as Objective-C code names it.
public enum CKSyncEnginePendingDatabaseChangeType: Int, Sendable {
    case saveZone = 0, deleteZone
}

/// The app's side of a sync engine: it hears every event and gives the changes to send.
public protocol CKSyncEngineDelegate: AnyObject, Sendable {
    /// An event from the engine, such as a state update the app should save.
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async
    /// The next records to send, or nil when there are none.
    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch?
    /// Which changes to fetch next.
    func nextFetchChangesOptions(_ context: CKSyncEngine.FetchChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.FetchChangesOptions
}

extension CKSyncEngineDelegate {
    public func nextFetchChangesOptions(_ context: CKSyncEngine.FetchChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.FetchChangesOptions {
        context.options
    }
}

/// Keeps an app's records in step with one database.
public final class CKSyncEngine: CustomStringConvertible, @unchecked Sendable {
    /// What a sync engine works with.
    public struct Configuration: CustomStringConvertible, @unchecked Sendable {
        /// The database the engine syncs with.
        public var database: CKDatabase
        /// The state the app saved from the last state update, if any.
        public var stateSerialization: State.Serialization?
        /// The app's delegate (held weakly).
        public weak var delegate: (any CKSyncEngineDelegate)?
        /// Whether the engine syncs on its own schedule.
        public var automaticallySync = true
        /// The database subscription the engine uses, if not its own.
        public var subscriptionID: CKSubscription.ID?

        public init(database: CKDatabase, stateSerialization: State.Serialization?, delegate: any CKSyncEngineDelegate) {
            self.database = database
            self.stateSerialization = stateSerialization
            self.delegate = delegate
        }

        public var description: String {
            "<CKSyncEngine.Configuration: database=\(database.databaseScope), automaticallySync=\(automaticallySync)>"
        }
    }

    /// The database the engine syncs with.
    public let database: CKDatabase
    /// The changes waiting to be sent.
    public let state: State

    private weak var delegate: (any CKSyncEngineDelegate)?
    private let lock = NSLock()
    private var lastDelivery: Task<Void, Never>?

    public init(_ configuration: Configuration) {
        database = configuration.database
        delegate = configuration.delegate
        state = State(configuration.stateSerialization)
        state.engine = self
    }

    /// Fetches the changes in scope. With no iCloud account in the browser, this throws.
    public func fetchChanges(_ options: FetchChangesOptions = FetchChangesOptions()) async throws {
        throw CKError._signedOut
    }

    /// Sends the pending changes in scope. With no iCloud account in the browser, this throws.
    public func sendChanges(_ options: SendChangesOptions = SendChangesOptions()) async throws {
        throw CKError._signedOut
    }

    /// Cancels the engine's operations; none run here.
    public func cancelOperations() async {}

    public var description: String { "<CKSyncEngine: \(database.databaseScope)>" }

    /// Hands an event to the delegate, after the events posted before it.
    func post(_ event: Event) {
        post { _ in event }
    }

    /// Hands the delegate the state as it is when the update is delivered, not when it was
    /// posted, so that however callers on different threads interleave, the last update the
    /// delegate saves holds every change made before it.
    func postStateUpdate() {
        post { engine in .stateUpdate(Event.StateUpdate(stateSerialization: engine.state.serialization)) }
    }

    private func post(_ makeEvent: @escaping @Sendable (CKSyncEngine) -> Event) {
        lock.withLock {
            let previous = lastDelivery
            lastDelivery = Task { [weak self] in
                await previous?.value
                guard let self, let delegate = self.delegate else { return }
                await delegate.handleEvent(makeEvent(self), syncEngine: self)
            }
        }
    }

    /// Waits until the delegate has every event posted so far.
    package func _waitForEvents() async {
        let delivery = lock.withLock { lastDelivery }
        await delivery?.value
    }
}

// MARK: - State

extension CKSyncEngine {
    /// The changes the app has not sent yet.
    public final class State: CustomStringConvertible, @unchecked Sendable {
        /// The state, in a form the app saves and gives back to the next engine.
        public struct Serialization: Codable, CustomStringConvertible, Sendable {
            struct Zone: Codable, Hashable, Sendable {
                var zoneName: String
                var ownerName: String
                init(_ zoneID: CKRecordZone.ID) { zoneName = zoneID.zoneName; ownerName = zoneID.ownerName }
                var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: ownerName) }
            }
            struct RecordChange: Codable, Hashable, Sendable {
                var delete: Bool
                var recordName: String
                var zone: Zone
            }
            struct ZoneChange: Codable, Hashable, Sendable {
                var delete: Bool
                var zone: Zone
            }

            var recordChanges: [RecordChange]
            var zoneChanges: [ZoneChange]
            var hasPendingUntrackedChanges: Bool
            var unfetchedZones: [Zone]

            private enum CodingKeys: String, CodingKey {
                case recordChanges, zoneChanges, hasPendingUntrackedChanges, unfetchedZones
            }

            init(recordChanges: [RecordChange], zoneChanges: [ZoneChange], hasPendingUntrackedChanges: Bool, unfetchedZones: [Zone]) {
                self.recordChanges = recordChanges
                self.zoneChanges = zoneChanges
                self.hasPendingUntrackedChanges = hasPendingUntrackedChanges
                self.unfetchedZones = unfetchedZones
            }

            public init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                recordChanges = try container.decode([RecordChange].self, forKey: .recordChanges)
                zoneChanges = try container.decode([ZoneChange].self, forKey: .zoneChanges)
                hasPendingUntrackedChanges = try container.decode(Bool.self, forKey: .hasPendingUntrackedChanges)
                unfetchedZones = try container.decodeIfPresent([Zone].self, forKey: .unfetchedZones) ?? []
            }

            public func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(recordChanges, forKey: .recordChanges)
                try container.encode(zoneChanges, forKey: .zoneChanges)
                try container.encode(hasPendingUntrackedChanges, forKey: .hasPendingUntrackedChanges)
                try container.encode(unfetchedZones, forKey: .unfetchedZones)
            }

            public var description: String {
                "<CKSyncEngine.State.Serialization: \(recordChanges.count) record changes, \(zoneChanges.count) zone changes>"
            }
        }

        private let lock = NSLock()
        private var records: [PendingRecordZoneChange] = []
        private var zones: [PendingDatabaseChange] = []
        private var untracked = false
        private var unfetched: [CKRecordZone.ID] = []
        weak var engine: CKSyncEngine?

        init(_ serialization: Serialization?) {
            guard let serialization else { return }
            records = serialization.recordChanges.map { change in
                let id = CKRecord.ID(recordName: change.recordName, zoneID: change.zone.zoneID)
                return change.delete ? .deleteRecord(id) : .saveRecord(id)
            }
            zones = serialization.zoneChanges.map { change in
                change.delete ? .deleteZone(change.zone.zoneID) : .saveZone(CKRecordZone(zoneID: change.zone.zoneID))
            }
            untracked = serialization.hasPendingUntrackedChanges
            unfetched = serialization.unfetchedZones.map(\.zoneID)
        }

        /// The record changes waiting to be sent, in the order the app added them.
        public var pendingRecordZoneChanges: [PendingRecordZoneChange] { lock.withLock { records } }
        /// The zone changes waiting to be sent.
        public var pendingDatabaseChanges: [PendingDatabaseChange] { lock.withLock { zones } }
        /// Whether the app has changes it keeps track of itself.
        public var hasPendingUntrackedChanges: Bool {
            get { lock.withLock { untracked } }
            set {
                lock.withLock { untracked = newValue }
                changed()
            }
        }
        /// The zones with server changes not fetched yet: none, with nothing fetched here.
        public var zoneIDsWithUnfetchedServerChanges: [CKRecordZone.ID] { lock.withLock { unfetched } }

        /// Adds record changes to send, skipping ones already pending.
        public func add(pendingRecordZoneChanges: [PendingRecordZoneChange]) {
            lock.withLock {
                for change in pendingRecordZoneChanges where !records.contains(change) { records.append(change) }
            }
            changed()
        }

        /// Drops record changes, as after sending them.
        public func remove(pendingRecordZoneChanges: [PendingRecordZoneChange]) {
            lock.withLock { records.removeAll { pendingRecordZoneChanges.contains($0) } }
            changed()
        }

        /// Adds zone changes to send, skipping ones already pending.
        public func add(pendingDatabaseChanges: [PendingDatabaseChange]) {
            lock.withLock {
                for change in pendingDatabaseChanges where !zones.contains(change) { zones.append(change) }
            }
            changed()
        }

        /// Drops zone changes, as after sending them.
        public func remove(pendingDatabaseChanges: [PendingDatabaseChange]) {
            lock.withLock { zones.removeAll { pendingDatabaseChanges.contains($0) } }
            changed()
        }

        /// The state as the app saves it.
        var serialization: Serialization {
            lock.withLock {
                Serialization(
                    recordChanges: records.map { change in
                        switch change {
                        case .saveRecord(let id): return Serialization.RecordChange(delete: false, recordName: id.recordName, zone: .init(id.zoneID))
                        case .deleteRecord(let id): return Serialization.RecordChange(delete: true, recordName: id.recordName, zone: .init(id.zoneID))
                        }
                    },
                    zoneChanges: zones.map { change in
                        switch change {
                        case .saveZone(let zone): return Serialization.ZoneChange(delete: false, zone: .init(zone.zoneID))
                        case .deleteZone(let id): return Serialization.ZoneChange(delete: true, zone: .init(id))
                        }
                    },
                    hasPendingUntrackedChanges: untracked,
                    unfetchedZones: unfetched.map(Serialization.Zone.init))
            }
        }

        private func changed() {
            engine?.postStateUpdate()
        }

        public var description: String {
            lock.withLock { "<CKSyncEngine.State: \(records.count) pending record changes, \(zones.count) pending zone changes>" }
        }
    }

    /// A record to save or delete.
    public enum PendingRecordZoneChange: Hashable, CustomStringConvertible, Sendable {
        case saveRecord(CKRecord.ID)
        case deleteRecord(CKRecord.ID)

        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.saveRecord(let a), .saveRecord(let b)), (.deleteRecord(let a), .deleteRecord(let b)): return a == b
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .saveRecord(let id): hasher.combine(0); hasher.combine(id)
            case .deleteRecord(let id): hasher.combine(1); hasher.combine(id)
            }
        }

        public var description: String {
            switch self {
            case .saveRecord(let id): return "saveRecord(\(id.recordName))"
            case .deleteRecord(let id): return "deleteRecord(\(id.recordName))"
            }
        }
    }

    /// A zone to save or delete.
    public enum PendingDatabaseChange: Hashable, CustomStringConvertible, Sendable {
        case saveZone(CKRecordZone)
        case deleteZone(CKRecordZone.ID)

        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.saveZone(let a), .saveZone(let b)): return a.zoneID == b.zoneID
            case (.deleteZone(let a), .deleteZone(let b)): return a == b
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .saveZone(let zone): hasher.combine(0); hasher.combine(zone.zoneID)
            case .deleteZone(let id): hasher.combine(1); hasher.combine(id)
            }
        }

        public var description: String {
            switch self {
            case .saveZone(let zone): return "saveZone(\(zone.zoneID.zoneName))"
            case .deleteZone(let id): return "deleteZone(\(id.zoneName))"
            }
        }
    }
}

// MARK: - Batches, options and contexts

extension CKSyncEngine {
    /// The records the engine sends in one go.
    public struct RecordZoneChangeBatch: CustomStringConvertible, Sendable {
        public var recordsToSave: [CKRecord]
        public var recordIDsToDelete: [CKRecord.ID]
        /// Whether each zone's changes succeed or fail together.
        public var atomicByZone: Bool

        public init(recordsToSave: [CKRecord] = [], recordIDsToDelete: [CKRecord.ID] = [], atomicByZone: Bool = false) {
            self.recordsToSave = recordsToSave
            self.recordIDsToDelete = recordIDsToDelete
            self.atomicByZone = atomicByZone
        }

        /// A batch of the pending changes, with each record to save from `recordProvider`; a
        /// save whose record it does not give is left out. Nil when nothing is left.
        public init?(pendingChanges: [PendingRecordZoneChange], recordProvider: @Sendable (CKRecord.ID) async -> CKRecord?) async {
            var toSave: [CKRecord] = []
            var toDelete: [CKRecord.ID] = []
            for change in pendingChanges {
                switch change {
                case .saveRecord(let id): if let record = await recordProvider(id) { toSave.append(record) }
                case .deleteRecord(let id): toDelete.append(id)
                }
            }
            if toSave.isEmpty && toDelete.isEmpty { return nil }
            self.init(recordsToSave: toSave, recordIDsToDelete: toDelete)
        }

        public var description: String {
            "<RecordZoneChangeBatch: \(recordsToSave.count) to save, \(recordIDsToDelete.count) to delete>"
        }
    }

    /// Why the engine syncs.
    public enum SyncReason: Hashable, CustomStringConvertible, Sendable {
        /// On the engine's own schedule.
        case scheduled
        /// Because the app asked.
        case manual

        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.scheduled, .scheduled), (.manual, .manual): return true
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) { hasher.combine(self == .scheduled ? 0 : 1) }

        public var description: String { self == .scheduled ? "scheduled" : "manual" }
    }

    /// Which changes to fetch.
    public struct FetchChangesOptions: CustomStringConvertible, @unchecked Sendable {
        /// The zones a fetch covers.
        public enum Scope: Equatable, CustomStringConvertible, Sendable {
            case all
            case zoneIDs(Set<CKRecordZone.ID>)
            case allExcluding(Set<CKRecordZone.ID>)

            public static func == (lhs: Self, rhs: Self) -> Bool {
                switch (lhs, rhs) {
                case (.all, .all): return true
                case (.zoneIDs(let a), .zoneIDs(let b)), (.allExcluding(let a), .allExcluding(let b)): return a == b
                default: return false
                }
            }

            /// Whether the scope covers a zone.
            public func contains(_ zoneID: CKRecordZone.ID) -> Bool {
                switch self {
                case .all: return true
                case .zoneIDs(let zoneIDs): return zoneIDs.contains(zoneID)
                case .allExcluding(let zoneIDs): return !zoneIDs.contains(zoneID)
                }
            }

            public var description: String {
                switch self {
                case .all: return "all"
                case .zoneIDs(let zoneIDs): return "zoneIDs(\(zoneIDs.map(\.zoneName).sorted()))"
                case .allExcluding(let zoneIDs): return "allExcluding(\(zoneIDs.map(\.zoneName).sorted()))"
                }
            }
        }

        public var scope: Scope
        public var operationGroup: CKOperationGroup?
        /// Zones to fetch before the others.
        public var prioritizedZoneIDs: [CKRecordZone.ID] = []

        public init(scope: Scope = .all, operationGroup: CKOperationGroup? = nil) {
            self.scope = scope
            self.operationGroup = operationGroup
        }

        public var description: String { "<FetchChangesOptions: scope=\(scope)>" }
    }

    /// Which changes to send.
    public struct SendChangesOptions: CustomStringConvertible, @unchecked Sendable {
        /// The records a send covers.
        public enum Scope: Equatable, CustomStringConvertible, Sendable {
            case all
            case zoneIDs(Set<CKRecordZone.ID>)
            case allExcluding(Set<CKRecordZone.ID>)
            case recordIDs(Set<CKRecord.ID>)

            public static func == (lhs: Self, rhs: Self) -> Bool {
                switch (lhs, rhs) {
                case (.all, .all): return true
                case (.zoneIDs(let a), .zoneIDs(let b)), (.allExcluding(let a), .allExcluding(let b)): return a == b
                case (.recordIDs(let a), .recordIDs(let b)): return a == b
                default: return false
                }
            }

            /// Whether the scope covers a record.
            public func contains(_ recordID: CKRecord.ID) -> Bool {
                switch self {
                case .all: return true
                case .zoneIDs(let zoneIDs): return zoneIDs.contains(recordID.zoneID)
                case .allExcluding(let zoneIDs): return !zoneIDs.contains(recordID.zoneID)
                case .recordIDs(let recordIDs): return recordIDs.contains(recordID)
                }
            }

            /// Whether the scope covers a pending change.
            public func contains(_ pendingChange: PendingRecordZoneChange) -> Bool {
                switch pendingChange {
                case .saveRecord(let id), .deleteRecord(let id): return contains(id)
                }
            }

            public var description: String {
                switch self {
                case .all: return "all"
                case .zoneIDs(let zoneIDs): return "zoneIDs(\(zoneIDs.map(\.zoneName).sorted()))"
                case .allExcluding(let zoneIDs): return "allExcluding(\(zoneIDs.map(\.zoneName).sorted()))"
                case .recordIDs(let recordIDs): return "recordIDs(\(recordIDs.map(\.recordName).sorted()))"
                }
            }
        }

        public var scope: Scope
        public var operationGroup: CKOperationGroup?

        public init(scope: Scope = .all, operationGroup: CKOperationGroup? = nil) {
            self.scope = scope
            self.operationGroup = operationGroup
        }

        public var description: String { "<SendChangesOptions: scope=\(scope)>" }
    }

    /// Why and how the engine fetches.
    public struct FetchChangesContext: CustomStringConvertible, Sendable {
        public let reason: SyncReason
        public let options: FetchChangesOptions
        public var description: String { "<FetchChangesContext: \(reason), \(options)>" }
    }

    /// Why and how the engine sends.
    public struct SendChangesContext: CustomStringConvertible, Sendable {
        public let reason: SyncReason
        public let options: SendChangesOptions
        public var description: String { "<SendChangesContext: \(reason), \(options)>" }
    }
}

// MARK: - Events

extension CKSyncEngine {
    /// What the engine tells its delegate.
    public enum Event: CustomStringConvertible, Sendable {
        case stateUpdate(StateUpdate)
        case accountChange(AccountChange)
        case fetchedDatabaseChanges(FetchedDatabaseChanges)
        case fetchedRecordZoneChanges(FetchedRecordZoneChanges)
        case sentDatabaseChanges(SentDatabaseChanges)
        case sentRecordZoneChanges(SentRecordZoneChanges)
        case willFetchChanges(WillFetchChanges)
        case willFetchRecordZoneChanges(WillFetchRecordZoneChanges)
        case didFetchRecordZoneChanges(DidFetchRecordZoneChanges)
        case didFetchChanges(DidFetchChanges)
        case willSendChanges(WillSendChanges)
        case didSendChanges(DidSendChanges)

        public var description: String {
            switch self {
            case .stateUpdate(let event): return "stateUpdate(\(event))"
            case .accountChange(let event): return "accountChange(\(event))"
            case .fetchedDatabaseChanges(let event): return "fetchedDatabaseChanges(\(event))"
            case .fetchedRecordZoneChanges(let event): return "fetchedRecordZoneChanges(\(event))"
            case .sentDatabaseChanges(let event): return "sentDatabaseChanges(\(event))"
            case .sentRecordZoneChanges(let event): return "sentRecordZoneChanges(\(event))"
            case .willFetchChanges(let event): return "willFetchChanges(\(event))"
            case .willFetchRecordZoneChanges(let event): return "willFetchRecordZoneChanges(\(event))"
            case .didFetchRecordZoneChanges(let event): return "didFetchRecordZoneChanges(\(event))"
            case .didFetchChanges(let event): return "didFetchChanges(\(event))"
            case .willSendChanges(let event): return "willSendChanges(\(event))"
            case .didSendChanges(let event): return "didSendChanges(\(event))"
            }
        }

        /// The state changed: the app saves this to start its next engine from.
        public struct StateUpdate: CustomStringConvertible, Sendable {
            public let stateSerialization: State.Serialization
            public var description: String { "\(stateSerialization)" }
        }

        /// The iCloud account changed.
        public struct AccountChange: CustomStringConvertible, Sendable {
            public enum ChangeType: Equatable, CustomStringConvertible, Sendable {
                case signIn(currentUser: CKRecord.ID)
                case signOut(previousUser: CKRecord.ID)
                case switchAccounts(previousUser: CKRecord.ID, currentUser: CKRecord.ID)

                public static func == (lhs: Self, rhs: Self) -> Bool {
                    switch (lhs, rhs) {
                    case (.signIn(let a), .signIn(let b)), (.signOut(let a), .signOut(let b)): return a == b
                    case (.switchAccounts(let a, let b), .switchAccounts(let c, let d)): return a == c && b == d
                    default: return false
                    }
                }

                public var description: String {
                    switch self {
                    case .signIn: return "signIn"
                    case .signOut: return "signOut"
                    case .switchAccounts: return "switchAccounts"
                    }
                }
            }

            public let changeType: ChangeType
            public var description: String { "\(changeType)" }
        }

        /// Zones that changed on the server.
        public struct FetchedDatabaseChanges: CustomStringConvertible, Sendable {
            public struct Modification: Sendable { public let zoneID: CKRecordZone.ID }
            public struct Deletion: Sendable {
                public enum Reason: Sendable { case deleted, purged, encryptedDataReset }
                public let zoneID: CKRecordZone.ID
                public let reason: Reason
            }
            public let modifications: [Modification]
            public let deletions: [Deletion]
            public var description: String { "\(modifications.count) modified, \(deletions.count) deleted" }
        }

        /// Records that changed on the server.
        public struct FetchedRecordZoneChanges: CustomStringConvertible, Sendable {
            public struct Modification: Sendable { public let record: CKRecord }
            public struct Deletion: Sendable {
                public let recordID: CKRecord.ID
                public let recordType: CKRecord.RecordType
            }
            public let modifications: [Modification]
            public let deletions: [Deletion]
            public var description: String { "\(modifications.count) modified, \(deletions.count) deleted" }
        }

        /// What became of the zone changes the engine sent.
        public struct SentDatabaseChanges: CustomStringConvertible, Sendable {
            public struct FailedZoneSave: CustomStringConvertible, Sendable {
                public let zone: CKRecordZone
                public let error: CKError
                public var description: String { "\(zone.zoneID.zoneName): \(error.code)" }
            }
            public let savedZones: [CKRecordZone]
            public let failedZoneSaves: [FailedZoneSave]
            public let deletedZoneIDs: [CKRecordZone.ID]
            public let failedZoneDeletes: [CKRecordZone.ID: CKError]
            public var description: String { "\(savedZones.count) saved, \(failedZoneSaves.count) failed" }
        }

        /// What became of the record changes the engine sent.
        public struct SentRecordZoneChanges: CustomStringConvertible, Sendable {
            public struct FailedRecordSave: CustomStringConvertible, Sendable {
                public let record: CKRecord
                public let error: CKError
                public var description: String { "\(record.recordID.recordName): \(error.code)" }
            }
            public let savedRecords: [CKRecord]
            public let failedRecordSaves: [FailedRecordSave]
            public let deletedRecordIDs: [CKRecord.ID]
            public let failedRecordDeletes: [CKRecord.ID: CKError]
            public var description: String { "\(savedRecords.count) saved, \(failedRecordSaves.count) failed" }
        }

        public struct WillFetchChanges: CustomStringConvertible, Sendable {
            public let context: FetchChangesContext
            public var description: String { "\(context)" }
        }

        public struct WillFetchRecordZoneChanges: CustomStringConvertible, Sendable {
            public let zoneID: CKRecordZone.ID
            public var description: String { zoneID.zoneName }
        }

        public struct DidFetchRecordZoneChanges: CustomStringConvertible, Sendable {
            public let zoneID: CKRecordZone.ID
            public let error: CKError?
            public var description: String { zoneID.zoneName }
        }

        public struct DidFetchChanges: CustomStringConvertible, Sendable {
            public let context: FetchChangesContext
            public var description: String { "\(context)" }
        }

        public struct WillSendChanges: CustomStringConvertible, Sendable {
            public let context: SendChangesContext
            public var description: String { "\(context)" }
        }

        public struct DidSendChanges: CustomStringConvertible, Sendable {
            public let context: SendChangesContext
            public var description: String { "\(context)" }
        }
    }
}
