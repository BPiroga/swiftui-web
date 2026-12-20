// iOS 26's Liquid Glass in UIKit: `UIGlassEffect` for a visual effect view, the container
// effect that groups glass views, and the corner configurations a view's shape is given with
// (`view.cornerConfiguration = .capsule()`). Glass paints as the system's glass platters do
// (GlassPainter, UIVisualEffectView.swift): a blur of what lies beneath under a thin tint with a
// soft shadow. Its refraction, highlight rim and the interactive press response are not drawn
// (approximate); a tint colour washes the platter.
import WebFoundation   // `NSObject` (WebFoundation's on wasm, Foundation's elsewhere)

/// A Liquid Glass effect for a visual effect view.
open class UIGlassEffect: UIVisualEffect {
    public enum Style: Int, Sendable {
        /// The standard glass, which keeps content over it legible.
        case regular = 0
        /// A more transparent glass, for media-rich backgrounds.
        case clear = 1
    }

    public let style: Style
    /// Whether the glass reacts to touches (kept; the web draws no press response).
    open var isInteractive = false
    /// A colour the glass is tinted with.
    open var tintColor: UIColor?

    public init(style: Style) {
        self.style = style
        super.init()
    }

    public override convenience init() {
        self.init(style: .regular)
    }
}

/// An effect that groups the glass views in its content view, so nearby glass merges (kept;
/// each glass view paints on its own here).
open class UIGlassContainerEffect: UIVisualEffect {
    /// How close glass views come before they merge.
    open var spacing: CGFloat = 0

    public override init() { super.init() }
}

/// A corner radius in a corner configuration: a fixed length, or one concentric with the
/// container's corner.
public struct UICornerRadius: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case fixed(Double)
        case containerConcentric(minimum: Double?)
    }
    let kind: Kind

    /// A radius of a fixed length.
    public static func fixed(_ radius: Double) -> UICornerRadius { UICornerRadius(kind: .fixed(radius)) }

    /// A radius concentric with the container's corner, no smaller than `minimum`. With no
    /// container shape to follow, the web uses the minimum (approximate).
    public static func containerConcentric(minimum: Double? = nil) -> UICornerRadius {
        UICornerRadius(kind: .containerConcentric(minimum: minimum))
    }

    var length: CGFloat {
        switch kind {
        case .fixed(let radius): return CGFloat(max(0, radius))
        case .containerConcentric(let minimum): return CGFloat(max(0, minimum ?? 0))
        }
    }
}

/// The shape of a view's corners.
public struct UICornerConfiguration: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case capsule(maximumRadius: Double?)
        case corners(topLeft: UICornerRadius?, topRight: UICornerRadius?, bottomLeft: UICornerRadius?, bottomRight: UICornerRadius?)
    }
    let kind: Kind

    /// Half the shorter side at every corner, no larger than `maximumRadius`.
    public static func capsule(maximumRadius: Double? = nil) -> UICornerConfiguration {
        UICornerConfiguration(kind: .capsule(maximumRadius: maximumRadius))
    }

    /// The same radius at every corner.
    public static func corners(radius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(kind: .corners(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius))
    }

    /// A radius for each corner; a nil corner is square.
    public static func corners(topLeftRadius: UICornerRadius?, topRightRadius: UICornerRadius?, bottomLeftRadius: UICornerRadius?, bottomRightRadius: UICornerRadius?) -> UICornerConfiguration {
        UICornerConfiguration(kind: .corners(topLeft: topLeftRadius, topRight: topRightRadius, bottomLeft: bottomLeftRadius, bottomRight: bottomRightRadius))
    }

    /// One radius along the top edge, and one for each bottom corner.
    public static func uniformTopRadius(_ topRadius: UICornerRadius, bottomLeftRadius: UICornerRadius? = nil, bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        .corners(topLeftRadius: topRadius, topRightRadius: topRadius, bottomLeftRadius: bottomLeftRadius, bottomRightRadius: bottomRightRadius)
    }

    /// One radius along the bottom edge, and one for each top corner.
    public static func uniformBottomRadius(_ bottomRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil, topRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        .corners(topLeftRadius: topLeftRadius, topRightRadius: topRightRadius, bottomLeftRadius: bottomRadius, bottomRightRadius: bottomRadius)
    }

    /// One radius along the left edge, and one for each right corner.
    public static func uniformLeftRadius(_ leftRadius: UICornerRadius, topRightRadius: UICornerRadius? = nil, bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        .corners(topLeftRadius: leftRadius, topRightRadius: topRightRadius, bottomLeftRadius: leftRadius, bottomRightRadius: bottomRightRadius)
    }

    /// One radius along the right edge, and one for each left corner.
    public static func uniformRightRadius(_ rightRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil, bottomLeftRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        .corners(topLeftRadius: topLeftRadius, topRightRadius: rightRadius, bottomLeftRadius: bottomLeftRadius, bottomRightRadius: rightRadius)
    }

    /// The radii at a view of `size`, each no larger than half its shorter side.
    func radii(for size: CGSize) -> UICornerRadii {
        let half = max(0, min(size.width, size.height) / 2)
        switch kind {
        case .capsule(let maximumRadius):
            let radius = min(half, maximumRadius.map { CGFloat(max(0, $0)) } ?? half)
            return UICornerRadii(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius)
        case let .corners(topLeft, topRight, bottomLeft, bottomRight):
            func clamp(_ radius: UICornerRadius?) -> CGFloat { min(half, radius?.length ?? 0) }
            return UICornerRadii(topLeft: clamp(topLeft), topRight: clamp(topRight), bottomLeft: clamp(bottomLeft), bottomRight: clamp(bottomRight))
        }
    }
}

/// A configuration's radii at one size.
struct UICornerRadii: Hashable, Sendable {
    var topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat

    func radius(of corner: UIRectCorner) -> CGFloat {
        switch corner {
        case .topLeft: return topLeft
        case .topRight: return topRight
        case .bottomLeft: return bottomLeft
        case .bottomRight: return bottomRight
        default: return max(topLeft, topRight, bottomLeft, bottomRight)
        }
    }
}
