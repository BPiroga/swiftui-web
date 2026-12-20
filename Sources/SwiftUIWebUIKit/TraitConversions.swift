// SwiftUI's environment values from their UIKit trait equivalents, and back, as the iOS SDK
// offers them: `ColorScheme(traitCollection.userInterfaceStyle)`,
// `UIUserInterfaceStyle(colorScheme)`, `EdgeInsets(directionalInsets)` and the rest. A UIKit
// value that has no SwiftUI equivalent (`.unspecified`) makes the failable forms nil, and a nil
// SwiftUI value makes the UIKit forms `.unspecified`.
import SwiftUIWebCore
import UIKitWebCore

extension ColorScheme {
    /// Creates a color scheme from its user interface style equivalent; nil for `.unspecified`.
    public init?(_ uiUserInterfaceStyle: UIUserInterfaceStyle) {
        switch uiUserInterfaceStyle {
        case .light: self = .light
        case .dark: self = .dark
        case .unspecified: return nil
        }
    }
}

extension UIUserInterfaceStyle {
    /// Creates a user interface style from a SwiftUI color scheme; `.unspecified` for nil.
    public init(_ colorScheme: ColorScheme?) {
        switch colorScheme {
        case .light?: self = .light
        case .dark?: self = .dark
        case nil: self = .unspecified
        }
    }
}

extension LayoutDirection {
    /// Creates a direction from its trait environment equivalent; nil for `.unspecified`.
    public init?(_ uiLayoutDirection: UITraitEnvironmentLayoutDirection) {
        switch uiLayoutDirection {
        case .leftToRight: self = .leftToRight
        case .rightToLeft: self = .rightToLeft
        case .unspecified: return nil
        }
    }
}

extension UITraitEnvironmentLayoutDirection {
    /// Creates a trait environment layout direction from a SwiftUI layout direction.
    public init(_ layoutDirection: LayoutDirection) {
        self = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }
}

extension UserInterfaceSizeClass {
    /// Creates a SwiftUI size class from a UIKit size class; nil for `.unspecified`.
    public init?(_ uiUserInterfaceSizeClass: UIUserInterfaceSizeClass) {
        switch uiUserInterfaceSizeClass {
        case .compact: self = .compact
        case .regular: self = .regular
        case .unspecified: return nil
        }
    }
}

extension UIUserInterfaceSizeClass {
    /// Creates a UIKit size class from a SwiftUI size class; `.unspecified` for nil.
    public init(_ sizeClass: UserInterfaceSizeClass?) {
        switch sizeClass {
        case .compact?: self = .compact
        case .regular?: self = .regular
        case nil: self = .unspecified
        }
    }
}

extension ColorSchemeContrast {
    /// Creates a contrast from its accessibility contrast equivalent; nil for `.unspecified`.
    public init?(_ uiAccessibilityContrast: UIAccessibilityContrast) {
        switch uiAccessibilityContrast {
        case .normal: self = .standard
        case .high: self = .increased
        case .unspecified: return nil
        }
    }
}

extension UIAccessibilityContrast {
    /// Creates an accessibility contrast from a SwiftUI contrast; `.unspecified` for nil.
    public init(_ colorSchemeContrast: ColorSchemeContrast?) {
        switch colorSchemeContrast {
        case .standard?: self = .normal
        case .increased?: self = .high
        case nil: self = .unspecified
        }
    }
}

extension LegibilityWeight {
    /// Creates a legibility weight from its UIKit equivalent; nil for `.unspecified`.
    public init?(_ uiLegibilityWeight: UILegibilityWeight) {
        switch uiLegibilityWeight {
        case .regular: self = .regular
        case .bold: self = .bold
        case .unspecified: return nil
        }
    }
}

extension UILegibilityWeight {
    /// Creates a UIKit legibility weight from a SwiftUI one; `.unspecified` for nil.
    public init(_ legibilityWeight: LegibilityWeight?) {
        switch legibilityWeight {
        case .regular?: self = .regular
        case .bold?: self = .bold
        case nil: self = .unspecified
        }
    }
}

