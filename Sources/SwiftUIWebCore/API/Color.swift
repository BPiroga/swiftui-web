#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A representation of a color that adapts to a given context.
///
/// Step 5 provides the value type and its role as a flexible view (ideal size 10×10, fills its
/// proposal); the system colour table and painting arrive in step 7.
public struct Color: Hashable, Sendable, _ExpressibleByColorLiteral {
    /// Resolved RGBA components in sRGB, 0…1.
    package enum Storage: Hashable, Sendable {
        case rgba(red: Double, green: Double, blue: Double, opacity: Double)
        case system(SystemColor)
        /// A colour set of the app's asset catalogs (decision 0011).
        case named(String)
        /// A colour resolved for each appearance already (`Color(uiColor:)`).
        case dynamic(light: RGBA, dark: RGBA)
        /// Two colours mixed by a fraction of the second (`mix(with:by:in:)`), resolved together.
        indirect case mixed(Color, Color, fraction: Double, perceptual: Bool)
    }

    package enum SystemColor: String, Hashable, Sendable, CaseIterable {
        case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown
        case white, gray, black, clear, primary, secondary, accentColor
        /// The colour of links (`Link`): the fixed blue macOS uses, not the accent.
        case link
        /// The ink controls are drawn with, at an alpha: black in the light appearance, white in
        /// the dark one (button fills, tracks, separators; Docs/elements/DarkMode.md).
        case controlInk
        /// The ground of an inset grouped list and its cards (iOS: grey / white in the light
        /// appearance, black / (28, 28, 30) in the dark one; macOS lists use `controlBackground`).
        case groupedBackground, groupedCard
        /// The window's background (`windowBackgroundColor`).
        case windowBackground
        /// The background of text fields, lists and tables (`controlBackgroundColor`).
        case controlBackground
        /// Switch and slider knobs.
        case knob
    }

    package let storage: Storage
    package let opacityMultiplier: Double

    package init(storage: Storage, opacityMultiplier: Double = 1) {
        self.storage = storage
        self.opacityMultiplier = opacityMultiplier
    }

    /// `#colorLiteral(red:green:blue:alpha:)` where a `Color` is expected, as in SwiftUI.
    public init(_colorLiteralRed red: Float, green: Float, blue: Float, alpha: Float) {
        self.init(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(alpha))
    }

