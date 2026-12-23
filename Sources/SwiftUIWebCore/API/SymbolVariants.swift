// SF Symbol variants and rendering modes: `symbolVariant` resolves to the named variant symbol
// (`star` + `.fill` → `star.fill`) when the stand-in table has it; rendering modes are accepted,
// the single-layer stand-ins keep the first foreground colour. Docs/elements/Symbol.md.

/// Variants of a symbol: the enclosing shape, filling and the slash, combinable (`.circle.fill`).
public struct SymbolVariants: Hashable, Sendable {
    package enum Shape: String, Sendable { case circle, square, rectangle }
    package var shape: Shape?
    package var isFilled = false
    package var isSlashed = false

    package init(shape: Shape? = nil, isFilled: Bool = false, isSlashed: Bool = false) {
        self.shape = shape
        self.isFilled = isFilled
        self.isSlashed = isSlashed
    }

    /// No variant: the symbol as named.
    public static let none = SymbolVariants()
    public static let circle = SymbolVariants(shape: .circle)
    public static let square = SymbolVariants(shape: .square)
    public static let rectangle = SymbolVariants(shape: .rectangle)
    public static let fill = SymbolVariants(isFilled: true)
    public static let slash = SymbolVariants(isSlashed: true)

    public var circle: SymbolVariants { var v = self; v.shape = .circle; return v }
    public var square: SymbolVariants { var v = self; v.shape = .square; return v }
    public var rectangle: SymbolVariants { var v = self; v.shape = .rectangle; return v }
    public var fill: SymbolVariants { var v = self; v.isFilled = true; return v }
    public var slash: SymbolVariants { var v = self; v.isSlashed = true; return v }

    /// Whether the variants contain the other's.
    public func contains(_ other: SymbolVariants) -> Bool {
        (other.shape == nil || other.shape == shape) && (!other.isFilled || isFilled) && (!other.isSlashed || isSlashed)
    }

    /// `self` with `other`'s variants added.
    package func union(_ other: SymbolVariants) -> SymbolVariants {
        SymbolVariants(shape: other.shape ?? shape, isFilled: isFilled || other.isFilled, isSlashed: isSlashed || other.isSlashed)
    }

    /// The candidate names for a base symbol, most specific first: `bell.slash.circle.fill`,
    /// then without the fill, the shape and the slash in turn, ending with the base name.
    package func names(for base: String) -> [String] {
        var candidates: [String] = []
        for slashed in (isSlashed ? [true, false] : [false]) {
            for shaped in (shape != nil ? [true, false] : [false]) {
                for filled in (isFilled ? [true, false] : [false]) {
                    var name = base
                    if slashed { name += ".slash" }
                    if shaped, let shape { name += "." + shape.rawValue }
                    if filled { name += ".fill" }
                    if !candidates.contains(name) { candidates.append(name) }
                }
            }
        }
        return candidates
    }
}

/// How a symbol's layers are coloured. A stand-in glyph has at most two parts (a container and
/// the glyph in it), coloured as SwiftUI colours those layers (Docs/elements/Image.md,
/// "Rendering modes"); a symbol with other layers draws whole in its main colour.
public struct SymbolRenderingMode: Hashable, Sendable {
    package let name: String
    public static let monochrome = SymbolRenderingMode(name: "monochrome")
    public static let hierarchical = SymbolRenderingMode(name: "hierarchical")
    public static let palette = SymbolRenderingMode(name: "palette")
    public static let multicolor = SymbolRenderingMode(name: "multicolor")
}

package struct SymbolVariantsKey: EnvironmentKey {
    package static let defaultValue = SymbolVariants.none
}

package struct SymbolRenderingModeKey: EnvironmentKey {
    package static let defaultValue: SymbolRenderingMode? = nil
}

package struct ForegroundPaletteKey: EnvironmentKey {
    package static let defaultValue: [Color] = []
}

extension EnvironmentValues {
    /// The symbol variants applied to images in this environment.
    public var symbolVariants: SymbolVariants {
        get { self[SymbolVariantsKey.self] }
        set { self[SymbolVariantsKey.self] = newValue }
    }

    /// The secondary and tertiary colours of `foregroundStyle(_:_:)` and `(_:_:_:)`: a symbol's
    /// palette after the foreground colour. A single foreground style clears them.
    package var _foregroundPalette: [Color] {
        get { self[ForegroundPaletteKey.self] }
        set { self[ForegroundPaletteKey.self] = newValue }
    }

    /// The symbol rendering mode of this environment.
    public var symbolRenderingMode: SymbolRenderingMode? {
        get { self[SymbolRenderingModeKey.self] }
        set { self[SymbolRenderingModeKey.self] = newValue }
    }
}

extension View {
    /// Makes symbols within the view show a particular variant, added to any set by ancestors;
    /// `.none` resets them.
    nonisolated public func symbolVariant(_ variant: SymbolVariants) -> some View {
        transformEnvironment(\.symbolVariants) { current in
            current = variant == .none ? .none : current.union(variant)
        }
    }

    /// Sets the rendering mode for symbol images within this view.
    nonisolated public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View {
        environment(\.symbolRenderingMode, mode)
    }

    /// Sets a primary and secondary style: symbols draw in the palette mode with them unless a
    /// rendering mode says otherwise (measured: `symbol/rendering-modes`, `styles`). Styles that
    /// are not colours leave the palette empty.
    nonisolated public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View {
        // The palette is set inside the primary style, which clears an inherited one.
        transformEnvironment(\._foregroundPalette) { palette in
            palette = primary._asColor != nil ? [secondary._asColor].compactMap { $0 } : []
        }
        .foregroundStyle(primary)
    }

    /// Sets primary, secondary and tertiary styles: a symbol's palette of three.
    nonisolated public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(_ primary: S1, _ secondary: S2, _ tertiary: S3) -> some View {
        transformEnvironment(\._foregroundPalette) { palette in
            if primary._asColor != nil, let second = secondary._asColor, let third = tertiary._asColor { palette = [second, third] } else { palette = [] }
        }
        .foregroundStyle(primary)
    }
}

extension Image {
    /// Sets the rendering mode of this symbol image, over the environment's.
    public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> Image {
        var copy = self
        copy._symbolMode = mode
        return copy
    }
}
