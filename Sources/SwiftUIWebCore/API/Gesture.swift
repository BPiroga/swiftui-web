// Gestures beyond the tap: `DragGesture`, `LongPressGesture`, `TapGesture` (with counts), the
// magnify and rotate gestures (pinches from trackpads and two touches, `Runtime.pinch`),
// composition (`sequenced`, `simultaneously`, `exclusively`), `onChanged`/`onEnded`/`map`/
// `updating` with `@GestureState`, and the `gesture`/`highPriorityGesture`/`simultaneousGesture`
// modifiers with their masks. Recognition lives in `Runtime/GestureNodes.swift`.
// Docs/elements/Gestures.md.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A gesture: a recogniser over press events that produces values of `Value`.
@MainActor @preconcurrency
public protocol Gesture {
    associatedtype Value
    associatedtype Body: Gesture
    var body: Body { get }
    /// Builds the recogniser for this gesture (primitives override; composites use `body`).
    @MainActor func _makeRecognizer() -> _GestureRecognizer<Value>
}

extension Gesture where Body.Value == Value {
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { body._makeRecognizer() }
}

extension Never: Gesture {
    public typealias Value = Never
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Never> { fatalError("Never has no recogniser") }
}

/// An optional gesture: the wrapped one, or none, so `gesture(enabled ? drag : nil)` attaches a
/// gesture only while `enabled` (SwiftUIPager), as SwiftUI's `Optional: Gesture` does.
extension Optional: Gesture where Wrapped: Gesture {
    public typealias Value = Wrapped.Value
    public typealias Body = Never
    public var body: Never { fatalError("Optional has no body") }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Wrapped.Value> {
        switch self {
        case .some(let gesture): gesture._makeRecognizer()
        // The base recogniser never recognises, so the press goes to the views around it.
        case .none: _GestureRecognizer()
        }
    }
}

/// A type-erased gesture: holds any gesture whose values are `Value`, so gestures of different
/// types can be chosen at run time or stored in one property.
public struct AnyGesture<Value>: Gesture {
    public typealias Body = Never
    private let make: @MainActor () -> _GestureRecognizer<Value>

    /// Creates an instance from another gesture.
    public init<T: Gesture>(_ gesture: T) where T.Value == Value {
        make = { gesture._makeRecognizer() }
    }

    public var body: Never { fatalError("AnyGesture has no body") }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { make() }
}

/// Which gestures a `gesture(_:including:)` view takes: its own, its subviews', both or neither.
public struct GestureMask: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let none = GestureMask([])
    public static let gesture = GestureMask(rawValue: 1 << 0)
    public static let subviews = GestureMask(rawValue: 1 << 1)
    public static let all: GestureMask = [.gesture, .subviews]
}

// MARK: - Primitive gestures

/// Recognises one or more taps.
public struct TapGesture: Gesture {
    public typealias Value = Void
    public typealias Body = Never
    public var count: Int
    public init(count: Int = 1) { self.count = count }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Void> { TapRecognizer(count: count) }
}

/// Recognises one or more taps and reports where the last one landed.
public struct SpatialTapGesture: Gesture {
    public typealias Body = Never

    /// The tap's location in the gesture's coordinate space.
    public struct Value: Equatable, Sendable {
        public var location: CGPoint
    }

    public var count: Int
    public var coordinateSpace: CoordinateSpace

    public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) {
        self.count = count
        self.coordinateSpace = coordinateSpace
    }

    public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol) {
        self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace)
    }

    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { SpatialTapRecognizer(count: count, global: coordinateSpace.isGlobal) }
}

/// Recognises a press held for `minimumDuration` without moving more than `maximumDistance`.
public struct LongPressGesture: Gesture {
    public typealias Value = Bool
    public typealias Body = Never
    public var minimumDuration: Double
    public var maximumDistance: CGFloat
    public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) {
        self.minimumDuration = minimumDuration
        self.maximumDistance = maximumDistance
    }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Bool> { LongPressRecognizer(minimumDuration: minimumDuration, maximumDistance: maximumDistance) }
}

