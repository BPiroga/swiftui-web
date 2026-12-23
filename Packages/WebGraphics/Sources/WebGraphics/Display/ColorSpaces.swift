// Colour spaces other than sRGB, converted to the sRGB the display list paints in.

extension RGBA {
    /// The sRGB transfer function applied to a linear component; a negative component keeps
    /// its sign, as extended sRGB does.
    public static func sRGBEncoded(_ value: Double) -> Double {
        let magnitude = abs(value)
        let result = magnitude <= 0.0031308 ? 12.92 * magnitude : 1.055 * _pow(magnitude, 1 / 2.4) - 0.055
        return value < 0 ? -result : result
    }

    /// The inverse of `sRGBEncoded(_:)`.
    public static func sRGBLinear(_ value: Double) -> Double {
        let magnitude = abs(value)
        let result = magnitude <= 0.04045 ? magnitude / 12.92 : _pow((magnitude + 0.055) / 1.055, 2.4)
        return value < 0 ? -result : result
    }

    /// Display P3 components as extended sRGB components: outside 0...1 where the colour is
    /// outside sRGB's gamut. P3 red is (1.0931, -0.2266, -0.1504), as SwiftUI resolves it.
    public static func extendedSRGB(displayP3 red: Double, _ green: Double, _ blue: Double) -> (red: Double, green: Double, blue: Double) {
        let r = sRGBLinear(red), g = sRGBLinear(green), b = sRGBLinear(blue)
        // SwiftUI's own matrix, read from `Color.Resolved(colorSpace: .displayP3, ...)` of the
        // three primaries (macOS 27.0.1): four decimals, so P3 white is (1.0002, 0.9999, 0.9996)
        // in linear sRGB and a P3 gray of 0.5 paints 128, 127, 127.
        return (sRGBEncoded(1.2249 * r - 0.2247 * g),
                sRGBEncoded(-0.0420 * r + 1.0419 * g),
                sRGBEncoded(-0.0197 * r - 0.0786 * g + 1.0979 * b))
    }

    /// A Display P3 colour as the sRGB colour a standard-range surface shows: each component
    /// of its extended sRGB form cut to 0...1 (P3 red paints as sRGB red).
    public init(displayP3Red red: Double, green: Double, blue: Double, alpha: Double = 1) {
        let c = Self.extendedSRGB(displayP3: red, green, blue)
        self.init(red: min(max(c.red, 0), 1), green: min(max(c.green, 0), 1), blue: min(max(c.blue, 0), 1), alpha: alpha)
    }

    /// Components in a colour space as an asset catalog names it (`color-space` of a colour
    /// set): `display-p3` and `extended-linear-srgb` are converted, the others (`srgb`,
    /// `extended-srgb`, and the grays, whose white is all three components) are sRGB as
    /// written. Every component is cut to 0...1.
    public init(catalogColorSpace space: String, red: Double, green: Double, blue: Double, alpha: Double = 1) {
        func unit(_ value: Double) -> Double { min(max(value, 0), 1) }
        switch space {
        case "display-p3":
            self.init(displayP3Red: red, green: green, blue: blue, alpha: alpha)
        case "extended-linear-srgb", "linear-srgb":
            self.init(red: unit(Self.sRGBEncoded(red)), green: unit(Self.sRGBEncoded(green)), blue: unit(Self.sRGBEncoded(blue)), alpha: alpha)
        default:
            self.init(red: unit(red), green: unit(green), blue: unit(blue), alpha: alpha)
        }
    }
}
