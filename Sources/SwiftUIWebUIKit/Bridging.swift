// SwiftUI values from UIKit ones, as the iOS SDK offers them: `Color(uiColor:)`, `Image(uiImage:)`,
// `Font(_ uiFont:)`.
import SwiftUIWebCore
import UIKitWebCore

extension Color {
    /// Creates a color from a UIKit color, resolved for the light and dark appearances.
    /// Disfavoured, so a bare `Color.init` over UIKit colours (EhPanda's
    /// `[UIColor].map(Color.init)`) names `init(_:)` and is not ambiguous between the two; a call
    /// with the label has only this one. `init(_:)` keeps its rank, so `Color(.label)` stays
    /// UIKit's label colour over an asset catalog's colour of that name.
    @_disfavoredOverload
    public init(uiColor: UIColor) {
        self.init(storage: .dynamic(light: uiColor.light, dark: uiColor.dark))
    }

    /// The older spelling, without the argument label.
    public init(_ uiColor: UIColor) { self.init(storage: .dynamic(light: uiColor.light, dark: uiColor.dark)) }
}

extension Image {
    /// Creates a SwiftUI image from a UIKit image: the catalog image or symbol it names, or the
    /// drawing an image context recorded (ios/representable/renderedimage: drawn at its size,
    /// scaled when resizable, its silhouette in the foreground colour as a template; a
    /// `withTintColor` tint applies only when the image is rendered as a template).
    public init(uiImage: UIImage) {
        let image: Image
        if let drawing = uiImage._mirroredDrawing ?? uiImage.drawing {
            let tint = uiImage.tint.map { Color(uiColor: $0) }
            image = Image(source: .drawing(_ImageDrawing(commands: drawing.commands, size: drawing.size, scale: drawing.scale, tint: tint)), label: nil)
        } else {
            image = uiImage.isSystemSymbol ? Image(systemName: uiImage.name) : Image(uiImage.name)
        }
        self = uiImage.renderingMode == .alwaysTemplate ? image.renderingMode(.template) : image
    }
}

// CGImages where CGImage is WebGraphics's (wasm and Linux; Apple platforms keep CoreGraphics's):
// a renderer's drawing as a recording CGImage, and an Image of a CGImage through a UIImage of it.
#if !canImport(CoreGraphics) || os(WASI)
extension ImageRenderer {
    /// The content drawn as a CGImage: a recording of the drawing, its pixel size the content's
    /// size at the renderer's scale; nil when the content has no size.
    public var cgImage: CGImage? {
        let drawn = _draw()
        guard drawn.size.width > 0, drawn.size.height > 0 else { return nil }
        return CGImage(_content: .recording(drawn.commands, size: drawn.size, scale: scale))
    }
}

extension Image {
    /// A labeled image of a CGImage at `scale` pixels per point, turned by `orientation`.
    public init(_ cgImage: CGImage, scale: CGFloat, orientation: Image.Orientation = .up, label: Text) {
        self.init(uiImage: UIImage(cgImage: cgImage, scale: scale, orientation: Self.uiKitOrientation(orientation)))
        self.label = label.resolvedString
    }

    /// An unlabeled, decorative image of a CGImage at `scale` pixels per point, turned by `orientation`.
    public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Image.Orientation = .up) {
        self.init(uiImage: UIImage(cgImage: cgImage, scale: scale, orientation: Self.uiKitOrientation(orientation)))
        label = nil
        isDecorative = true
    }

    private static func uiKitOrientation(_ orientation: Image.Orientation) -> UIImage.Orientation {
        switch orientation {
        case .up: return .up
        case .upMirrored: return .upMirrored
        case .down: return .down
        case .downMirrored: return .downMirrored
        case .left: return .left
        case .leftMirrored: return .leftMirrored
        case .right: return .right
        case .rightMirrored: return .rightMirrored
        }
    }
}
#endif

extension Font {
    /// Creates a SwiftUI font from a UIKit font: the same text style, the same named font at
    /// its size (a bundled font, or one made from a Core Text font), or the same size and weight.
    public init(_ uiFont: UIFont) {
        // UIFont's weight is the CSS weight UIKitWeb resolved it to.
        let weight = Font.Weight(uiFont.weight.css)
        if uiFont.familyName != ".AppleSystemUIFont" {
            let custom = Font.custom(uiFont.fontName, fixedSize: uiFont.pointSize)
            self = uiFont.weight == .regular ? custom : custom.weight(weight)
        } else if let style = uiFont.textStyle, let textStyle = Self.textStyle(for: style) {
            self = Font.system(textStyle, weight: uiFont.weight == .regular ? nil : weight)
        } else {
            self = Font.system(size: uiFont.pointSize, weight: weight)
        }
    }

    private static func textStyle(for style: UIFont.TextStyle) -> Font.TextStyle? {
        switch style {
        case .largeTitle: return .largeTitle
        case .title1: return .title
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .body: return .body
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption1: return .caption
        case .caption2: return .caption2
        default: return nil
        }
    }
}

extension ImageRenderer {
    /// The content drawn as a UIImage (a recording of the drawing, at the renderer's scale);
    /// nil when the content has no size.
    public var uiImage: UIImage? {
        let drawn = _draw()
        guard drawn.size.width > 0, drawn.size.height > 0 else { return nil }
        return UIImage(drawing: UIImageDrawing(commands: drawn.commands, size: drawn.size, scale: scale))
    }
}

