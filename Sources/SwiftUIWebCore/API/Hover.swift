// Pointer hovering: `onHover`, `onContinuousHover`, `help` (a tooltip) and `pointerStyle`. The
// runtime tracks the pointer between presses (hosts forward every move and the leave event);
// nodes conforming to `_HoverTracking` hear when the pointer enters, moves within and leaves
// their frame.

/// The phases of a continuous hover.
public enum HoverPhase: Equatable, Sendable {
    /// The pointer is over the view, at the given location in the requested coordinate space.
    case active(CGPoint)
    case ended
}

/// The appearance of the pointer over a view (`pointerStyle`).
public struct PointerStyle: Equatable, Sendable {
    /// The CSS cursor the browser host uses.
    package let css: String
    package init(css: String) { self.css = css }

    public static let `default` = PointerStyle(css: "default")
    public static let link = PointerStyle(css: "pointer")
    public static let grabIdle = PointerStyle(css: "grab")
    public static let grabActive = PointerStyle(css: "grabbing")
    public static let horizontalText = PointerStyle(css: "text")
    public static let verticalText = PointerStyle(css: "vertical-text")
    public static let rectSelection = PointerStyle(css: "crosshair")
    public static let zoomIn = PointerStyle(css: "zoom-in")
    public static let zoomOut = PointerStyle(css: "zoom-out")

    public static func columnResize(directions: HorizontalDirection.Set = .all) -> PointerStyle {
        PointerStyle(css: directions == .leading ? "w-resize" : directions == .trailing ? "e-resize" : "col-resize")
    }

    public static func rowResize(directions: VerticalDirection.Set = .all) -> PointerStyle {
        PointerStyle(css: directions == .up ? "n-resize" : directions == .down ? "s-resize" : "row-resize")
    }

    public static func frameResize(position: FrameResizePosition, directions: FrameResizeDirection.Set = .all) -> PointerStyle {
        switch position {
        case .top, .bottom: return PointerStyle(css: "ns-resize")
        case .leading, .trailing: return PointerStyle(css: "ew-resize")
        case .topLeading, .bottomTrailing: return PointerStyle(css: "nwse-resize")
        case .topTrailing, .bottomLeading: return PointerStyle(css: "nesw-resize")
        }
    }
}

public enum HorizontalDirection: Int8, CaseIterable, Sendable {
    case leading, trailing

    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let leading = Set(rawValue: 1 << 0)
        public static let trailing = Set(rawValue: 1 << 1)
        public static let all: Set = [.leading, .trailing]
        /// The set holding one direction.
        public init(_ direction: HorizontalDirection) { self = direction == .leading ? .leading : .trailing }
    }
}

public enum VerticalDirection: Int8, CaseIterable, Sendable {
    case up, down

    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let up = Set(rawValue: 1 << 0)
        public static let down = Set(rawValue: 1 << 1)
        public static let all: Set = [.up, .down]
        /// The set holding one direction.
        public init(_ direction: VerticalDirection) { self = direction == .up ? .up : .down }
    }
}

public enum FrameResizePosition: Int8, CaseIterable, Sendable {
    case top, leading, bottom, trailing, topLeading, topTrailing, bottomLeading, bottomTrailing
}

public enum FrameResizeDirection: Int8, CaseIterable, Sendable {
    case inward, outward

    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let inward = Set(rawValue: 1 << 0)
        public static let outward = Set(rawValue: 1 << 1)
        public static let all: Set = [.inward, .outward]
    }
}

/// `onHover`: the action hears when the pointer enters or leaves the content.
public struct _HoverModifier {
    package let action: @MainActor (Bool) -> Void
    public init(action: @escaping @MainActor (Bool) -> Void) { self.action = action }
}

extension _HoverModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        HoverNode(context)
    }
}

/// `onContinuousHover`: the action follows the pointer over the content.
public struct _ContinuousHoverModifier {
    package let coordinateSpace: CoordinateSpace
    package let action: @MainActor (HoverPhase) -> Void
    public init(coordinateSpace: CoordinateSpace, action: @escaping @MainActor (HoverPhase) -> Void) {
        self.coordinateSpace = coordinateSpace
        self.action = action
    }
}

extension _ContinuousHoverModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        ContinuousHoverNode(context)
    }
}

/// `help`: a tooltip after the pointer rests on the content.
@frozen
public struct _HelpModifier: Equatable {
    public var text: String
    public init(text: String) { self.text = text }
}

extension _HelpModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        HelpNode(context)
    }
}

/// `pointerStyle`: the pointer's look over the content.
@frozen
public struct _PointerStyleModifier: Equatable {
    public var style: PointerStyle?
    public init(style: PointerStyle?) { self.style = style }
}