/// Recognises a drag once the pointer moved `minimumDistance`.
public struct DragGesture: Gesture {
    public typealias Body = Never

    public struct Value: Equatable, Sendable {
        public var time: Date
        public var location: CGPoint
        public var startLocation: CGPoint
        public var velocity: CGSize
        public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
        /// Where the drag would end if it decelerated from here (approximate: a quarter second of the velocity).
        public var predictedEndLocation: CGPoint { CGPoint(x: location.x + velocity.width / 4, y: location.y + velocity.height / 4) }
        public var predictedEndTranslation: CGSize { CGSize(width: predictedEndLocation.x - startLocation.x, height: predictedEndLocation.y - startLocation.y) }
        public init(time: Date, location: CGPoint, startLocation: CGPoint, velocity: CGSize) {
            self.time = time
            self.location = location
            self.startLocation = startLocation
            self.velocity = velocity
        }
    }

    public var minimumDistance: CGFloat
    public var coordinateSpace: CoordinateSpace

    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) {
        self.minimumDistance = minimumDistance
        self.coordinateSpace = coordinateSpace
    }

    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol) {
        self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace)
    }

    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { DragRecognizer(minimumDistance: minimumDistance, global: coordinateSpace.isGlobal) }
}

/// A pinch: the magnification relative to the pinch's start, from a trackpad (a wheel with the
/// control key in Chromium and Firefox, Safari's gesture events) or two touches.
public struct MagnifyGesture: Gesture {
    public typealias Body = Never
    public struct Value: Equatable, Sendable {
        public var magnification: CGFloat
        /// The magnification's rate of change per second.
        public var velocity: CGFloat
        /// Where the pinch started, as a fraction of the view's bounds.
        public var startAnchor: UnitPoint
        /// Where the pinch started, in the view's space.
        public var startLocation: CGPoint
        /// When the pinch's latest event occurred.
        public var time: Date
        public init(magnification: CGFloat, velocity: CGFloat, startAnchor: UnitPoint, startLocation: CGPoint, time: Date = Date(timeIntervalSince1970: 0)) {
            self.time = time
            self.magnification = magnification
            self.velocity = velocity
            self.startAnchor = startAnchor
            self.startLocation = startLocation
        }
    }
    public var minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { MagnifyRecognizer(minimumScaleDelta: minimumScaleDelta) }
}

/// A rotation from a pinch's two fingers (Safari's gesture events and touches; a control-wheel
/// pinch carries no rotation).
public struct RotateGesture: Gesture {
    public typealias Body = Never
    public struct Value: Equatable, Sendable {
        public var rotation: Angle
        /// The rotation's rate of change per second.
        public var velocity: Angle
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
        /// When the pinch's latest event occurred.
        public var time: Date
        public init(rotation: Angle, velocity: Angle, startAnchor: UnitPoint, startLocation: CGPoint, time: Date = Date(timeIntervalSince1970: 0)) {
            self.time = time
            self.rotation = rotation
            self.velocity = velocity
            self.startAnchor = startAnchor
            self.startLocation = startLocation
        }
    }
    public var minimumAngleDelta: Angle
    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { RotateRecognizer(minimumAngleDelta: minimumAngleDelta) }
}

/// The older pinch gesture: the magnification alone.
public struct MagnificationGesture: Gesture {
    public typealias Value = CGFloat
    public typealias Body = Never
    public var minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<CGFloat> {
        MapRecognizer(base: MagnifyRecognizer(minimumScaleDelta: minimumScaleDelta), transform: { $0.magnification })
    }
}

/// The older rotation gesture: the angle alone.
public struct RotationGesture: Gesture {
    public typealias Value = Angle
    public typealias Body = Never
    public var minimumAngleDelta: Angle
    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Angle> {
        MapRecognizer(base: RotateRecognizer(minimumAngleDelta: minimumAngleDelta), transform: { $0.rotation })
    }
}

// MARK: - Modifiers

