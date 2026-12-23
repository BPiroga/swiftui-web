// SwiftData's history (iOS 18): each save records a transaction of what it inserted, updated
// and deleted, which `ModelContext.fetchHistory` reads back and `deleteHistory` trims.
//
// The store records the changes as it writes rows (`_ModelStore.put` and `remove`) and a save
// closes them into one transaction. History lives with the container's store for as long as the
// container is open; it is not written with the rows, so a relaunch starts with none. Transaction
// numbers still keep counting up across launches (each store's first number comes from the
// clock), so a token an app saved last launch orders before every transaction of this one and a
// `token > saved` fetch finds the changes made since.
import WebFoundation

// MARK: - Tokens

/// A position in a store's history: transactions after it are the ones that happened later.
public protocol HistoryToken: Comparable, Codable, Hashable, Identifiable, Sendable {
    associatedtype TokenType: Codable, Hashable, Sendable
    /// The identifier of the data store this token covers.
    var storeIdentifier: String { get }
    var tokenValue: TokenType? { get }
}

/// The token of the default store: the store's transaction number.
public struct DefaultHistoryToken: HistoryToken {
    public let storeIdentifier: String
    public let tokenValue: [String: Int64]?
    public var id: DefaultHistoryToken { self }
    init(storeIdentifier: String, transaction: Int64) {
        self.storeIdentifier = storeIdentifier
        tokenValue = [storeIdentifier: transaction]
    }
    var transaction: Int64 { tokenValue?[storeIdentifier] ?? 0 }
    public static func < (lhs: DefaultHistoryToken, rhs: DefaultHistoryToken) -> Bool { lhs.transaction < rhs.transaction }
}

// MARK: - Changes

/// An inserted model, as history records it.
public protocol HistoryInsert<Model>: Sendable {
    associatedtype Model: PersistentModel
    associatedtype ChangeIdentifier: Comparable, Hashable, Sendable
    associatedtype TransactionIdentifier: Comparable, Hashable, Sendable
    var changeIdentifier: ChangeIdentifier { get }
    var changedPersistentIdentifier: PersistentIdentifier { get }
    var transactionIdentifier: TransactionIdentifier { get }
}

/// An updated model, with the properties the save changed.
public protocol HistoryUpdate<Model>: Sendable {
    associatedtype Model: PersistentModel
    associatedtype ChangeIdentifier: Comparable, Hashable, Sendable
    associatedtype TransactionIdentifier: Comparable, Hashable, Sendable
    var changeIdentifier: ChangeIdentifier { get }
    var changedPersistentIdentifier: PersistentIdentifier { get }
    var transactionIdentifier: TransactionIdentifier { get }
    var updatedAttributes: [PartialKeyPath<Model> & Sendable] { get }
}

/// A deleted model, with the values history kept of it.
public protocol HistoryDelete<Model>: Sendable {
    associatedtype Model: PersistentModel
    associatedtype ChangeIdentifier: Comparable, Hashable, Sendable
    associatedtype TransactionIdentifier: Comparable, Hashable, Sendable
    var changeIdentifier: ChangeIdentifier { get }
    var changedPersistentIdentifier: PersistentIdentifier { get }
    var transactionIdentifier: TransactionIdentifier { get }
    var tombstone: HistoryTombstone<Model> { get }
}

/// One change of a transaction.
public enum HistoryChange: Sendable {
    case insert(any HistoryInsert)
    case update(any HistoryUpdate)
    case delete(any HistoryDelete)

    /// The model the change is about.
    public var changedPersistentIdentifier: PersistentIdentifier {
        switch self {
        case .insert(let change): return change.changedPersistentIdentifier
        case .update(let change): return change.changedPersistentIdentifier
        case .delete(let change): return change.changedPersistentIdentifier
        }
    }
}

public struct DefaultHistoryInsert<Model: PersistentModel>: HistoryInsert, Hashable {
    public let changeIdentifier: Int64
    public let changedPersistentIdentifier: PersistentIdentifier
    public let transactionIdentifier: Int64
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.changeIdentifier == rhs.changeIdentifier && lhs.transactionIdentifier == rhs.transactionIdentifier
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(changeIdentifier); hasher.combine(transactionIdentifier) }
}

public struct DefaultHistoryUpdate<Model: PersistentModel>: HistoryUpdate, Hashable {
    public let changeIdentifier: Int64
    public let changedPersistentIdentifier: PersistentIdentifier
    public let transactionIdentifier: Int64
    public let updatedAttributes: [PartialKeyPath<Model> & Sendable]
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.changeIdentifier == rhs.changeIdentifier && lhs.transactionIdentifier == rhs.transactionIdentifier
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(changeIdentifier); hasher.combine(transactionIdentifier) }
}