extension _PointerStyleModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        PointerStyleNode(context)
    }
}

extension View {
    /// Calls `action` with `true` when the pointer enters this view's frame and `false` when it
    /// leaves (or leaves the window).
    nonisolated public func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_HoverModifier(action: { action($0) }))
    }

    /// Calls `action` with the pointer's location while it is over this view (in the view's
    /// own space, or the window's for `.global`), then with `.ended`.
    nonisolated public func onContinuousHover(coordinateSpace: CoordinateSpace = .local, perform action: @escaping @MainActor (HoverPhase) -> Void) -> some View {
        modifier(_ContinuousHoverModifier(coordinateSpace: coordinateSpace, action: action))
    }

    /// Calls `action` while the pointer is over this view, in the given coordinate space.
    nonisolated public func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol, perform action: @escaping @MainActor (HoverPhase) -> Void) -> some View {
        modifier(_ContinuousHoverModifier(coordinateSpace: coordinateSpace.coordinateSpace, action: action))
    }

    /// Shows `text` as a tooltip when the pointer rests on this view.
    nonisolated public func help(_ text: Text) -> some View {
        modifier(_HelpModifier(text: text._plainString))
    }

    /// Shows the string as a tooltip when the pointer rests on this view.
    nonisolated public func help(_ textKey: LocalizedStringKey) -> some View {
        modifier(_HelpModifier(text: Text(textKey)._plainString))
    }

    /// Shows the string as a tooltip when the pointer rests on this view.
    nonisolated public func help<S: StringProtocol>(_ text: S) -> some View {
        modifier(_HelpModifier(text: String(text)))
    }

    /// Sets the pointer's appearance while it is over this view (`nil` restores the default).
    nonisolated public func pointerStyle(_ style: PointerStyle?) -> some View {
        modifier(_PointerStyleModifier(style: style))
    }
}

// MARK: - Hover effects (sw-hover-looks)

/// An effect applied when the pointer hovers over a view (iPadOS pointer effects; macOS views
/// take none, as SwiftUI's).
public struct HoverEffect: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, highlight, lift, empty }
    package let kind: Kind

    /// An effect that attempts to determine the effect automatically (the highlight here).
    public static let automatic = HoverEffect(kind: .automatic)
    /// The pointer slides under the view and morphs into a translucent rounded rectangle.
    public static let highlight = HoverEffect(kind: .highlight)
    /// The view scales up with a shadow while the pointer hides.
    public static let lift = HoverEffect(kind: .lift)
}

extension HoverEffect {
    /// Creates an effect from a custom hover effect: the pointer look its body resolves to, or
    /// none for an empty or disabled one.
    public init<E: CustomHoverEffect>(_ effect: E) {
        self.init(kind: _resolveHoverEffect(effect)?.kind ?? .empty)
    }
}

extension View {
    /// Applies a pointer hover effect to the view.
    nonisolated public func hoverEffect(_ effect: HoverEffect = .automatic) -> some View {
        modifier(_HoverEffectModifier(effect: effect, isEnabled: nil))
    }

    /// Applies a pointer hover effect to the view, on or off.
    nonisolated public func hoverEffect(_ effect: HoverEffect = .automatic, isEnabled: Bool) -> some View {
        modifier(_HoverEffectModifier(effect: effect, isEnabled: isEnabled))
    }

    /// Adds a condition that controls whether this view and its subviews display hover effects.
    nonisolated public func hoverEffectDisabled(_ disabled: Bool = true) -> some View {
        environment(\._hoverEffectsEnabled, !disabled)
    }

    /// Sets the default hover effect for views in the hierarchy (nil removes it).
    nonisolated public func defaultHoverEffect(_ effect: HoverEffect?) -> some View {
        environment(\._defaultHoverEffect, effect)
    }
}

// MARK: - Custom hover effects

/// A hover effect built from other effects. Here an effect resolves, through its `body`, to one of
/// the pointer looks (`automatic`, `highlight`, `lift`) or to none.
public protocol CustomHoverEffect {
    /// The effect this effect is made of.
    associatedtype Body: CustomHoverEffect
    /// The effect `body(content:)` starts from.
    typealias Content = EmptyHoverEffect
    /// Builds this effect from `content`.
    func body(content: Content) -> Body
}

/// An effect that resolves to a pointer look itself, with no body to follow.
package protocol _PrimitiveHoverEffect {
    var _resolvedHoverEffect: HoverEffect? { get }
}

extension Never: CustomHoverEffect {
    public func body(content: EmptyHoverEffect) -> Never { switch self {} }
}

extension CustomHoverEffect where Body == Never {
    public func body(content: EmptyHoverEffect) -> Never {
        preconditionFailure("\(Self.self) is a primitive hover effect")
    }
}

