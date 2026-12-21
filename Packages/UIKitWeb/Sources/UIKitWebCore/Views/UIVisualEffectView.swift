// UIVisualEffectView (Docs/elements/UIKit/UIView.md): a blur of what lies beneath (the
// substrate's backdropBlur) under a tint, with a content view over it. The materials' sigmas
// and tints are fitted to the iPhone SE simulator's capture of each style over black, blue,
// white and red bands in both appearances (uikit/view/materials, uikit/dark/materials,
// 2026-10-09): a Gaussian of the ground mixed with a flat tint at an alpha, the plain styles
// with the ground saturated. A vibrancy effect view is a transparent container (its content
// draws in its own colours).
import WebFoundation   // `NSObject` (WebFoundation's on wasm, Foundation's elsewhere)

/// An object that provides a visual effect to a visual effect view.
open class UIVisualEffect: NSObject {
    public override init() { super.init() }
}

/// A blur effect in one of the system styles.
open class UIBlurEffect: UIVisualEffect {
    public enum Style: Int, Sendable {
        case extraLight = 0, light, dark, regular, prominent
        case systemUltraThinMaterial, systemThinMaterial, systemMaterial, systemThickMaterial, systemChromeMaterial
        case systemUltraThinMaterialLight, systemThinMaterialLight, systemMaterialLight, systemThickMaterialLight, systemChromeMaterialLight
        case systemUltraThinMaterialDark, systemThinMaterialDark, systemMaterialDark, systemThickMaterialDark, systemChromeMaterialDark
    }
    public let style: Style
    public init(style: Style) {
        self.style = style
        super.init()
    }

    /// The fitted look: the blur's sigma in points and the tint over it, per appearance.
    struct Look {
        let sigma: CGFloat
        let light: RGBA
        let dark: RGBA
        /// The ground's saturation under the tint (the plain styles boost it by 1.6).
        var saturation: Double = 1
        /// The dark appearance's saturation when it differs (the chrome material's 1.3).
        var darkSaturation: Double? = nil
    }

    var look: Look {
        func rgba(_ r: Int, _ g: Int, _ b: Int, _ a: Double) -> RGBA { RGBA(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, alpha: a) }
        let ultraThin = Look(sigma: 20, light: rgba(222, 222, 226, 0.44), dark: rgba(72, 77, 78, 0.46))
        let thin = Look(sigma: 32, light: rgba(245, 250, 252, 0.56), dark: rgba(40, 41, 48, 0.57))
        let material = Look(sigma: 28, light: rgba(245, 249, 249, 0.78), dark: rgba(36, 37, 40, 0.72))
        let thick = Look(sigma: 32, light: rgba(246, 248, 249, 0.93), dark: rgba(31, 30, 34, 0.92))
        let chrome = Look(sigma: 32, light: rgba(255, 255, 255, 0.73), dark: rgba(28, 29, 30, 0.61), darkSaturation: 1.3)
        switch style {
        case .systemUltraThinMaterial: return ultraThin
        case .systemThinMaterial: return thin
        case .systemMaterial: return material
        case .systemThickMaterial: return thick
        case .systemChromeMaterial: return chrome
        case .systemUltraThinMaterialLight: return Look(sigma: ultraThin.sigma, light: ultraThin.light, dark: ultraThin.light)
        case .systemThinMaterialLight: return Look(sigma: thin.sigma, light: thin.light, dark: thin.light)
        case .systemMaterialLight: return Look(sigma: material.sigma, light: material.light, dark: material.light)
        case .systemThickMaterialLight: return Look(sigma: thick.sigma, light: thick.light, dark: thick.light)
        case .systemChromeMaterialLight: return Look(sigma: chrome.sigma, light: chrome.light, dark: chrome.light)
        case .systemUltraThinMaterialDark: return Look(sigma: ultraThin.sigma, light: ultraThin.dark, dark: ultraThin.dark)
        case .systemThinMaterialDark: return Look(sigma: thin.sigma, light: thin.dark, dark: thin.dark)
        case .systemMaterialDark: return Look(sigma: material.sigma, light: material.dark, dark: material.dark)
        case .systemThickMaterialDark: return Look(sigma: thick.sigma, light: thick.dark, dark: thick.dark)
        case .systemChromeMaterialDark: return Look(sigma: chrome.sigma, light: chrome.dark, dark: chrome.dark)
        // The plain styles saturate the ground by 1.6 under a thin tint (regular and light fitted;
        // extra light and prominent are approximate).
        case .regular, .prominent: return Look(sigma: 24, light: rgba(239, 239, 255, 0.33), dark: rgba(27, 29, 30, 0.73), saturation: 1.6)
        case .light: return Look(sigma: 24, light: rgba(239, 239, 255, 0.33), dark: rgba(245, 255, 255, 0.32), saturation: 1.6)
        case .extraLight: return Look(sigma: 24, light: rgba(255, 255, 255, 0.6), dark: rgba(255, 255, 255, 0.6), saturation: 1.6)
        case .dark: return Look(sigma: 16, light: rgba(25, 26, 29, 0.73), dark: rgba(24, 27, 28, 0.73))
        }
    }
}

/// A vibrancy effect over a blur: its view's content shows in its own colours (approximate:
/// UIKit's vibrancy blends it with the blurred ground).
open class UIVibrancyEffect: UIVisualEffect {
    public enum Style: Int, Sendable { case label = 0, secondaryLabel, tertiaryLabel, quaternaryLabel, fill, secondaryFill, tertiaryFill, separator }
    public let blurEffect: UIBlurEffect
    public let style: Style?
    public init(blurEffect: UIBlurEffect, style: Style? = nil) {
        self.blurEffect = blurEffect
        self.style = style
        super.init()
    }
}

