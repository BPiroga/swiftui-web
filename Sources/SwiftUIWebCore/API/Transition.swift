// The `Transition` protocol (iOS 17): a transition as a type whose body styles the view for each
// phase of its insertion or removal, with the built-in transitions as types of their own and
// `transition(_:)` taking any of them. Each built-in reads as its `AnyTransition`, which the
// runtime paints as fades, moves and scales (`TransitionNode`), and its body applies the same
// effects for the phase it is given. A transition of the app's own enters and leaves as the
// identity transition, with its animation: its body is not applied by the runtime (decision
// 0021, as `AnyTransition.modifier(active:identity:)`), though `apply(content:phase:)` returns it.

/// The phases a view passes through as it is inserted and removed by a transition.
@frozen
public enum TransitionPhase: Hashable, Sendable {
    /// The view is about to be inserted.
    case willAppear
    /// The view is in the hierarchy, neither being inserted nor removed.
    case identity
    /// The view has been removed.
    case didDisappear

    /// Whether the phase is `identity`.
    public var isIdentity: Bool { self == .identity }

    /// A signed number for the phase: -1 before it appears, 0 in place and 1 once it has gone,
    /// for transitions that move one way in and the other way out.
    public var value: Double {
        switch self {
        case .willAppear: return -1
        case .identity: return 0
        case .didDisappear: return 1
        }
    }
}

/// What a transition does, for the system to know (whether it moves the view, for Reduce Motion).
public struct TransitionProperties: Sendable {
    /// Whether the transition moves the view.
    public var hasMotion: Bool

    public init(hasMotion: Bool = true) { self.hasMotion = hasMotion }
}

/// A description of how a view is inserted and removed: its body styles the view for each phase.
@MainActor @preconcurrency
public protocol Transition {
    /// The view the body returns.
    associatedtype Body: View

    /// The view, styled for `phase`.
    @ViewBuilder func body(content: Content, phase: TransitionPhase) -> Body

    /// What the transition does.
    static var properties: TransitionProperties { get }

    /// The view the transition is applied to.
    typealias Content = PlaceholderContentView<Self>
}

extension Transition {
    /// A transition moves the view unless it says otherwise.
    public static var properties: TransitionProperties { TransitionProperties() }

    /// The transition's body for `content` at `phase`.
    public func apply<V: View>(content: V, phase: TransitionPhase) -> some View {
        body(content: PlaceholderContentView<Self>(content: AnyView(content)), phase: phase)
    }

    /// The transition with `animation` attached, which takes precedence over the transaction's.
    public func animation(_ animation: Animation?) -> some Transition {
        _AnimatedTransition(base: self, animation: animation)
    }

    /// This transition and `other` applied together.
    public func combined<T: Transition>(with other: T) -> some Transition {
        _CombinedTransition(first: self, second: other)
    }
}

// MARK: - Reading a transition as AnyTransition

/// A transition the runtime paints: its `AnyTransition`.
package protocol _AnyTransitionConvertible {
    nonisolated var _anyTransition: AnyTransition { get }
}

extension AnyTransition {
    /// The transition, type-erased. An app's own transition is the identity transition here.
    nonisolated public init<T: Transition>(_ transition: T) {
        if let convertible = transition as? any _AnyTransitionConvertible {
            self = convertible._anyTransition
        } else {
            self = .identity
        }
    }

    /// The transition's effects at `phase`, painted on `content` from its size.
    @MainActor package func _body<C: View>(_ content: C, phase: TransitionPhase) -> some View {
        let phaseEffects: Effects? = phase == .identity ? nil : self.effects(insertion: phase == .willAppear)
        return content.modifier(_VisualEffectModifier(source: .geometry { proxy in
            guard let effects = phaseEffects else { return [] }
            var steps: [_VisualEffectStep] = []
            if effects.scale != 1 {
                steps.append(.scale(CGSize(width: effects.scale, height: effects.scale), anchor: effects.scaleAnchor))
            }
            let offset = CGSize(width: effects.fraction.width * proxy.size.width + effects.points.width,
                                height: effects.fraction.height * proxy.size.height + effects.points.height)
            if offset != .zero { steps.append(.offset(offset)) }
            if effects.fades { steps.append(.opacity(0)) }
            return steps
        }))
    }
}