public struct DefaultHistoryDelete<Model: PersistentModel>: HistoryDelete, Hashable {
    public let changeIdentifier: Int64
    public let changedPersistentIdentifier: PersistentIdentifier
    public let transactionIdentifier: Int64
    public let tombstone: HistoryTombstone<Model>
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.changeIdentifier == rhs.changeIdentifier && lhs.transactionIdentifier == rhs.transactionIdentifier
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(changeIdentifier); hasher.combine(transactionIdentifier) }
}

/// What history kept of a deleted model: its attribute values, read by the model's key paths.
/// (Apple keeps the attributes marked `.preserveValueOnDeletion`; this store keeps every
/// attribute, so those are among them.)
public struct HistoryTombstone<Model: PersistentModel>: Sendable {
    let values: [String: _StoredValue]
    public subscript(keyPath: PartialKeyPath<Model>) -> (any Sendable)? {
        guard let property = Model._persistedProperties.first(where: { $0._keyPath == keyPath as AnyKeyPath }),
              property.kind == .attribute, let value = values[property.name] else { return nil }
        return value._sendableValue
    }
}

extension _StoredValue {
    /// The value as a Swift value: strings, numbers, Booleans, data and dates as themselves.
    var _sendableValue: (any Sendable)? {
        switch self {
        case .null: return nil
        case .string(let value): return value
        case .int(let value): return value
        case .double(let value): return value
        case .bool(let value): return value
        case .data(let bytes): return Data(bytes)
        case .date(let seconds): return Date(timeIntervalSince1970: seconds)
        case .array(let items): return items.map { $0._sendableValue }
        case .dictionary(let items): return items.mapValues { $0._sendableValue }
        case .reference(let identifier): return identifier
        case .references(let identifiers): return identifiers
        }
    }
}

// MARK: - Transactions

/// One save's changes, as history keeps them.
public protocol HistoryTransaction: Hashable, Identifiable, Sendable {
    associatedtype TokenType: Comparable, Hashable, Identifiable, Sendable
    associatedtype TransactionIdentifier: Comparable, Hashable, Sendable
    var author: String? { get }
    var changes: [HistoryChange] { get }
    var storeIdentifier: String { get }
    var timestamp: Date { get }
    var token: TokenType { get }
    var transactionIdentifier: TransactionIdentifier { get }
}

/// A transaction of the default store.
public struct DefaultHistoryTransaction: HistoryTransaction {
    public let transactionIdentifier: Int64
    public let token: DefaultHistoryToken
    public let author: String?
    public let changes: [HistoryChange]
    public let storeIdentifier: String
    public let timestamp: Date
    public let bundleIdentifier: String
    public let processIdentifier: String
    public var id: Int64 { transactionIdentifier }
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.transactionIdentifier == rhs.transactionIdentifier && lhs.storeIdentifier == rhs.storeIdentifier
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(transactionIdentifier); hasher.combine(storeIdentifier) }
}

/// Which transactions to fetch or delete, in what order, and how many.
public struct HistoryDescriptor<TransactionType: HistoryTransaction> {
    public var predicate: WebFoundation.Predicate<TransactionType>?
    public var sortBy: [SortDescriptor<TransactionType>]
    /// The most transactions to fetch; 0 fetches them all.
    public var fetchLimit: UInt64 = 0
    public init(predicate: WebFoundation.Predicate<TransactionType>? = nil, sortBy: [SortDescriptor<TransactionType>] = []) {
        self.predicate = predicate
        self.sortBy = sortBy
    }

    /// The transactions the predicate accepts, sorted (oldest first when no order is given).
    func select(_ transactions: [TransactionType], limited: Bool) throws -> [TransactionType] {
        var result = try transactions.filter { try predicate?.evaluate($0) ?? true }
        if !sortBy.isEmpty {
            result.sort { a, b in
                for descriptor in sortBy {
                    if descriptor.ordersBefore(a, b) { return true }
                    if descriptor.ordersBefore(b, a) { return false }
                }
                return false
            }
        }
        if limited, fetchLimit > 0 { result = Array(result.prefix(Int(clamping: fetchLimit))) }
        return result
    }
}

extension ModelContext {
    /// The store's transactions the descriptor selects.
    public func fetchHistory<T: HistoryTransaction>(_ descriptor: HistoryDescriptor<T>) throws -> [T] {
        try descriptor.select(container.store.history.compactMap { $0 as? T }, limited: true)
    }