/// An object that implements some complex visual effects.
@preconcurrency @MainActor
open class UIVisualEffectView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open var effect: UIVisualEffect? { didSet { setNeedsDisplay() } }
    /// The view for content to be placed over the effect.
    public let contentView = UIView()

    public init(effect: UIVisualEffect?) {
        self.effect = effect
        super.init(frame: .zero)
        contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(contentView)
    }

    public override convenience init(frame: CGRect) {
        self.init(effect: nil)
        self.frame = frame
    }

    override open func layoutSubviews() {
        super.layoutSubviews()
        contentView.frame = bounds
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        if let glass = effect as? UIGlassEffect {
            let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
            GlassPainter.paintPlatter(rect, path: effectPath(rect, glass: true), style: style, clear: glass.style == .clear, tint: glass.tintColor?.rgba(for: style), into: &list)
            return
        }
        guard let blur = effect as? UIBlurEffect else { return }
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        let path = effectPath(rect, glass: false)
        let look = blur.look
        list.append(.backdropBlur(path, bounds: rect, radius: look.sigma, saturation: style == .dark ? (look.darkSaturation ?? look.saturation) : look.saturation))
        list.append(.fillPath(path, style == .dark ? look.dark : look.light))
    }

    /// The effect's outline at `rect` (absolute): each corner at the radius the corner
    /// configuration gives it when one is set (a capsule follows the size), else the layer's
    /// radius on its masked corners. Glass is always continuous; a blur follows the layer's curve.
    func effectPath(_ rect: CGRect, glass: Bool) -> Path {
        let radii: UICornerRadii
        if let configuration = storedCornerConfiguration {
            radii = configuration.radii(for: rect.size)
        } else {
            let radius = max(0, min(layer.cornerRadius, min(rect.width, rect.height) / 2))
            let masked = layer.maskedCorners
            radii = UICornerRadii(topLeft: masked.contains(.layerMinXMinYCorner) ? radius : 0, topRight: masked.contains(.layerMaxXMinYCorner) ? radius : 0,
                                  bottomLeft: masked.contains(.layerMinXMaxYCorner) ? radius : 0, bottomRight: masked.contains(.layerMaxXMaxYCorner) ? radius : 0)
        }
        let curve: RoundedCornerStyle = glass || layer.cornerCurve == .continuous ? .continuous : .circular
        if radii.topLeft == radii.topRight, radii.topLeft == radii.bottomLeft, radii.topLeft == radii.bottomRight {
            if glass { return Path(roundedRect: rect, cornerRadius: radii.topLeft) }
            return radii.topLeft > 0 ? Path(roundedRect: rect, cornerRadius: radii.topLeft, style: curve) : Path(rect)
        }
        return Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: radii.topLeft, bottomLeading: radii.bottomLeft, bottomTrailing: radii.bottomRight, topTrailing: radii.topRight), style: curve)
    }
}

/// iOS 26's glass platters (tab bar pills, bar buttons, floating toolbars, search fields): a
/// blur of what lies beneath under a thin white tint, with a soft shadow. Fitted to the
/// simulator's pill over yellow in ios/representable/hostingsafearea-tabs (the ground at 69 %
/// under white); over white it is the 252 the UIKit goldens measured. The glass's refraction
/// and highlight rim are not drawn (approximate).
@preconcurrency @MainActor
enum GlassPainter {
    static let sigma: CGFloat = 20
    static let lightTint = RGBA(red: 1, green: 1, blue: 1, alpha: 0.31)
    static let darkTint = RGBA(red: 44.0 / 255, green: 44.0 / 255, blue: 46.0 / 255, alpha: 0.75)

    /// Paints a capsule (or `cornerRadius`-rounded) platter at `rect` (absolute).
    /// A clear glass (`UIGlassEffect.Style.clear`) blurs less under a lighter tint; a tint
    /// colour washes the platter at a third of its alpha.
    static func paintPlatter(_ rect: CGRect, cornerRadius: CGFloat? = nil, style: UIUserInterfaceStyle, shadow: Double = 0.08, clear: Bool = false, tint: RGBA? = nil, into list: inout DisplayList) {
        let radius = min(cornerRadius ?? rect.height / 2, min(rect.width, rect.height) / 2)
        paintPlatter(rect, path: Path(roundedRect: rect, cornerRadius: radius), style: style, shadow: shadow, clear: clear, tint: tint, into: &list)
    }

    /// Paints a platter of any outline (`path`, absolute, within `rect`): a view whose corners
    /// differ (`UIView.cornerConfiguration`).
    static func paintPlatter(_ rect: CGRect, path: Path, style: UIUserInterfaceStyle, shadow: Double = 0.08, clear: Bool = false, tint: RGBA? = nil, into list: inout DisplayList) {
        list.append(.backdropBlur(path, bounds: rect, radius: clear ? sigma / 4 : sigma))
        if shadow > 0 { list.append(.beginShadow(RGBA(red: 0, green: 0, blue: 0, alpha: shadow), radius: 10, offset: CGSize(width: 0, height: 4))) }
        var base = style == .dark ? darkTint : lightTint
        if clear { base.alpha *= 0.4 }
        list.append(.fillPath(path, base))
        if shadow > 0 { list.append(.endGroup) }
        if var tint { tint.alpha *= 0.33; list.append(.fillPath(path, tint)) }
    }
}