extension View {
    /// Associates a transition with the view.
    nonisolated public func transition<T: Transition>(_ transition: T) -> some View {
        modifier(_TransitionModifier(transition: AnyTransition(transition)))
    }
}

// MARK: - Combining

/// Two transitions applied together (`combined(with:)`).
public struct _CombinedTransition<First: Transition, Second: Transition> {
    package let first: First
    package let second: Second
}

extension _CombinedTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        second.apply(content: first.apply(content: content, phase: phase), phase: phase)
    }

    public static var properties: TransitionProperties {
        TransitionProperties(hasMotion: First.properties.hasMotion || Second.properties.hasMotion)
    }
}

extension _CombinedTransition: _AnyTransitionConvertible {
    nonisolated package var _anyTransition: AnyTransition { AnyTransition(first).combined(with: AnyTransition(second)) }
}

/// A transition with an animation attached (`animation(_:)`).
public struct _AnimatedTransition<Base: Transition> {
    package let base: Base
    package let animation: Animation?
}

extension _AnimatedTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        base.apply(content: content, phase: phase)
    }

    public static var properties: TransitionProperties { Base.properties }
}

extension _AnimatedTransition: _AnyTransitionConvertible {
    nonisolated package var _anyTransition: AnyTransition { AnyTransition(base).animation(animation) }
}

/// A transition that inserts the view with one transition and removes it with another.
public struct AsymmetricTransition<Insertion: Transition, Removal: Transition> {
    /// The transition the view is inserted with.
    public var insertion: Insertion
    /// The transition the view is removed with.
    public var removal: Removal

    nonisolated public init(insertion: Insertion, removal: Removal) {
        self.insertion = insertion
        self.removal = removal
    }
}

extension AsymmetricTransition: Transition {
    @ViewBuilder
    public func body(content: Content, phase: TransitionPhase) -> some View {
        if phase == .didDisappear {
            removal.apply(content: content, phase: phase)
        } else {
            insertion.apply(content: content, phase: phase)
        }
    }

    public static var properties: TransitionProperties {
        TransitionProperties(hasMotion: Insertion.properties.hasMotion || Removal.properties.hasMotion)
    }
}

extension AsymmetricTransition: _AnyTransitionConvertible {
    nonisolated package var _anyTransition: AnyTransition {
        .asymmetric(insertion: AnyTransition(insertion), removal: AnyTransition(removal))
    }
}

extension AsymmetricTransition: Sendable where Insertion: Sendable, Removal: Sendable {}

// MARK: - Built-in transitions

/// A transition that leaves the view as it is.
public struct IdentityTransition: Sendable {
    public init() {}
}

extension IdentityTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View { content }
    public static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
    nonisolated package var _anyTransition: AnyTransition { .identity }
}

/// A transition from transparent to opaque on insertion, and back on removal.
public struct OpacityTransition: Sendable {
    public init() {}
}

extension OpacityTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        AnyTransition.opacity._body(content, phase: phase)
    }
    public static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
    nonisolated package var _anyTransition: AnyTransition { .opacity }
}

/// A transition that moves the view in from, and out towards, an edge.
public struct MoveTransition: Sendable {
    /// The edge the view moves from and towards.
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }
}

extension MoveTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        _anyTransition._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .move(edge: edge) }
}

/// A transition that offsets the view by a fixed amount.
public struct OffsetTransition: Sendable {
    /// How far the view is offset.
    public var offset: CGSize
    public init(_ offset: CGSize) { self.offset = offset }
}

extension OffsetTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        _anyTransition._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .offset(offset) }
}

/// A transition that scales the view about an anchor.
public struct ScaleTransition: Sendable {
    /// The scale at the removed end.
    public var scale: Double
    /// The point the view scales about.
    public var anchor: UnitPoint
    public init(_ scale: Double, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }
}

extension ScaleTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        _anyTransition._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .scale(scale, anchor: anchor) }
}

/// A transition that moves the view in from the leading edge and out towards the trailing edge.
public struct SlideTransition: Sendable {
    public init() {}
}

