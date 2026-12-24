#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A color or pattern to use when rendering a shape.
public protocol ShapeStyle: Sendable {
    /// The type of shape style this will resolve to: an app's style returns another style from
    /// `resolve(in:)`; the system styles are primitive and resolve to `Never`.
    associatedtype Resolved: ShapeStyle = Never
    /// Evaluate to a resolved shape style given the current environment.
    func resolve(in environment: EnvironmentValues) -> Resolved
}

extension ShapeStyle where Resolved == Never {
    /// A primitive style paints itself and never resolves to another.
    public func resolve(in environment: EnvironmentValues) -> Never {
        fatalError("\(Self.self) is a primitive shape style")
    }
}

extension Never: ShapeStyle {
    public typealias Resolved = Never
}

extension ShapeStyle {
    /// The style an app's style resolves to in `environment`, followed through further app
    /// styles; nil for a primitive style.
    package func _resolvedCustomStyle(in environment: EnvironmentValues) -> (any ShapeStyle)? {
        guard Resolved.self != Never.self, !(self is Color) else { return nil }
        let resolved = resolve(in: environment)
        return resolved._resolvedCustomStyle(in: environment) ?? resolved
    }
}

extension Color: ShapeStyle {}

package struct ForegroundStyleKey: EnvironmentKey {
    package static let defaultValue: Color? = nil
}

package struct ForegroundGradientKey: EnvironmentKey {
    package static let defaultValue: (any _GradientStyle)? = nil
}

extension EnvironmentValues {
    /// The foreground colour set by `foregroundStyle`/`foregroundColor`, if any.
    package var foregroundColor: Color? {
        get { self[ForegroundStyleKey.self] }
        set { self[ForegroundStyleKey.self] = newValue }
    }

    /// A gradient set by `foregroundStyle`: text draws with it (Docs/elements/Gradient.md); a
    /// colour set afterwards clears it.
    package var foregroundGradient: (any _GradientStyle)? {
        get { self[ForegroundGradientKey.self] }
        set { self[ForegroundGradientKey.self] = newValue }
    }
}

/// A shape style that takes its levels from the current foreground style: `.primary` keeps it,
/// the lower levels fade it (approximate: 50 %, 35 %, 25 % and 18 % of its opacity).
public struct HierarchicalShapeStyle: ShapeStyle, Hashable, Sendable {
    package let level: Int
    package init(level: Int) { self.level = level }

    public static let primary = HierarchicalShapeStyle(level: 0)
    public static let secondary = HierarchicalShapeStyle(level: 1)
    public static let tertiary = HierarchicalShapeStyle(level: 2)
    public static let quaternary = HierarchicalShapeStyle(level: 3)
    public static let quinary = HierarchicalShapeStyle(level: 4)

    package var opacity: Double { [1, 0.5, 0.35, 0.25, 0.18][min(level, 4)] }

    /// The colour a level below the first resolves to when no foreground colour is set: the
    /// secondary label, then on macOS the primary faded by the level; on an iPhone the tertiary
    /// and quaternary labels are the secondary at half and 0.3 (ios/color/system: (60, 60, 67)
    /// at 60 %, 30 % and 18 %).
    package func color(foreground: Color?, isIOS: Bool) -> Color {
        if let foreground { return foreground.opacity(opacity) }
        if level == 1 { return Color.secondary }
        if isIOS { return Color.secondary.opacity(level == 2 ? 0.5 : 0.3) }
        return Color.primary.opacity(opacity)
    }
}

/// A background material: the content beneath, blurred, under a tint of the appearance's
/// ground (`ultraThin` … `ultraThick`, and `bar`, the material of a toolbar). The substrate
/// blurs what the view is over (`backdropBlur`); the tint is white in the light appearance and
/// near-black in the dark one, at an alpha that grows with the thickness (iOS 17 measured
/// over black and white: ultra-thin 0.55 / thin 0.7 / regular 0.82 / thick 0.9 / ultra-thick
/// 0.96; the bar is the regular material).
public struct Material: ShapeStyle, Hashable, Sendable {
    package enum Thickness: Hashable, Sendable { case ultraThin, thin, regular, thick, ultraThick, bar, systemGlass }
    package let thickness: Thickness
    package init(thickness: Thickness) { self.thickness = thickness }

