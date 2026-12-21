// Custom animations (iOS 17): a `CustomAnimation` computes the value of a change over time, and
// `Animation(_:)` wraps one so `withAnimation`, `animation(_:value:)` and transactions run it
// like a built-in curve. `AnimatableValues` (iOS 26) is the animatable data of several values.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A type that defines how an animatable value changes over time.
public protocol CustomAnimation: Hashable, Sendable {
    /// The current value of the animation, or nil when it has finished. `value` is the change
    /// to animate (from zero towards it) and `time` the seconds since the animation began.
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V?

    /// The current velocity of the animation, or nil when it doesn't know it.
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V?

    /// Whether this animation should merge with a previous one still running on the same
    /// property; false (the default) starts this one from the value presented at the time.
    func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool
}

extension CustomAnimation {
    public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { nil }

    public func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool { false }
}

/// A key for the state a custom animation keeps between its frames.
public protocol AnimationStateKey {
    /// The type of the state.
    associatedtype Value
    /// The state's value before the animation sets it.
    static var defaultValue: Value { get }
}

/// The state a custom animation keeps between its frames, by key.
public struct AnimationState<Value: VectorArithmetic> {
    private var storage: [ObjectIdentifier: Any] = [:]

    /// Creates an empty state.
    public init() {}

    /// The state of the given key (its default until the animation sets it).
    public subscript<K: AnimationStateKey>(key: K.Type) -> K.Value {
        get { storage[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { storage[ObjectIdentifier(key)] = newValue }
    }
}

/// What a custom animation reads and writes as it runs: its state and whether it is
/// logically complete.
public struct AnimationContext<Value: VectorArithmetic> {
    /// The animation's state, kept between frames.
    public var state: AnimationState<Value>
    /// Set by the animation once it is complete in all but appearance (completion handlers of
    /// `withAnimation(_:completionCriteria:)` with `.logicallyComplete` run then).
    public var isLogicallyComplete: Bool
    /// The environment of the view whose change runs the animation.
    public private(set) var environment: EnvironmentValues

    package init(state: AnimationState<Value> = AnimationState(), isLogicallyComplete: Bool = false, environment: EnvironmentValues = EnvironmentValues()) {
        self.state = state
        self.isLogicallyComplete = isLogicallyComplete
        self.environment = environment
    }

    /// A copy of the context with another state.
    public func withState<T: VectorArithmetic>(_ state: AnimationState<T>) -> AnimationContext<T> {
        AnimationContext<T>(state: state, isLogicallyComplete: isLogicallyComplete, environment: environment)
    }
}

/// A custom animation as `Animation` stores it: its progress over a unit change, when it ends
/// (the first frame time, at 60 a second, at which it returns nil; at most ten seconds) and
/// when it is logically complete (the first frame that says so, or its end).
public final class _CustomAnimationBox: Hashable, Sendable {
    package let base: any CustomAnimation
    package let duration: Double
    package let logicalDuration: Double

    package init(_ base: some CustomAnimation) {
        self.base = base
        var time = 0.0
        var logical: Double? = nil
        var context = AnimationContext<Double>()
        while time < 10, base.animate(value: 1.0, time: time, context: &context) != nil {
            if logical == nil, context.isLogicallyComplete { logical = time }
            time += 1.0 / 60
        }
        duration = max(time, 0.0001)
        logicalDuration = max(min(logical ?? time, time), 0.0001)
    }

    /// A custom animation whose end and logical completion are already known, so nothing is
    /// probed (and nothing is cut off at ten seconds).
    package init(_ base: some CustomAnimation, duration: Double, logicalDuration: Double) {
        self.base = base
        self.duration = max(duration, 0.0001)
        self.logicalDuration = max(min(logicalDuration, duration), 0.0001)
    }

    /// The progress over a unit change `time` seconds in (1 once it has finished). Each frame
    /// starts from a fresh context, so an animation's state does not carry between frames.
    package func progress(at time: Double) -> Double {
        var context = AnimationContext<Double>()
        return base.animate(value: 1.0, time: time, context: &context) ?? 1
    }

    public static func == (lhs: _CustomAnimationBox, rhs: _CustomAnimationBox) -> Bool {
        AnyHashable(lhs.base) == AnyHashable(rhs.base)
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(AnyHashable(base)) }
}

/// `logicallyComplete(after:)`: the base animation, logically complete after a time.
package struct _LogicallyCompleteAnimation: CustomAnimation {
    package let base: Animation
    package let after: Double

    package func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if time >= after { context.isLogicallyComplete = true }
        return base.animate(value: value, time: time, context: &context)
    }

    package func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        base.velocity(value: value, time: time, context: context)
    }