extension DynamicTypeSize {
    /// Creates a Dynamic Type size from its content size category equivalent; nil for
    /// `.unspecified` and for a category UIKit doesn't name.
    public init?(_ uiSizeCategory: UIContentSizeCategory) {
        guard let index = UIContentSizeCategory.ordered.firstIndex(of: uiSizeCategory) else { return nil }
        self = DynamicTypeSize.allCases[index]
    }
}

extension UIContentSizeCategory {
    /// Creates a content size category from a SwiftUI Dynamic Type size; `.unspecified` for nil.
    public init(_ dynamicTypeSize: DynamicTypeSize?) {
        guard let dynamicTypeSize, let index = DynamicTypeSize.allCases.firstIndex(of: dynamicTypeSize) else {
            self = .unspecified
            return
        }
        self = UIContentSizeCategory.ordered[index]
    }
}

// The deprecated `ContentSizeCategory` forms sit in deprecated extensions, so naming the old
// type warns only at the app's call, as Apple's do.
@available(*, deprecated, message: "Use init(_:) with a DynamicTypeSize")
extension UIContentSizeCategory {
    /// Creates a content size category from a SwiftUI size category, the Dynamic Type size's
    /// old name; `.unspecified` for nil.
    public init(_ sizeCategory: ContentSizeCategory?) {
        guard let sizeCategory, let index = ContentSizeCategory.allCases.firstIndex(of: sizeCategory) else {
            self = .unspecified
            return
        }
        self = UIContentSizeCategory.ordered[index]
    }
}

@available(*, deprecated, message: "Use DynamicTypeSize.init(_:)")
extension ContentSizeCategory {
    /// Creates a size category from its content size category equivalent; nil for
    /// `.unspecified`.
    public init?(_ uiSizeCategory: UIContentSizeCategory) {
        guard let index = UIContentSizeCategory.ordered.firstIndex(of: uiSizeCategory) else { return nil }
        self = ContentSizeCategory.allCases[index]
    }
}

extension EdgeInsets {
    /// Creates edge insets from directional edge insets: the same top, leading, bottom and
    /// trailing.
    public init(_ nsEdgeInsets: NSDirectionalEdgeInsets) {
        self.init(top: nsEdgeInsets.top, leading: nsEdgeInsets.leading, bottom: nsEdgeInsets.bottom, trailing: nsEdgeInsets.trailing)
    }
}

extension NSDirectionalEdgeInsets {
    /// Creates directional edge insets from SwiftUI edge insets.
    public init(_ edgeInsets: EdgeInsets) {
        self.init(top: edgeInsets.top, leading: edgeInsets.leading, bottom: edgeInsets.bottom, trailing: edgeInsets.trailing)
    }
}

/// The pattern bits of an underline style (UIKit's `NSUnderlineStyle.pattern…` values).
private let _underlinePatternMask = 0x700
/// The line bits (`.single`, `.thick`, `.double`).
private let _underlineLineMask = 0xF

extension Text.LineStyle {
    /// Creates a line style from an underline style: a single line in one of its patterns, in
    /// the text's colour. Nil for no line and for the styles a line style can't hold (thick or
    /// double lines, lines drawn by word).
    public init?(nsUnderlineStyle: NSUnderlineStyle) {
        let raw = nsUnderlineStyle.rawValue
        guard raw & _underlineLineMask == NSUnderlineStyle.single.rawValue,
              raw & ~(_underlineLineMask | _underlinePatternMask) == 0 else { return nil }
        let pattern: Pattern
        switch raw & _underlinePatternMask {
        case 0: pattern = .solid
        case 0x100: pattern = .dot
        case 0x200: pattern = .dash
        case 0x300: pattern = .dashDot
        case 0x400: pattern = .dashDotDot
        default: return nil
        }
        self.init(pattern: pattern)
    }
}

extension NSUnderlineStyle {
    /// Creates an underline style from a line style: a single line in its pattern. The line's
    /// colour is the text attributes' `.underlineColor`, not the style's.
    public init(_ lineStyle: Text.LineStyle) {
        let pattern: Int
        switch lineStyle.pattern {
        case .solid: pattern = 0
        case .dot: pattern = 0x100
        case .dash: pattern = 0x200
        case .dashDot: pattern = 0x300
        case .dashDotDot: pattern = 0x400
        }
        self.init(rawValue: NSUnderlineStyle.single.rawValue | pattern)
    }
}