    public static let ultraThinMaterial = Material(thickness: .ultraThin)
    public static let thinMaterial = Material(thickness: .thin)
    public static let regularMaterial = Material(thickness: .regular)
    public static let thickMaterial = Material(thickness: .thick)
    public static let ultraThickMaterial = Material(thickness: .ultraThick)
    public static let bar = Material(thickness: .bar)
    // Apple's own spellings on the type (`Material.regular`).
    public static let ultraThin = Material(thickness: .ultraThin)
    public static let thin = Material(thickness: .thin)
    public static let regular = Material(thickness: .regular)
    public static let thick = Material(thickness: .thick)
    public static let ultraThick = Material(thickness: .ultraThick)

    package var tintAlpha: Double {
        switch thickness {
        case .ultraThin: return 0.55
        case .thin: return 0.7
        case .regular, .bar, .systemGlass: return 0.82
        case .thick: return 0.9
        case .ultraThick: return 0.96
        }
    }
    package var blurRadius: CGFloat {
        switch thickness {
        case .ultraThin: return 12
        case .thin: return 16
        case .regular, .bar, .systemGlass: return 20
        case .thick: return 24
        case .ultraThick: return 28
        }
    }

    /// The tint over the blur, for the appearance.
    package func tint(in environment: EnvironmentValues) -> RGBA {
        environment.colorScheme == .dark ? RGBA(red: 0.12, green: 0.12, blue: 0.12, alpha: tintAlpha) : RGBA(red: 1, green: 1, blue: 1, alpha: tintAlpha)
    }

    /// Paints the material under `path`: the backdrop blurred within it, then the tint.
    @MainActor
    package func _fill(_ path: Path, in bounds: CGRect, environment: EnvironmentValues, into list: inout DisplayList) {
        if thickness == .systemGlass {
            _GlassPainter.paint(path, in: bounds, radius: min(bounds.width, bounds.height) / 2, environment: environment, into: &list)
            return
        }
        list.append(.backdropBlur(path, bounds: bounds, radius: blurRadius))
        list.append(.fillPath(path, tint(in: environment), eoFill: false))
    }
}

extension ShapeStyle where Self == Material {
    public static var ultraThinMaterial: Material { .ultraThinMaterial }
    public static var thinMaterial: Material { .thinMaterial }
    public static var regularMaterial: Material { .regularMaterial }
    public static var thickMaterial: Material { .thickMaterial }
    public static var ultraThickMaterial: Material { .ultraThickMaterial }
    public static var bar: Material { .bar }
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
    public static var quinary: HierarchicalShapeStyle { .quinary }
}

extension View {
    /// Sets a view's foreground elements to use a given style: a colour or a gradient replaces
    /// the inherited style; a hierarchical style keeps it (`.primary`) or fades it; other styles
    /// (`.foreground`) leave it.
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\.self) { environment in
            let style: any ShapeStyle = (style as? AnyShapeStyle)?.base ?? style
            if let color = style._asColor {
                environment.foregroundColor = color
                environment.foregroundGradient = nil
            } else if let level = style as? HierarchicalShapeStyle {
                if level.level > 0 {
                    // Fading a gradient is not supported: the level applies to the colour.
                    environment.foregroundColor = level.color(foreground: environment.foregroundColor, isIOS: environment.platformProfile.isIOS)
                    environment.foregroundGradient = nil
                }
            } else {
                // Gradient conformances are main-actor isolated; the cast must run there.
                let gradient: (any _GradientStyle)? = MainActor.assumeIsolated { style as? any _GradientStyle }
                if let gradient { environment.foregroundGradient = gradient }
            }
        }
    }

    /// Sets the color of the foreground elements displayed by this view.
    nonisolated public func foregroundColor(_ color: Color?) -> some View {
        transformEnvironment(\.self) { environment in
            environment.foregroundColor = color
            environment.foregroundGradient = nil
        }
    }
}

/// A gradient style held by a `Text` (a class so the text's modifiers stay `Equatable`).
package final class _GradientBox: Equatable, @unchecked Sendable {
    package let style: any _GradientStyle
    package init(_ style: any _GradientStyle) { self.style = style }
    package static func == (lhs: _GradientBox, rhs: _GradientBox) -> Bool { lhs === rhs }
}