    package func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        base.shouldMerge(previous: previous, value: value, time: time, context: &context)
    }
}

extension Animation {
    /// The animation, logically complete `duration` seconds after it starts (when completions
    /// waiting for `.logicallyComplete` run), though it keeps running to its end.
    public func logicallyComplete(after duration: TimeInterval) -> Animation {
        let wrapped = _LogicallyCompleteAnimation(base: self, after: max(duration, 0))
        // The base's own end is known: a built-in animation, or a custom one already probed.
        // Only an animation that repeats forever is probed again.
        let end = totalDuration
        guard end.isFinite else { return Animation(wrapped) }
        var baseLogical = end
        if case .custom(let base) = curve { baseLogical = delay + base.logicalDuration / max(speed, 0.0001) }
        let box = _CustomAnimationBox(wrapped, duration: end, logicalDuration: min(max(duration, 0), baseLogical))
        return Animation(curve: .custom(box), duration: box.duration)
    }

    /// Seconds from the start of a cycle until the animation is logically complete.
    package var logicalDuration: Double {
        if case .custom(let box) = curve { return box.logicalDuration }
        return duration
    }

    /// An animation that runs a custom animation.
    public init<A: CustomAnimation>(_ base: A) {
        let box = _CustomAnimationBox(base)
        self.init(curve: .custom(box), duration: box.duration)
    }

    /// The value of the animation of `value` (the change) `time` seconds after it began, or nil
    /// once it has finished: a custom animation can run a built-in one this way.
    public func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if isFinished(at: time) { return nil }
        return value.scaled(by: self.value(at: time))
    }

    /// The velocity of the animation of `value` `time` seconds after it began.
    public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        let step = 1.0 / 240
        let slope = (self.value(at: time + step) - self.value(at: max(time - step, 0))) / (time + step - max(time - step, 0))
        return value.scaled(by: slope)
    }

    /// Whether the animation merges with a previous one on the same property (custom
    /// animations decide; built-in ones start from the presented value instead).
    public func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool {
        if case .custom(let box) = curve {
            return box.base.shouldMerge(previous: previous, value: value, time: time, context: &context)
        }
        return false
    }
}

/// The animatable data of several values (iOS 26): each animates on its own.
public struct AnimatableValues<each Value: VectorArithmetic>: VectorArithmetic {
    /// The values.
    public var value: (repeat each Value)

    /// Creates animatable data from the values.
    public init(_ value: repeat each Value) {
        self.value = (repeat each value)
    }

    public static var zero: Self { Self(repeat (each Value).zero) }

    public static func + (lhs: Self, rhs: Self) -> Self { Self(repeat (each lhs.value) + (each rhs.value)) }
    public static func - (lhs: Self, rhs: Self) -> Self { Self(repeat (each lhs.value) - (each rhs.value)) }
    public static func += (lhs: inout Self, rhs: Self) { lhs = lhs + rhs }
    public static func -= (lhs: inout Self, rhs: Self) { lhs = lhs - rhs }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        for (left, right) in repeat (each lhs.value, each rhs.value) {
            if left != right { return false }
        }
        return true
    }

    public mutating func scale(by rhs: Double) {
        self = Self(repeat (each value).scaled(by: rhs))
    }

    public var magnitudeSquared: Double {
        var sum = 0.0
        for element in repeat each value { sum += element.magnitudeSquared }
        return sum
    }
}

extension AnimatableValues: Animatable {}

extension View {
    /// Applies `animation` to the modifiers `body` applies to this view (the placeholder):
    /// here their changes, and this view's, animate with it.
    public func animation<V: View>(_ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        body(PlaceholderContentView(self)).modifier(_AnimationModifier<Int>(animation: animation, value: nil))
    }

    /// Applies `transform` to the transaction of the modifiers `body` applies to this view (the
    /// placeholder): their changes, and this view's, take the transaction it makes.
    public func transaction<V: View>(_ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        body(PlaceholderContentView(self)).modifier(_TransactionModifier(transform: transform))
    }
}

/// A built-in animation's timing as a custom animation (`Animation.base`): the change scaled by
/// the animation's progress, nil once it has run its course.
package struct _BuiltinCustomAnimation: CustomAnimation {
    package let animation: Animation

    package func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if animation.isFinished(at: time) { return nil }
        var result = value
        result.scale(by: animation.value(at: time))
        return result
    }
}

extension Animation {
    /// The custom animation this animation runs: the one it was made from with
    /// `Animation(_:)`, or its built-in timing as one.
    public var base: any CustomAnimation {
        if case .custom(let box) = curve, delay == 0, speed == 1, repeatCount == 1, !autoreverses { return box.base }
        return _BuiltinCustomAnimation(animation: self)
    }
}