/// A gesture with an `onChanged` handler.
public struct _ChangedGesture<G: Gesture>: Gesture {
    public typealias Value = G.Value
    public typealias Body = Never
    public let base: G
    public let action: @MainActor (G.Value) -> Void
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<G.Value> {
        let recognizer = base._makeRecognizer()
        recognizer.changedHandlers.append(action)
        return recognizer
    }
}

/// A gesture with an `onEnded` handler.
public struct _EndedGesture<G: Gesture>: Gesture {
    public typealias Value = G.Value
    public typealias Body = Never
    public let base: G
    public let action: @MainActor (G.Value) -> Void
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<G.Value> {
        let recognizer = base._makeRecognizer()
        recognizer.endedHandlers.append(action)
        return recognizer
    }
}

/// A gesture whose values are transformed.
public struct _MapGesture<G: Gesture, V>: Gesture {
    public typealias Value = V
    public typealias Body = Never
    public let base: G
    public let transform: @MainActor (G.Value) -> V
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<V> { MapRecognizer(base: base._makeRecognizer(), transform: transform) }
}

/// A gesture that updates a `@GestureState` while it runs and resets it when it ends: what
/// `updating(_:body:)` returns.
@frozen
public struct GestureStateGesture<Base: Gesture, State>: Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never
    /// The gesture whose values update the state.
    public var base: Base
    /// The state the gesture updates.
    public var state: GestureState<State>
    /// Updates the state (and the transaction it changes in) from each of the gesture's values.
    public var body: @MainActor (GestureStateGesture<Base, State>.Value, inout State, inout Transaction) -> Void

    public init(base: Base, state: GestureState<State>, body: @escaping @MainActor (GestureStateGesture<Base, State>.Value, inout State, inout Transaction) -> Void) {
        self.base = base
        self.state = state
        self.body = body
    }

    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Base.Value> {
        let recognizer = base._makeRecognizer()
        let state = state
        let update: @MainActor (Base.Value, inout State, inout Transaction) -> Void = body
        recognizer.changedHandlers.append { value in
            var current = state.wrappedValue
            var transaction = Transaction()
            update(value, &current, &transaction)
            state._set(current, transaction: transaction)
        }
        recognizer.resetHandlers.append { state._reset() }
        return recognizer
    }
}

extension Gesture where Body == Never {
    /// A primitive gesture has no body: its recognizer is its own.
    public var body: Never { fatalError("\(Self.self) is a primitive gesture") }
}

/// The value of a `SequenceGesture`.
public enum _SequenceValue<F, S> {
    case first(F)
    case second(F, S?)
}

/// The value of a `SimultaneousGesture`.
public struct _SimultaneousValue<F, S> {
    public var first: F?
    public var second: S?
    public init(first: F?, second: S?) {
        self.first = first
        self.second = second
    }
}

extension _SimultaneousValue: Equatable where F: Equatable, S: Equatable {}
extension _SimultaneousValue: Hashable where F: Hashable, S: Hashable {}
extension _SimultaneousValue: Sendable where F: Sendable, S: Sendable {}

/// The value of an `ExclusiveGesture`.
public enum _ExclusiveValue<F, S> {
    case first(F)
    case second(S)
}

/// Two gestures in order: the second starts once the first ended.
public struct SequenceGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public typealias Value = _SequenceValue<First.Value, Second.Value>
    public let first: First
    public let second: Second
    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { SequenceRecognizer(first: first._makeRecognizer(), second: second._makeRecognizer()) }
}

/// Two gestures recognised at once.
public struct SimultaneousGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public typealias Value = _SimultaneousValue<First.Value, Second.Value>
    public let first: First
    public let second: Second
    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { SimultaneousRecognizer(first: first._makeRecognizer(), second: second._makeRecognizer()) }
}

/// Two gestures of which only the first to recognise runs.
public struct ExclusiveGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public typealias Value = _ExclusiveValue<First.Value, Second.Value>
    public let first: First
    public let second: Second
    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
    public var body: Never { fatalError() }
    @MainActor public func _makeRecognizer() -> _GestureRecognizer<Value> { ExclusiveRecognizer(first: first._makeRecognizer(), second: second._makeRecognizer()) }
}