/// The pointer look an effect resolves to, or nil for none.
package func _resolveHoverEffect<E: CustomHoverEffect>(_ effect: E) -> HoverEffect? {
    if let primitive = effect as? any _PrimitiveHoverEffect { return primitive._resolvedHoverEffect }
    if E.Body.self == Never.self { return nil }
    return _resolveHoverEffect(effect.body(content: EmptyHoverEffect()))
}

/// An effect that changes nothing on hover.
public struct EmptyHoverEffect: CustomHoverEffect, _PrimitiveHoverEffect {
    public typealias Body = Never
    public init() {}
    package var _resolvedHoverEffect: HoverEffect? { nil }
}

/// The default effect for the surrounding context (`defaultHoverEffect`, else the highlight).
public struct AutomaticHoverEffect: CustomHoverEffect, _PrimitiveHoverEffect {
    public typealias Body = Never
    public init() {}
    package var _resolvedHoverEffect: HoverEffect? { .automatic }
}

/// A translucent rounded rectangle under the view while the pointer is over it.
public struct HighlightHoverEffect: CustomHoverEffect, _PrimitiveHoverEffect {
    public typealias Body = Never
    public init() {}
    package var _resolvedHoverEffect: HoverEffect? { .highlight }
}

/// The view scales up with a shadow while the pointer is over it.
public struct LiftHoverEffect: CustomHoverEffect, _PrimitiveHoverEffect {
    public typealias Body = Never
    public init() {}
    package var _resolvedHoverEffect: HoverEffect? { .lift }
}

/// An effect switched off by `hoverEffectDisabled(_:)`.
public struct _DisabledHoverEffect<Base: CustomHoverEffect>: CustomHoverEffect, _PrimitiveHoverEffect {
    public typealias Body = Never
    package let base: Base
    package let disabled: Bool
    package var _resolvedHoverEffect: HoverEffect? { disabled ? nil : _resolveHoverEffect(base) }
}

extension CustomHoverEffect where Self == AutomaticHoverEffect {
    /// The default effect for the surrounding context.
    public static var automatic: AutomaticHoverEffect { AutomaticHoverEffect() }
}

extension CustomHoverEffect where Self == HighlightHoverEffect {
    /// The highlight effect.
    public static var highlight: HighlightHoverEffect { HighlightHoverEffect() }
}

extension CustomHoverEffect where Self == LiftHoverEffect {
    /// The lift effect.
    public static var lift: LiftHoverEffect { LiftHoverEffect() }
}

extension CustomHoverEffect where Self == EmptyHoverEffect {
    /// An effect that changes nothing on hover.
    public static var empty: EmptyHoverEffect { EmptyHoverEffect() }
}

extension CustomHoverEffect {
    /// Turns this effect off when `disabled` is true.
    public func hoverEffectDisabled(_ disabled: Bool = true) -> some CustomHoverEffect {
        _DisabledHoverEffect(base: self, disabled: disabled)
    }
}

extension View {
    /// Applies a custom hover effect to the view; an effect that resolves to none paints nothing.
    @_disfavoredOverload
    nonisolated public func hoverEffect(_ effect: some CustomHoverEffect, isEnabled: Bool = true) -> some View {
        let resolved = _resolveHoverEffect(effect)
        return modifier(_HoverEffectModifier(effect: resolved ?? .automatic, isEnabled: resolved == nil ? false : isEnabled))
    }
}

extension EnvironmentValues {
    /// Whether views here may show hover effects (`hoverEffectDisabled` turns it off).
    public var isHoverEffectEnabled: Bool {
        get { self[HoverEffectsEnabledKey.self] }
        set { self[HoverEffectsEnabledKey.self] = newValue }
    }
}

package struct HoverEffectsEnabledKey: EnvironmentKey { package static let defaultValue = true }
package struct DefaultHoverEffectKey: EnvironmentKey { package static let defaultValue: HoverEffect? = nil }

extension EnvironmentValues {
    package var _hoverEffectsEnabled: Bool {
        get { self[HoverEffectsEnabledKey.self] }
        set { self[HoverEffectsEnabledKey.self] = newValue }
    }
    package var _defaultHoverEffect: HoverEffect? {
        get { self[DefaultHoverEffectKey.self] }
        set { self[DefaultHoverEffectKey.self] = newValue }
    }
}

/// `hoverEffect`: the content takes the effect while the pointer is over it (`HoverEffectNode`).
public struct _HoverEffectModifier {
    package let effect: HoverEffect
    package let isEnabled: Bool?
    public init(effect: HoverEffect, isEnabled: Bool?) {
        self.effect = effect
        self.isEnabled = isEnabled
    }
}

extension _HoverEffectModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        HoverEffectNode(context)
    }
}