/// The background style: the window's ground (white in the light appearance, black in the
/// dark one on iOS), as `.fill(.background)` paints it.
public struct BackgroundStyle: ShapeStyle, Hashable, Sendable {
    public init() {}
}

extension ShapeStyle where Self == BackgroundStyle {
    /// The current background style.
    nonisolated public static var background: BackgroundStyle { BackgroundStyle() }
}

package struct BackgroundStyleKey: EnvironmentKey {
    package static let defaultValue: AnyShapeStyle? = nil
}

extension EnvironmentValues {
    /// The style `.background` resolves to below a `backgroundStyle(_:)` (the window's ground
    /// when unset).
    package var _backgroundStyle: AnyShapeStyle? {
        get { self[BackgroundStyleKey.self] }
        set { self[BackgroundStyleKey.self] = newValue }
    }

    /// The style `.background` resolves to in this environment, as `backgroundStyle(_:)` set it;
    /// nil for the window's ground.
    public var backgroundStyle: AnyShapeStyle? {
        get { _backgroundStyle }
        set { _backgroundStyle = newValue }
    }
}

extension View {
    /// Sets the specified style to render backgrounds within the view: `.background` in it
    /// resolves to the style.
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        environment(\._backgroundStyle, AnyShapeStyle(style))
    }
}

/// An overlay fill style for filling shapes: the system fill, a translucent grey (iOS
/// `systemFill`: (120, 120, 128) at 20 % in the light appearance, 36 % in the dark one).
public struct FillShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if environment.platformProfile.isIOS {
            return RGBA(r: 120, g: 120, b: 128, a: environment._isDark ? 0.36 : 0.2)
        }
        return environment._ink(0.1)
    }
}

extension ShapeStyle where Self == FillShapeStyle {
    /// An overlay fill style for filling shapes.
    nonisolated public static var fill: FillShapeStyle { FillShapeStyle() }
}

/// A style appropriate for foreground separator or border lines (iOS `separator`: (60, 60, 67)
/// at 29 % in the light appearance, (84, 84, 88) at 60 % in the dark one).
public struct SeparatorShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if environment.platformProfile.isIOS {
            return environment._isDark ? RGBA(r: 84, g: 84, b: 88, a: 0.6) : RGBA(r: 60, g: 60, b: 67, a: 0.29)
        }
        return environment._ink(0.1)
    }
}

extension ShapeStyle where Self == SeparatorShapeStyle {
    /// A style appropriate for foreground separator or border lines.
    nonisolated public static var separator: SeparatorShapeStyle { SeparatorShapeStyle() }
}

/// A style appropriate for links: the link colour `Link` draws with.
public struct LinkShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        environment.platformProfile.resolve(.link, scheme: environment.colorScheme)
    }
}

extension ShapeStyle where Self == LinkShapeStyle {
    /// A style appropriate for links.
    nonisolated public static var link: LinkShapeStyle { LinkShapeStyle() }
}

/// A style appropriate for placeholder text (iOS `placeholderText`: (60, 60, 67) at 30 % in the
/// light appearance, (235, 235, 245) at 30 % in the dark one; macOS's is the ink at 25 %).
public struct PlaceholderTextShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if environment.platformProfile.isIOS {
            return environment._isDark ? RGBA(r: 235, g: 235, b: 245, a: 0.3) : RGBA(r: 60, g: 60, b: 67, a: 0.3)
        }
        return environment._ink(0.25)
    }
}

extension ShapeStyle where Self == PlaceholderTextShapeStyle {
    /// A style appropriate for placeholder text.
    nonisolated public static var placeholder: PlaceholderTextShapeStyle { PlaceholderTextShapeStyle() }
}

/// A style that marks a selection. An iPhone fills it with the environment's accent colour (its
/// tint); the page has no key-window or focus states to dim it by, so it does the same.
public struct SelectionShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        TintShapeStyle().resolveColor(in: environment)
    }
}

extension ShapeStyle where Self == SelectionShapeStyle {
    /// A style used to visually indicate selection following platform conventions.
    nonisolated public static var selection: SelectionShapeStyle { SelectionShapeStyle() }
}

/// A style that matches the window's background: the window's ground, whatever
/// `backgroundStyle(_:)` says (white or black on iOS; macOS's window colour on a Mac).
public struct WindowBackgroundShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { environment._windowBackground }
}

