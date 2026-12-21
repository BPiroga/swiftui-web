/// A key for accessing values in a transaction.
public protocol TransactionKey {
    /// The associated type representing the type of the transaction key's value.
    associatedtype Value

    /// The default value for the transaction key.
    static var defaultValue: Self.Value { get }
}

/// The context of the current state-processing update.
///
/// Carries the animation (`withAnimation`), the documented flags and custom keys; the runtime
/// reads `animation` while flushing the state changes made inside `withTransaction`.
@frozen
public struct Transaction {
    package var values: [ObjectIdentifier: Any] = [:]

    /// The animation, if any, for the current state changes.
    public var animation: Animation? = nil

    /// A Boolean value that indicates whether views should disable animations.
    public var disablesAnimations: Bool = false

    /// A Boolean value that indicates whether the transaction originated from an action that
    /// produces a series of values.
    public var isContinuous: Bool = false

    /// Completion callbacks registered by `withAnimation(_:completionCriteria:_:completion:)`
    /// and `addAnimationCompletion`; the runtime of the first node invalidated under the
    /// transaction claims them and calls them when its animation completes.
    package var _completions: [_AnimationCompletion] = []

    /// Creates a transaction.
    public init() {}

    /// Creates a transaction with an animation.
    public init(animation: Animation?) { self.animation = animation }

    /// Adds a completion to run when the animations of this transaction complete.
    public mutating func addAnimationCompletion(criteria: AnimationCompletionCriteria = .logicallyComplete, _ completion: @escaping () -> Void) {
        _completions.append(_AnimationCompletion(criteria: criteria, completion: completion))
    }

    /// Whether animations in this transaction track the velocity of the values they change,
    /// for a later animation to carry on from. Animations here always start from the value
    /// presented at the time, so this is kept for the code that reads it.
    public var tracksVelocity: Bool {
        get { self[_TracksVelocityKey.self] }
        set { self[_TracksVelocityKey.self] = newValue }
    }

    /// Whether a scroll position update in this transaction keeps the scroll view's velocity
    /// (kept for the code that reads it; a programmatic scroll here ends any fling).
    public var scrollPositionUpdatePreservesVelocity: Bool {
        get { self[_ScrollUpdatePreservesVelocityKey.self] }
        set { self[_ScrollUpdatePreservesVelocityKey.self] = newValue }
    }

    /// Accesses the transaction value associated with a custom key.
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get {
            if let stored = values[ObjectIdentifier(key)] {
                return stored as! K.Value
            }
            return K.defaultValue
        }
        set {
            values[ObjectIdentifier(key)] = newValue
        }
    }
}

/// Executes a closure with the specified transaction and returns the result.
///
/// The runtime consults `Transaction.current` while flushing the state changes made inside
/// `body`. Not isolated to the main actor, as SwiftUI's isn't: schedulers and reducers call it
/// from nonisolated code (combine-schedulers' animated schedulers).
public func withTransaction<Result>(
    _ transaction: Transaction,
    _ body: () throws -> Result
) rethrows -> Result {
    let previous = Transaction._current
    Transaction._current = transaction
    defer { Transaction._current = previous }
    return try body()
}

/// Executes a closure with one value of the current transaction set.
public func withTransaction<R, V>(_ keyPath: WritableKeyPath<Transaction, V>, _ value: V, _ body: () throws -> R) rethrows -> R {
    var transaction = Transaction._current ?? Transaction()
    transaction[keyPath: keyPath] = value
    return try withTransaction(transaction, body)
}

/// Returns the result of recomputing the view's body with the provided animation. Not
/// isolated to the main actor, as SwiftUI's isn't.
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    var transaction = Transaction()
    transaction.animation = animation
    return try withTransaction(transaction, body)
}

/// Returns the result of recomputing the view's body with the provided animation, and runs the
/// completion callback when all animations created by the changes complete (`logicallyComplete`:
/// the animation's duration has passed; `removed`: it has ended entirely, so a repeating one
/// never completes). Changes that animate nothing complete on the next turn.
@MainActor
public func withAnimation<Result>(_ animation: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
                                  _ body: () throws -> Result, completion: @escaping () -> Void) rethrows -> Result {
    var transaction = Transaction()
    transaction.animation = animation
    let entry = _AnimationCompletion(criteria: completionCriteria, completion: completion)
    transaction._completions = [entry]
    let result = try withTransaction(transaction, body)
    if !entry.claimed {
        // No node was invalidated: nothing animates, the completion runs on the next turn.
        entry.claimed = true
        Task { @MainActor in completion() }
    }
    return result
}

/// The criteria for when an animation is considered complete.
public enum AnimationCompletionCriteria: Hashable, Sendable {
    /// The animation has logically completed, even if it is still running (a settling spring).
    case logicallyComplete
    /// The animation has been removed entirely.
    case removed
}

/// A pending completion callback (a class: claimed once, by the runtime that animates; main
/// actor use only, as transactions are).
public final class _AnimationCompletion {
    package let criteria: AnimationCompletionCriteria
    package let completion: () -> Void
    package var claimed = false
    package init(criteria: AnimationCompletionCriteria, completion: @escaping () -> Void) {
        self.criteria = criteria
        self.completion = completion
    }
}

extension Transaction {
    /// The transaction in effect for the state changes being made right now, if any. Set and
    /// restored synchronously by `withTransaction`, which may run off the main actor; the
    /// runtime reads it on the main actor (a page has one thread).
    nonisolated(unsafe) package static var _current: Transaction? = nil
}

private struct _TracksVelocityKey: TransactionKey { static let defaultValue = false }
private struct _ScrollUpdatePreservesVelocityKey: TransactionKey { static let defaultValue = false }

/// How windows dismiss when a transaction dismisses them programmatically (`DismissWindowAction`).
public struct DismissBehavior: Sendable {
    package enum Kind: Sendable, Equatable { case interactive, destructive }
    package let kind: Kind

    /// Dismiss as the person would, which a window showing a modal presentation may refuse.
    public static let interactive = DismissBehavior(kind: .interactive)
    /// Dismiss even a window showing a modal presentation.
    public static let destructive = DismissBehavior(kind: .destructive)
}

private struct _DismissBehaviorKey: TransactionKey { static let defaultValue = DismissBehavior.interactive }
private struct _ScrollContentOffsetAdjustmentKey: TransactionKey {
    static let defaultValue = ScrollContentOffsetAdjustmentBehavior.automatic
}

extension Transaction {
    /// Whether a scroll view keeps what is on screen in place when this transaction changes its
    /// content's size (`.automatic`), or keeps its offset (`.disabled`).
    public var scrollContentOffsetAdjustmentBehavior: ScrollContentOffsetAdjustmentBehavior {
        get { self[_ScrollContentOffsetAdjustmentKey.self] }
        set { self[_ScrollContentOffsetAdjustmentKey.self] = newValue }
    }
}

private struct _ScrollTargetAnchorKey: TransactionKey { static let defaultValue: UnitPoint? = nil }

extension Transaction {
    /// The anchor a scroll position change in this transaction aligns its target to (nil for
    /// the scroll view's own choice).
    public var scrollTargetAnchor: UnitPoint? {
        get { self[_ScrollTargetAnchorKey.self] }
        set { self[_ScrollTargetAnchorKey.self] = newValue }
    }
}

extension Transaction {
    /// How windows dismiss programmatically in this transaction (`.interactive` by default).
    public var dismissBehavior: DismissBehavior {
        get { self[_DismissBehaviorKey.self] }
        set { self[_DismissBehaviorKey.self] = newValue }
    }
}