extension Gesture {
    /// Adds an action to run when the gesture's value changes.
    public func onChanged(_ action: @escaping @MainActor (Value) -> Void) -> _ChangedGesture<Self> { _ChangedGesture(base: self, action: action) }

    /// Adds an action to run when the gesture ends.
    public func onEnded(_ action: @escaping @MainActor (Value) -> Void) -> _EndedGesture<Self> { _EndedGesture(base: self, action: action) }

    /// Transforms the gesture's values.
    public func map<T>(_ transform: @escaping @MainActor (Value) -> T) -> _MapGesture<Self, T> { _MapGesture(base: self, transform: transform) }

    /// Updates `state` from the gesture's values while it runs; the state resets when it ends.
    public func updating<S>(_ state: GestureState<S>, body: @escaping @MainActor (Value, inout S, inout Transaction) -> Void) -> GestureStateGesture<Self, S> {
        GestureStateGesture(base: self, state: state, body: body)
    }

    /// This gesture, then `other`.
    public func sequenced<Other: Gesture>(before other: Other) -> SequenceGesture<Self, Other> { SequenceGesture(self, other) }

    /// This gesture and `other` at once.
    public func simultaneously<Other: Gesture>(with other: Other) -> SimultaneousGesture<Self, Other> { SimultaneousGesture(self, other) }

    /// This gesture, or `other` if it recognises first.
    public func exclusively<Other: Gesture>(before other: Other) -> ExclusiveGesture<Self, Other> { ExclusiveGesture(self, other) }
}

// MARK: - GestureState

/// A property wrapper that a gesture updates while it runs and that resets when it ends.
@propertyWrapper
public struct GestureState<Value>: DynamicProperty {
    package var state: State<Value>
    package let resetValue: Value
    /// The `reset` closure: sees the value being reset and sets the transaction the reset uses.
    package let resetTransaction: ((Value, inout Transaction) -> Void)?

    public init(wrappedValue: Value) {
        state = State(wrappedValue: wrappedValue)
        resetValue = wrappedValue
        resetTransaction = nil
    }

    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }

    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        state = State(wrappedValue: wrappedValue)
        resetValue = wrappedValue
        resetTransaction = reset
    }

    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: initialValue, reset: reset) }

    /// Resets to `wrappedValue` under `resetTransaction`.
    public init(wrappedValue: Value, resetTransaction: Transaction) {
        self.init(wrappedValue: wrappedValue, reset: { _, transaction in transaction = resetTransaction })
    }

    public init(initialValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: initialValue, resetTransaction: resetTransaction) }

    public var wrappedValue: Value { state.wrappedValue }
    public var projectedValue: GestureState<Value> { self }

    /// Sets the value under the gesture's transaction (the `updating` body's).
    @MainActor package func _set(_ value: Value, transaction: Transaction) {
        withTransaction(transaction) { state.wrappedValue = value }
    }

    /// Restores the initial value under the reset closure's transaction.
    @MainActor package func _reset() {
        var transaction = Transaction()
        resetTransaction?(state.wrappedValue, &transaction)
        withTransaction(transaction) { state.wrappedValue = resetValue }
    }
}

extension GestureState where Value: ExpressibleByNilLiteral {
    /// Starts at nil and resets to nil under `resetTransaction`.
    public init(resetTransaction: Transaction = Transaction()) {
        self.init(wrappedValue: nil, resetTransaction: resetTransaction)
    }

    /// Starts at nil and resets to nil under the transaction `reset` sets.
    public init(reset: @escaping (Value, inout Transaction) -> Void) {
        self.init(wrappedValue: nil, reset: reset)
    }
}

// MARK: - View modifiers

/// Attaches a gesture to a view (`gesture`, `highPriorityGesture`, `simultaneousGesture`).
public struct _GestureModifier<G: Gesture> {
    public enum Priority: Sendable { case normal, high, simultaneous }
    public let gesture: G
    public let priority: Priority
    public let mask: GestureMask
}

extension _GestureModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        GestureNode(context)
    }
}