extension SlideTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        AnyTransition.slide._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .slide }
}

/// A transition that moves the view in from an edge as it fades in, and out towards the
/// opposite edge as it fades out.
public struct PushTransition: Sendable {
    /// The edge the view comes in from.
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }
}

extension PushTransition: Transition, _AnyTransitionConvertible {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        _anyTransition._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .push(from: edge) }
}

extension BlurReplaceTransition: Transition, _AnyTransitionConvertible {
    /// Fades and scales, as `AnyTransition.blurReplace(_:)` does; the blur is not painted.
    public func body(content: Content, phase: TransitionPhase) -> some View {
        _anyTransition._body(content, phase: phase)
    }
    nonisolated package var _anyTransition: AnyTransition { .blurReplace(configuration) }
}

/// A transition that applies an appear or disappear symbol effect to the symbol images inside
/// the view; the other views in it are left as they are.
public struct SymbolEffectTransition: Sendable {
    package let options: SymbolEffectOptions
    package let style: _SymbolTransitionStyle

    public init<T: TransitionSymbolEffect>(effect: T, options: SymbolEffectOptions = .default) {
        self.options = options
        style = _SymbolTransitionStyle(effect, options: options)
    }
}

extension SymbolEffectTransition: Transition, _AnyTransitionConvertible {
    /// The view as it is: the runtime scales and fades, or draws, the symbols inside it.
    public func body(content: Content, phase: TransitionPhase) -> some View { content }
    nonisolated package var _anyTransition: AnyTransition { AnyTransition(kind: .symbolEffect(style)) }
}

// MARK: - Static members

extension Transition where Self == IdentityTransition {
    /// A transition that leaves the view as it is.
    public static var identity: IdentityTransition { IdentityTransition() }
}

extension Transition where Self == OpacityTransition {
    /// A transition from transparent to opaque on insertion, and back on removal.
    public static var opacity: OpacityTransition { OpacityTransition() }
}

extension Transition where Self == MoveTransition {
    /// A transition that moves the view in from, and out towards, `edge`.
    public static func move(edge: Edge) -> MoveTransition { MoveTransition(edge: edge) }
}

extension Transition where Self == OffsetTransition {
    /// A transition that offsets the view by `offset`.
    public static func offset(_ offset: CGSize) -> OffsetTransition { OffsetTransition(offset) }
    /// A transition that offsets the view by the given distances.
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> OffsetTransition {
        OffsetTransition(CGSize(width: x, height: y))
    }
}

extension Transition where Self == ScaleTransition {
    /// A transition that scales the view from nothing about its centre.
    public static var scale: ScaleTransition { ScaleTransition(0) }
    /// A transition that scales the view from `scale` about `anchor`.
    public static func scale(_ scale: Double, anchor: UnitPoint = .center) -> ScaleTransition {
        ScaleTransition(scale, anchor: anchor)
    }
}

extension Transition where Self == SlideTransition {
    /// A transition that moves the view in from the leading edge and out towards the trailing edge.
    public static var slide: SlideTransition { SlideTransition() }
}

extension Transition where Self == PushTransition {
    /// A transition that pushes the view in from `edge` and out towards the opposite edge.
    public static func push(from edge: Edge) -> PushTransition { PushTransition(edge: edge) }
}

extension Transition where Self == BlurReplaceTransition {
    /// Blurs and scales the view as it is inserted and removed (fades and scales here).
    public static var blurReplace: BlurReplaceTransition { BlurReplaceTransition() }
    /// The blur replace transition with `configuration`'s scaling.
    public static func blurReplace(_ configuration: BlurReplaceTransition.Configuration = .downUp) -> BlurReplaceTransition {
        BlurReplaceTransition(configuration: configuration)
    }
}

extension Transition where Self == SymbolEffectTransition {
    /// The appear and disappear symbol effects on the symbols inside the view.
    public static var symbolEffect: SymbolEffectTransition { SymbolEffectTransition(effect: AppearSymbolEffect()) }
    /// The symbol effect transition with `effect` and its options.
    public static func symbolEffect<T: TransitionSymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default) -> SymbolEffectTransition {
        SymbolEffectTransition(effect: effect, options: options)
    }
}
