// SwiftUI's environment values from their UIKit trait equivalents and back
// (SwiftUIWebUIKit's TraitConversions.swift), and the small type aliases Apple's option sets,
// key equivalents, date pickers and orientations spell out.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebUIKit
import UIKitWebCore

#if !os(WASI)
@Suite @MainActor struct TraitConversionTests {
    @Test func colorSchemesAndInterfaceStylesConvertBothWays() {
        #expect(ColorScheme(UIUserInterfaceStyle.dark) == .dark)
        #expect(ColorScheme(UIUserInterfaceStyle.light) == .light)
        #expect(ColorScheme(UIUserInterfaceStyle.unspecified) == nil)
        #expect(UIUserInterfaceStyle(ColorScheme.dark) == .dark)
        #expect(UIUserInterfaceStyle(ColorScheme?.none) == .unspecified)
    }

    @Test func layoutDirectionsAndSizeClassesConvertBothWays() {
        #expect(LayoutDirection(UITraitEnvironmentLayoutDirection.rightToLeft) == .rightToLeft)
        #expect(LayoutDirection(UITraitEnvironmentLayoutDirection.unspecified) == nil)
        #expect(UITraitEnvironmentLayoutDirection(LayoutDirection.leftToRight) == .leftToRight)
        #expect(UserInterfaceSizeClass(UIUserInterfaceSizeClass.compact) == .compact)
        #expect(UserInterfaceSizeClass(UIUserInterfaceSizeClass.unspecified) == nil)
        #expect(UIUserInterfaceSizeClass(UserInterfaceSizeClass.regular) == .regular)
        #expect(UIUserInterfaceSizeClass(UserInterfaceSizeClass?.none) == .unspecified)
    }

    @Test func contrastsAndLegibilityWeightsConvertBothWays() {
        #expect(ColorSchemeContrast(UIAccessibilityContrast.high) == .increased)
        #expect(ColorSchemeContrast(UIAccessibilityContrast.normal) == .standard)
        #expect(ColorSchemeContrast(UIAccessibilityContrast.unspecified) == nil)
        #expect(UIAccessibilityContrast(ColorSchemeContrast.increased) == .high)
        #expect(UIAccessibilityContrast(ColorSchemeContrast?.none) == .unspecified)
        #expect(LegibilityWeight(UILegibilityWeight.bold) == .bold)
        #expect(LegibilityWeight(UILegibilityWeight.unspecified) == nil)
        #expect(UILegibilityWeight(LegibilityWeight.regular) == .regular)
        #expect(UILegibilityWeight(LegibilityWeight?.none) == .unspecified)
    }

    @Test func dynamicTypeSizesMatchContentSizeCategoriesInOrder() {
        for (size, category) in zip(DynamicTypeSize.allCases, UIContentSizeCategory.ordered) {
            #expect(DynamicTypeSize(category) == size)
            #expect(UIContentSizeCategory(size) == category)
        }
        #expect(DynamicTypeSize(UIContentSizeCategory.accessibilityMedium) == .accessibility1)
        #expect(DynamicTypeSize(UIContentSizeCategory.unspecified) == nil)
        #expect(UIContentSizeCategory(DynamicTypeSize?.none) == .unspecified)
    }

    @Test func edgeInsetsKeepTheirSides() {
        let directional = NSDirectionalEdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)
        let insets = EdgeInsets(directional)
        #expect(insets == EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4))
        #expect(NSDirectionalEdgeInsets(insets) == directional)
    }

    @Test func lineStylesAndUnderlineStylesConvertBothWays() {
        #expect(Text.LineStyle(nsUnderlineStyle: .single) == Text.LineStyle(pattern: .solid))
        #expect(Text.LineStyle(nsUnderlineStyle: [.single, .patternDash]) == Text.LineStyle(pattern: .dash))
        #expect(Text.LineStyle(nsUnderlineStyle: NSUnderlineStyle(rawValue: 0x401)) == Text.LineStyle(pattern: .dashDotDot))
        #expect(Text.LineStyle(nsUnderlineStyle: .thick) == nil)
        #expect(Text.LineStyle(nsUnderlineStyle: [.single, .byWord]) == nil)
        #expect(Text.LineStyle(nsUnderlineStyle: []) == nil)
        #expect(NSUnderlineStyle(Text.LineStyle(pattern: .dot)) == [.single, .patternDot])
        #expect(NSUnderlineStyle(Text.LineStyle.single) == .single)
        #expect(NSUnderlineStyle(Text.LineStyle(pattern: .dashDot)).rawValue == 0x301)
    }

    @Test func declaredAliasesNameTheirTypes() {
        #expect(DatePickerComponents.Element.self == DatePickerComponents.self)
        #expect(DatePicker<Text>.Components.self == DatePickerComponents.self)
        #expect(EditActions<[Int]>.ArrayLiteralElement.self == EditActions<[Int]>.self)
        #expect(FileDialogBrowserOptions.Element.self == FileDialogBrowserOptions.self)
        #expect(FocusInteractions.ArrayLiteralElement.self == FocusInteractions.self)
        #expect(KeyPress.Phases.Element.self == KeyPress.Phases.self)
        #expect(KeyEquivalent.ExtendedGraphemeClusterLiteralType.self == Character.self)
        #expect(KeyEquivalent.UnicodeScalarLiteralType.self == Character.self)
        #expect(InterfaceOrientation.ID.self == String.self)
        let key: KeyEquivalent = "k"
        #expect(key.character == "k")
    }
}
#endif