    /// Removes the transactions the descriptor selects from the store's history.
    public func deleteHistory<T: HistoryTransaction>(_ descriptor: HistoryDescriptor<T>) throws {
        let doomed = try descriptor.select(container.store.history.compactMap { $0 as? T }, limited: false)
        let identifiers = Set(doomed.compactMap { ($0 as? DefaultHistoryTransaction)?.transactionIdentifier })
        container.store.removeHistory(identifiers)
    }
}

// MARK: - Recording

extension PersistentModel {
    /// The store's change recorders with the model type as a generic argument (the store holds
    /// only `any PersistentModel.Type`).
    static func _recordChange(in store: _ModelStore, _ identifier: PersistentIdentifier,
                              from previous: [String: _StoredValue]?, to values: [String: _StoredValue]) {
        store.recordChange(of: Self.self, identifier, from: previous, to: values)
    }
    static func _recordDelete(in store: _ModelStore, _ identifier: PersistentIdentifier, values: [String: _StoredValue]) {
        store.recordDelete(of: Self.self, identifier, values: values)
    }
}

extension _ModelStore {
    /// A row written: an insert when the store had none, else an update of the properties
    /// whose values changed.
    func recordChange<M: PersistentModel>(of type: M.Type, _ identifier: PersistentIdentifier,
                                          from previous: [String: _StoredValue]?, to values: [String: _StoredValue]) {
        let change = nextChangeIdentifier()
        let transaction = historyState.nextTransaction
        guard let previous else {
            historyState.pending.append(.insert(DefaultHistoryInsert<M>(changeIdentifier: change, changedPersistentIdentifier: identifier,
                                                                       transactionIdentifier: transaction)))
            return
        }
        let updated = M._persistedProperties.filter { previous[$0.name] != values[$0.name] }.compactMap { property in
            (property._sendableKeyPath as? _SendableKeyPath<M>)?.path
        }
        historyState.pending.append(.update(DefaultHistoryUpdate<M>(changeIdentifier: change, changedPersistentIdentifier: identifier,
                                                                   transactionIdentifier: transaction, updatedAttributes: updated)))
    }

    /// A row removed: its attribute values become the delete's tombstone.
    func recordDelete<M: PersistentModel>(of type: M.Type, _ identifier: PersistentIdentifier, values: [String: _StoredValue]) {
        let attributes = Set(M._persistedProperties.filter { $0.kind == .attribute }.map(\.name))
        let kept = values.filter { attributes.contains($0.key) }
        historyState.pending.append(.delete(DefaultHistoryDelete<M>(changeIdentifier: nextChangeIdentifier(), changedPersistentIdentifier: identifier,
                                                                   transactionIdentifier: historyState.nextTransaction,
                                                                   tombstone: HistoryTombstone(values: kept))))
    }

    /// A save closes the changes since the last one into a transaction.
    func commitHistory(author: String?) {
        guard !historyState.pending.isEmpty else { return }
        let number = historyState.nextTransaction
        historyState.transactions.append(DefaultHistoryTransaction(
            transactionIdentifier: number, token: DefaultHistoryToken(storeIdentifier: name, transaction: number), author: author,
            changes: historyState.pending, storeIdentifier: name, timestamp: Date(), bundleIdentifier: "", processIdentifier: ""))
        historyState.pending = []
        historyState.nextTransaction += 1
    }

    var history: [DefaultHistoryTransaction] { historyState.transactions }

    func removeHistory(_ identifiers: Set<Int64>) {
        historyState.transactions.removeAll { identifiers.contains($0.transactionIdentifier) }
    }

    func clearHistory() {
        historyState.transactions = []
        historyState.pending = []
    }

    private func nextChangeIdentifier() -> Int64 {
        historyState.nextChange += 1
        return historyState.nextChange
    }
}

/// The store's history: closed transactions and the changes of the save in progress.
final class _HistoryState: @unchecked Sendable {
    var transactions: [DefaultHistoryTransaction] = []
    var pending: [HistoryChange] = []
    var nextTransaction: Int64
    var nextChange: Int64 = 0

    /// The last first number handed out, so two stores opened in one millisecond still count up.
    nonisolated(unsafe) private static var lastStart: Int64 = 0

    init() {
        // Milliseconds since 2001, times 1000: a later launch starts above every number an
        // earlier one reached unless that one saved over a thousand times a millisecond.
        let clock = Int64((Date().timeIntervalSinceReferenceDate * 1000).rounded(.down)) * 1000
        let start = max(clock, Self.lastStart + 1000, 1)
        Self.lastStart = start
        nextTransaction = start
    }
}
