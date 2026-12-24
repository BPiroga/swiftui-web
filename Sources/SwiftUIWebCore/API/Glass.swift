// Liquid Glass (iOS 26; Docs/coverage.md: `.glass` and `.glassProminent` button styles in 3
// apps, `glassEffect` in 2). The glass draws as a material in the shape: the regular material
// for `.regular`, the ultra-thin one for `.clear`, nothing for `.identity`, with the tint laid
// over it. The refraction and the morphing between glass shapes in a container are not drawn,
// so `GlassEffectContainer` lays out its content and `glassEffectID` keeps nothing. The glass
// button styles draw as the bordered and prominent ones.

/// The configuration of a Liquid Glass material.
public struct Glass: Equatable, Sendable {
    package enum Variant: Equatable, Sendable { case regular, clear, identity }
    package var variant: Variant
    package var tintColor: Color?
    package var isInteractive = false

    package init(variant: Variant) { self.variant = variant }

    /// The regular variant of glass.
    public static var regular: Glass { Glass(variant: .regular) }
    /// The clear variant of glass, more transparent than the regular one.
    public static var clear: Glass { Glass(variant: .clear) }
    /// Glass that draws nothing.
    public static var identity: Glass { Glass(variant: .identity) }

    /// The glass tinted with a colour.
    public func tint(_ color: Color?) -> Glass {
        var copy = self
        copy.tintColor = color
        return copy
    }

    /// The glass reacting to touches (it does not here).
    public func interactive(_ isEnabled: Bool = true) -> Glass {
        var copy = self
        copy.isInteractive = isEnabled
        return copy
    }
}

/// A transition of glass shapes between states in a container.
public struct GlassEffectTransition: Equatable, Sendable {
    package let value: Int
    public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition(value: 0) }
    public static func matchedGeometry(properties: MatchedGeometryProperties = .frame, anchor: UnitPoint = .center) -> GlassEffectTransition { GlassEffectTransition(value: 0) }
    public static var materialize: GlassEffectTransition { GlassEffectTransition(value: 1) }
    public static var identity: GlassEffectTransition { GlassEffectTransition(value: 2) }
}

/// The default shape of a glass effect, a capsule. `glassEffect(_:)` draws in this shape.
public struct DefaultGlassEffectShape: Shape {
    nonisolated public init() {}
    nonisolated public func path(in rect: CGRect) -> Path { Capsule().path(in: rect) }
    public typealias AnimatableData = EmptyAnimatableData
}

extension View {
    /// Applies the glass effect behind the view, in a capsule.
    nonisolated public func glassEffect(_ glass: Glass = .regular) -> some View {
        glassEffect(glass, in: DefaultGlassEffectShape())
    }

    /// Applies the glass effect behind the view, in the given shape.
    nonisolated public func glassEffect<S: Shape>(_ glass: Glass = .regular, in shape: S) -> some View {
        background(_GlassBackground(glass: glass, shape: AnyShape(shape)))
    }

    /// Extends the view under the safe area around it with mirrored, blurred copies. A page has
    /// no safe area for the copies to fill, so the view is drawn as it is.
    nonisolated public func backgroundExtensionEffect() -> some View { self }

    /// Extends the view under the safe area when `isEnabled` (drawn as it is here, as above).
    nonisolated public func backgroundExtensionEffect(isEnabled: Bool) -> some View { self }

    /// Associates an identity with the view's glass, for morphing between states.
    nonisolated public func glassEffectID<ID: Hashable & Sendable>(_ id: ID?, in namespace: Namespace.ID) -> some View { self }

    /// Joins the view's glass with others of the same identity into one shape.
    nonisolated public func glassEffectUnion<ID: Hashable & Sendable>(id: ID?, namespace: Namespace.ID) -> some View { self }

    /// The transition of the view's glass as it is added or removed.
    nonisolated public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View { self }
}

/// The glass behind a view: the material in the shape and the tint over it.
struct _GlassBackground: View {
    let glass: Glass
    let shape: AnyShape

    nonisolated init(glass: Glass, shape: AnyShape) {
        self.glass = glass
        self.shape = shape
    }

    var body: some View {
        if glass.variant == .identity {
            Color.clear
        } else {
            ZStack {
                shape.fill(Material(thickness: glass.variant == .clear ? .ultraThin : .regular))
                if let tint = glass.tintColor { shape.fill(tint.opacity(0.35)) }
            }
        }
    }
}

/// A container that combines the glass of the views in it (it lays them out as a stack would
/// not: the content is shown as it is).
public struct GlassEffectContainer<Content: View>: View {
    let content: Content

    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View { content }
}