extension View {
    /// Attaches a gesture with a lower precedence than gestures defined by the view's subviews.
    nonisolated public func gesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all) -> some View {
        modifier(_GestureModifier(gesture: gesture, priority: .normal, mask: mask))
    }

    /// Attaches a gesture with a higher precedence than gestures defined by the view's subviews.
    nonisolated public func highPriorityGesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all) -> some View {
        modifier(_GestureModifier(gesture: gesture, priority: .high, mask: mask))
    }

    /// Attaches a gesture that runs alongside the subviews': a press a subview's control or
    /// gesture takes reaches this gesture too.
    nonisolated public func simultaneousGesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all) -> some View {
        modifier(_GestureModifier(gesture: gesture, priority: .simultaneous, mask: mask))
    }

    /// Attaches a gesture that responds only while `isEnabled` (the subviews' gestures respond
    /// either way, as with the `.subviews` mask).
    nonisolated public func gesture<G: Gesture>(_ gesture: G, isEnabled: Bool) -> some View {
        self.gesture(gesture, including: isEnabled ? .all : .subviews)
    }

    nonisolated public func highPriorityGesture<G: Gesture>(_ gesture: G, isEnabled: Bool) -> some View {
        highPriorityGesture(gesture, including: isEnabled ? .all : .subviews)
    }

    nonisolated public func simultaneousGesture<G: Gesture>(_ gesture: G, isEnabled: Bool) -> some View {
        simultaneousGesture(gesture, including: isEnabled ? .all : .subviews)
    }

    /// Attaches a named gesture (the name identifies it to gesture recognizers that relate to
    /// it; here it is kept with the gesture and changes nothing).
    nonisolated public func gesture<G: Gesture>(_ gesture: G, name: String, isEnabled: Bool = true) -> some View {
        self.gesture(gesture, including: isEnabled ? .all : .subviews)
    }

    nonisolated public func highPriorityGesture<G: Gesture>(_ gesture: G, name: String, isEnabled: Bool = true) -> some View {
        highPriorityGesture(gesture, including: isEnabled ? .all : .subviews)
    }

    nonisolated public func simultaneousGesture<G: Gesture>(_ gesture: G, name: String, isEnabled: Bool = true) -> some View {
        simultaneousGesture(gesture, including: isEnabled ? .all : .subviews)
    }

    /// Runs `action` after a press held for `minimumDuration`; `onPressingChanged` follows the press.
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10,
                                              perform action: @escaping () -> Void,
                                              onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        nonisolated(unsafe) let action = action
        nonisolated(unsafe) let onPressingChanged = onPressingChanged
        let gesture = MainActor.assumeIsolated {
            LongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance)
                .onChanged { pressing in onPressingChanged?(pressing) }
                .onEnded { _ in action() }
        }
        return modifier(_GestureModifier(gesture: gesture, priority: .normal, mask: .all))
    }

    /// Runs `action` with where the tap landed, in `coordinateSpace`, after `count` taps.
    nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local,
                                         perform action: @escaping (CGPoint) -> Void) -> some View {
        onTapGesture(count: count, coordinateSpace: coordinateSpace.coordinateSpace, perform: action)
    }

    /// The iOS 16 spelling, with a `CoordinateSpace` value.
    nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: CoordinateSpace = .local,
                                         perform action: @escaping (CGPoint) -> Void) -> some View {
        nonisolated(unsafe) let action = action
        let gesture = MainActor.assumeIsolated {
            SpatialTapGesture(count: count, coordinateSpace: coordinateSpace).onEnded { value in action(value.location) }
        }
        return modifier(_GestureModifier(gesture: gesture, priority: .normal, mask: .all))
    }

    /// The older spelling, `pressing` before `perform` (deprecated in iOS 16 for the one above).
    /// `pressing` takes no default here, so a call without it reaches only the newer spelling.
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10,
                                              pressing: ((Bool) -> Void)?,
                                              perform action: @escaping () -> Void) -> some View {
        onLongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance,
                           perform: action, onPressingChanged: pressing)
    }
}