extension ShapeStyle where Self == WindowBackgroundShapeStyle {
    /// A style appropriate for elements that match the background of their containing window.
    nonisolated public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() }
}

/// A shadow a shape style casts: dropped behind the shape, or inside its edge.
public struct ShadowStyle: Equatable, Sendable {
    package enum Kind: Equatable, Sendable { case drop, inner }
    package let kind: Kind
    package let color: Color
    package let radius: CGFloat
    package let x: CGFloat
    package let y: CGFloat

    /// A shadow behind the shape.
    public static func drop(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .drop, color: color, radius: radius, x: x, y: y)
    }

    /// A shadow inside the shape's edge.
    public static func inner(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .inner, color: color, radius: radius, x: x, y: y)
    }
}

/// A style with a shadow (`.white.shadow(.drop(radius: 2))`). The shape paints in the base
/// style; the shadow is kept for the painter but not drawn yet (Docs/elements/Shape.md).
public struct _ShadowShapeStyle<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package let base: Base
    package let shadow: ShadowStyle
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { base.resolveColor(in: environment) }
}

extension ShapeStyle {
    /// The style with a shadow.
    nonisolated public func shadow(_ style: ShadowStyle) -> _ShadowShapeStyle<Self> {
        _ShadowShapeStyle(base: self, shadow: style)
    }
}

extension ShapeStyle where Self == ForegroundStyle {
    /// The foreground style with a shadow (`.background(.shadow(.drop(radius: 10)), in: shape)`).
    nonisolated public static func shadow(_ style: ShadowStyle) -> _ShadowShapeStyle<ForegroundStyle> {
        ForegroundStyle().shadow(style)
    }

    /// The foreground style at an opacity (`.background(.opacity(0.2), in: .capsule)`).
    nonisolated public static func opacity(_ opacity: Double) -> _ModifiedGradientStyle<ForegroundStyle> {
        ForegroundStyle().opacity(opacity)
    }
}

/// A style composited with a blend mode (`.blue.blendMode(.plusDarker)`): a shape it fills or
/// strokes is blended onto what is behind it; as a colour (text, a resolved tint) it is its base.
public struct _BlendModeShapeStyle<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package let base: Base
    package let blendMode: BlendMode
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { base.resolveColor(in: environment) }
}

/// A style that is another drawn with a blend mode; seen through where a colour is wanted.
package protocol _BlendedStyle {
    var _blendBase: any ShapeStyle { get }
}

extension _BlendModeShapeStyle: _BlendedStyle {
    package var _blendBase: any ShapeStyle { base }
}

extension _BlendModeShapeStyle: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        AnyShapeStyle(base)._resolveGradient(in: bounds, environment: environment)
    }
    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        list.append(.beginBlend(blendMode, bounds: path.boundingRect.union(bounds)))
        AnyShapeStyle(base)._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
        list.append(.endGroup)
    }
    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let reach = -max(style.lineWidth, 1)
        list.append(.beginBlend(blendMode, bounds: path.boundingRect.union(bounds).insetBy(dx: reach, dy: reach)))
        AnyShapeStyle(base)._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
        list.append(.endGroup)
    }
}

extension ShapeStyle {
    /// The style composited onto what is behind it with `mode` (nil draws it normally).
    ///
    /// A colour or gradient is a view too, and `overlay` and `background` take a view or a style,
    /// so `.overlay(Color.black.blendMode(.multiply))` could mean either. The view's
    /// `blendMode(_:)` is what such code has always meant: this one is disfavoured, and its
    /// optional parameter costs the mode a conversion, so it loses to the view's even where the
    /// view-taking `overlay` is disfavoured too.
    @_disfavoredOverload
    nonisolated public func blendMode(_ mode: BlendMode?) -> _BlendModeShapeStyle<Self> {
        _BlendModeShapeStyle(base: self, blendMode: mode ?? .normal)
    }
}

// MARK: - Active appearance

extension Material {
    /// The material with the given look in an active or inactive window. A page's windows are
    /// all drawn active, so the material is the same.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> Material { self }
}

extension ShapeStyle {
    /// The style with the given look in an active or inactive window. A page's windows are all
    /// drawn active, so the style is the same.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some ShapeStyle { self }
}