/// A button style that draws the button on glass. Apple's is a primitive style (an app returns
/// it as `some PrimitiveButtonStyle`); its body is a button drawn bordered.
public struct GlassButtonStyle {
    package let glass: Glass
    @preconcurrency nonisolated public init() { glass = .regular }
    @preconcurrency nonisolated public init(_ glass: Glass) { self.glass = glass }
}

extension GlassButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        let action = configuration.action
        return Button(role: configuration.role, action: { action.run() }) { configuration.label }
            .buttonStyle(_GlassBodyStyle(kind: .bordered))
    }
}

/// A button style that draws the button on glass tinted with the accent colour: a primitive
/// style, as Apple's is.
public struct GlassProminentButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension GlassProminentButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        let action = configuration.action
        return Button(role: configuration.role, action: { action.run() }) { configuration.label }
            .buttonStyle(_GlassBodyStyle(kind: .prominent))
    }
}

/// The look inside a glass style's button (setting it clears the primitive style, so the inner
/// button draws rather than restyling itself).
struct _GlassBodyStyle: ButtonStyle {
    let kind: _PlatformButtonBody.Kind
    @Environment(\.platformProfile) private var profile
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        if kind == .bordered, profile.metrics.barsUseDeviceSafeArea {
            // iPhone, iOS 26: the bars' glass behind the label.
            let size = _ButtonSizeMetrics(controlSize, metrics: profile.metrics, isIOS: true)
            configuration.label
                .font(size.font)
                .foregroundStyle(_iosButtonTint(configuration.role, enabled: isEnabled, metrics: profile.metrics))
                .padding(.horizontal, size.horizontal)
                .padding(.vertical, size.vertical)
                .frame(minWidth: size.height, minHeight: size.height)
                .background(Capsule().fill(Material(thickness: .systemGlass)))
                .opacity(configuration.isPressed ? 0.6 : 1)
                .modifier(_PlainSpacingModifier())
        } else {
            _PlatformButtonBody(configuration: configuration, kind: kind)
        }
    }
}

extension PrimitiveButtonStyle where Self == GlassButtonStyle {
    /// A button style that draws the button on glass.
    public static var glass: GlassButtonStyle { GlassButtonStyle() }
    /// A button style that draws the button on the given glass.
    public static func glass(_ glass: Glass) -> GlassButtonStyle { GlassButtonStyle(glass) }
}

extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle {
    /// A button style that draws the button on prominent glass.
    public static var glassProminent: GlassProminentButtonStyle { GlassProminentButtonStyle() }
}

/// Liquid Glass as the system's own bars, bar buttons and search fields wear it on an iPhone:
/// the content beneath blurred under a thin tint, a hairline around the shape, a soft shadow.
@MainActor
package enum _GlassPainter {
    package static func paint(_ shape: Path, in rect: CGRect, radius: CGFloat, environment: EnvironmentValues, into list: inout DisplayList) {
        let dark = environment.colorScheme == .dark
        if !dark {
            for (spread, alpha) in [(8.0, 0.003), (16.0, 0.004), (26.0, 0.003)] {
                list.append(.fillRRect(rect.insetBy(dx: -spread / 2, dy: -spread / 2).offsetBy(dx: 0, dy: spread / 3), cornerRadius: radius + spread / 2, RGBA(red: 0, green: 0, blue: 0, alpha: alpha)))
            }
        }
        if environment.accessibilityReduceTransparency {
            list.append(.fillPath(shape, dark ? RGBA(r: 28, g: 38, b: 46) : RGBA(r: 252, g: 252, b: 252), eoFill: false))
        } else {
            list.append(.backdropBlur(shape, bounds: rect, radius: 6))
            list.append(.fillPath(shape, dark ? RGBA(red: 0.55, green: 0.66, blue: 0.72, alpha: 0.2) : RGBA(red: 0.99, green: 0.99, blue: 0.99, alpha: 0.72), eoFill: false))
        }
        // Its contour runs just outside it: 215 over white, a third of a point wide (iPhone 17).
        let grow = CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: (rect.width + 0.5) / max(1, rect.width), y: (rect.height + 0.5) / max(1, rect.height)).translatedBy(x: -rect.midX, y: -rect.midY)
        list.append(.strokePath(shape.applying(grow), style: StrokeStyle(lineWidth: 0.5), dark ? RGBA(red: 1, green: 1, blue: 1, alpha: 0.18) : RGBA(red: 0, green: 0, blue: 0, alpha: 0.13)))
    }
}