    /// Creates a constant color from red, green, and blue component values.
    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.init(storage: .rgba(red: red, green: green, blue: blue, opacity: opacity))
    }

    /// Creates a color from a color set in the app's asset catalogs; the bundle is ignored
    /// (every catalog of the app is in one manifest).
    public init(_ name: String, bundle: Bundle? = nil) {
        self.init(storage: .named(name))
    }

    /// Creates a color from a color set of the app's asset catalogs by its generated symbol
    /// (`Color(.accent)`). Disfavored, so a set named like a system colour keeps `Color(.label)`
    /// the UIKit colour (IceCubes' `label` colour set).
    @_disfavoredOverload
    public init(_ resource: ColorResource) {
        self.init(storage: .named(resource._name))
    }

    /// Creates a constant color from hue, saturation, and brightness values (HSB to sRGB).
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        let h = (hue - hue.rounded(.down)) * 6
        let sector = Int(h)
        let f = h - Double(sector)
        let p = brightness * (1 - saturation)
        let q = brightness * (1 - saturation * f)
        let t = brightness * (1 - saturation * (1 - f))
        let (r, g, b): (Double, Double, Double)
        switch sector % 6 {
        case 0: (r, g, b) = (brightness, t, p)
        case 1: (r, g, b) = (q, brightness, p)
        case 2: (r, g, b) = (p, brightness, t)
        case 3: (r, g, b) = (p, q, brightness)
        case 4: (r, g, b) = (t, p, brightness)
        default: (r, g, b) = (brightness, p, q)
        }
        self.init(storage: .rgba(red: r, green: g, blue: b, opacity: opacity))
    }

    /// Creates a constant grayscale color.
    public init(white: Double, opacity: Double = 1) {
        self.init(storage: .rgba(red: white, green: white, blue: white, opacity: opacity))
    }

    /// A profile that specifies how to interpret a color value for display.
    public enum RGBColorSpace: Hashable, Sendable {
        case sRGB
        case sRGBLinear
        case displayP3
    }

    /// Creates a constant color from red, green, and blue component values in a colour space.
    /// Linear and Display P3 components are converted to sRGB, and a colour outside sRGB's
    /// gamut is cut to it, as SwiftUI paints it on a standard-range surface: P3 red is sRGB
    /// red (Docs/elements/Effects.md).
    public init(_ colorSpace: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        switch colorSpace {
        case .sRGB:
            self.init(storage: .rgba(red: red, green: green, blue: blue, opacity: opacity))
        case .sRGBLinear:
            self.init(storage: .rgba(red: Self.sRGBComponent(fromLinear: red), green: Self.sRGBComponent(fromLinear: green), blue: Self.sRGBComponent(fromLinear: blue), opacity: opacity))
        case .displayP3:
            let c = RGBA(displayP3Red: red, green: green, blue: blue)
            self.init(storage: .rgba(red: c.red, green: c.green, blue: c.blue, opacity: opacity))
        }
    }

    /// Creates a constant grayscale color in a colour space.
    public init(_ colorSpace: RGBColorSpace, white: Double, opacity: Double = 1) {
        self.init(colorSpace, red: white, green: white, blue: white, opacity: opacity)
    }

    /// The sRGB transfer function applied to a linear component.
    package static func sRGBComponent(fromLinear value: Double) -> Double {
        let clamped = min(max(value, 0), 1)
        return clamped <= 0.0031308 ? 12.92 * clamped : 1.055 * _pow(clamped, 1 / 2.4) - 0.055
    }

    /// Multiplies the opacity of the color by the given amount.
    public func opacity(_ opacity: Double) -> Color {
        Color(storage: storage, opacityMultiplier: opacityMultiplier * opacity)
    }

    /// Returns a version of self mixed with the given color by `fraction` (0 is this color, 1
    /// the other), blended in Oklab (`perceptual`) or in sRGB components (`device`).
    public func mix(with rhs: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        Color(storage: .mixed(self, rhs, fraction: min(max(fraction, 0), 1), perceptual: colorSpace.perceptual))
    }

    public static let red = Color(storage: .system(.red))
    public static let orange = Color(storage: .system(.orange))
    public static let yellow = Color(storage: .system(.yellow))
    public static let green = Color(storage: .system(.green))
    public static let mint = Color(storage: .system(.mint))
    public static let teal = Color(storage: .system(.teal))
    public static let cyan = Color(storage: .system(.cyan))
    public static let blue = Color(storage: .system(.blue))
    public static let indigo = Color(storage: .system(.indigo))
    public static let purple = Color(storage: .system(.purple))
    public static let pink = Color(storage: .system(.pink))
    public static let brown = Color(storage: .system(.brown))
    public static let white = Color(storage: .system(.white))
    public static let gray = Color(storage: .system(.gray))
    public static let black = Color(storage: .system(.black))
    public static let clear = Color(storage: .system(.clear))
    public static let primary = Color(storage: .system(.primary))
    public static let secondary = Color(storage: .system(.secondary))
    public static let accentColor = Color(storage: .system(.accentColor))
}

extension Color: View {
    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<Color>) -> TypedNode<Color> {
        ColorNode(context)
    }
}

/// SwiftUI's text for a colour: "#RRGGBBAA" for a constant one (apps scan its hex back into
/// components), the name of a system one, "50% red" with an opacity.
extension Color: CustomStringConvertible {
    public var description: String {
        func hex(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> String {
            "#" + [r, g, b, a * opacityMultiplier].map { component in
                let byte = Int((min(max(component, 0), 1) * 255).rounded())
                let digits = String(byte, radix: 16, uppercase: true)
                return digits.count == 1 ? "0" + digits : digits
            }.joined()
        }
        switch storage {
        case let .rgba(red, green, blue, opacity): return hex(red, green, blue, opacity)
        case let .dynamic(light, _): return hex(light.red, light.green, light.blue, light.alpha)
        case let .system(color):
            return opacityMultiplier == 1 ? color.rawValue : "\(Int((opacityMultiplier * 100).rounded()))% \(color.rawValue)"
        case let .named(name):
            let base = "NamedColor(name: \"\(name)\", bundle: nil)"
            return opacityMultiplier == 1 ? base : "\(Int((opacityMultiplier * 100).rounded()))% \(base)"
        case let .mixed(base, other, fraction, _):
            let mixed = "\(base) mixed with \(other) by \(fraction)"
            return opacityMultiplier == 1 ? mixed : "\(Int((opacityMultiplier * 100).rounded()))% \(mixed)"
        }
    }
}