extension UIColor {
    /// Creates a UIKit color from a SwiftUI color, resolved for the light and dark appearances.
    public convenience init(_ color: Color) {
        var light = EnvironmentValues(), dark = EnvironmentValues()
        light.colorScheme = .light
        dark.colorScheme = .dark
        self.init(_light: color.resolve(in: light), _dark: color.resolve(in: dark))
    }
}

// UIKit attributes in an attributed string, as `Text` shows them: a font (its size, weight,
// slant and monospacing), the foreground colour, and underline and strikethrough styles.
extension UIFont: _UIKitTextAttribute {
    package func _applyToText(as name: String, _ modifiers: inout Text.Modifiers) {
        guard name == "NSFont" else { return }
        modifiers.font = Font(self)
        if resolved.italic { modifiers.italic = true }
        let family = resolved.family.lowercased()
        if family == "courier" || family == "courier new" || family == "menlo" || family == "monaco" || family == "system-monospaced" {
            modifiers.monospaced = true
        }
    }
}

extension UIColor: _UIKitTextAttribute {
    package func _applyToText(as name: String, _ modifiers: inout Text.Modifiers) {
        if name == "NSColor" { modifiers.foregroundColor = Color(uiColor: self) }
    }
}

extension NSUnderlineStyle: _UIKitTextAttribute {
    package func _applyToText(as name: String, _ modifiers: inout Text.Modifiers) {
        guard rawValue != 0 else { return }
        let pattern: Text.LineStyle.Pattern = contains(.patternDot) ? .dot : contains(.patternDash) ? .dash : .solid
        if name == "NSUnderline" { modifiers.underline = .some(Text.LineStyle(pattern: pattern)) }
        if name == "NSStrikethrough" { modifiers.strikethrough = .some(Text.LineStyle(pattern: pattern)) }
    }
}

extension ProjectionTransform {
    /// The projection of a Core Animation transform onto the view's plane: its x, y and w
    /// rows and columns, the depth ones dropped (SwiftUIExperiments' text scroll builds its
    /// perspective with `CATransform3D` and hands it to `projectionEffect`).
    public init(_ m: CATransform3D) {
        self.init()
        m11 = m.m11; m12 = m.m12; m13 = m.m14
        m21 = m.m21; m22 = m.m22; m23 = m.m24
        m31 = m.m41; m32 = m.m42; m33 = m.m44
    }
}

/// An environment key whose value is also a UIKit trait (iOS 17): `read(from:)` gives the value
/// from a trait collection and `write(to:value:)` sets it in traits. The value crosses the seam
/// both ways, as on iOS: SwiftUI content in a hosting controller reads the key from the
/// controller's traits until an `.environment` above it sets the key, and a value set in the
/// environment becomes the trait of the UIKit views a representable hosts below it.
public protocol UITraitBridgedEnvironmentKey: EnvironmentKey {
    /// The key's value in `traitCollection`.
    static func read(from traitCollection: UITraitCollection) -> Self.Value
    /// Sets `value` in `mutableTraits`.
    static func write(to mutableTraits: inout any UIMutableTraits, value: Self.Value)
}

/// The traits of the UIKit view hosting a SwiftUI tree (a hosting controller's), which the keys
/// that bridge to traits read when the environment holds no value of theirs.
struct _UIKitHostTraitsKey: EnvironmentKey {
    static var defaultValue: UITraitCollection? { nil }
}

/// The trait writes of the bridged keys the environment sets, by key: a representable's UIKit
/// views get them as trait overrides.
struct _UITraitBridgedWritesKey: EnvironmentKey {
    static var defaultValue: [ObjectIdentifier: (inout any UIMutableTraits) -> Void] { [:] }
}

extension EnvironmentValues {
    /// A key that bridges to a UIKit trait: the value the environment holds, else the hosting
    /// UIKit view's trait (`read(from:)`), else the key's default. Setting it records the trait
    /// write for the UIKit views hosted below.
    public subscript<K: UITraitBridgedEnvironmentKey>(key: K.Type) -> K.Value {
        get {
            if let stored = values[ObjectIdentifier(key)] { return stored as! K.Value }
            if let traits = values[ObjectIdentifier(_UIKitHostTraitsKey.self)] as? UITraitCollection { return K.read(from: traits) }
            return K.defaultValue
        }
        set {
            values[ObjectIdentifier(key)] = newValue
            var writes = values[ObjectIdentifier(_UITraitBridgedWritesKey.self)] as? [ObjectIdentifier: (inout any UIMutableTraits) -> Void] ?? [:]
            writes[ObjectIdentifier(key)] = { K.write(to: &$0, value: newValue) }
            values[ObjectIdentifier(_UITraitBridgedWritesKey.self)] = writes
            didMutate()
        }
    }

    /// The bridged keys' trait writes, applied to `overrides` (a representable's hosted views).
    func _applyBridgedTraits(to overrides: inout UITraitOverrides) {
        if let traits = self[_UIKitHostTraitsKey.self] { overrides._inheritCustomTraits(from: traits) }
        guard let writes = values[ObjectIdentifier(_UITraitBridgedWritesKey.self)] as? [ObjectIdentifier: (inout any UIMutableTraits) -> Void],
              !writes.isEmpty else { return }
        var mutable: any UIMutableTraits = overrides
        for write in writes.values { write(&mutable) }
        overrides = mutable as! UITraitOverrides
    }
}
