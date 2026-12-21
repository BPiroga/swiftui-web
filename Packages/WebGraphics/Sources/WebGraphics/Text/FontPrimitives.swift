// The font values the text engine and the display list name: text styles and weights
// (`Font.TextStyle` and `Font.Weight` in SwiftUI, `UIFont.TextStyle` and `UIFont.Weight` in UIKit).

/// Dynamic text styles.
public enum FontTextStyle: Hashable, Sendable, CaseIterable {
    case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2
}

/// A text style encodes as its name.
extension FontTextStyle: Codable {
    private static let names: [(FontTextStyle, String)] = [
        (.largeTitle, "largeTitle"), (.title, "title"), (.title2, "title2"), (.title3, "title3"), (.headline, "headline"),
        (.subheadline, "subheadline"), (.body, "body"), (.callout, "callout"), (.footnote, "footnote"), (.caption, "caption"),
        (.caption2, "caption2"),
    ]
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let style = Self.names.first(where: { $0.1 == name })?.0 else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown text style \(name)")
        }
        self = style
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Self.names.first { $0.0 == self }?.1 ?? "body")
    }
}

/// A weight to use for fonts.
public struct FontWeight: Hashable, Sendable {
    public let value: Int   // 100…900 in CSS terms
    public init(_ value: Int) { self.value = value }
    public static let ultraLight = FontWeight(100)
    public static let thin = FontWeight(200)
    public static let light = FontWeight(300)
    public static let regular = FontWeight(400)
    public static let medium = FontWeight(500)
    public static let semibold = FontWeight(600)
    public static let bold = FontWeight(700)
    public static let heavy = FontWeight(800)
    public static let black = FontWeight(900)
}
