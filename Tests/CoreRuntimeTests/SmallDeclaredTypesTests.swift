// Small declarations Apple's types spell out: a view-aligned behavior made from its anchor and
// its properties, the element types of option sets, an empty or conditional widget bundle, and
// how a container sizes its subviews (ScrollTargets.swift, WidgetKit's Widgets.swift).
import Testing
import SwiftUI
import SwiftUIWebCore
import WidgetKit

#if !os(WASI)
private struct NoteWidget: Widget {
    var body: some WidgetConfiguration { EmptyWidgetConfiguration() }
}

@Suite @MainActor struct SmallDeclaredTypesTests {
    @Test func aViewAlignedBehaviorTakesAnAnchorAndReportsItsLimit() {
        let centered = ViewAlignedScrollTargetBehavior(anchor: .center)
        #expect(centered.anchor == .center && centered.limitBehavior == .automatic)
        var compact = EnvironmentValues()
        compact.horizontalSizeClass = .compact
        var regular = EnvironmentValues()
        regular.horizontalSizeClass = .regular
        #expect(centered.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: compact)).limitsScrolls)
        #expect(!centered.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: regular)).limitsScrolls)
        let never = ViewAlignedScrollTargetBehavior(limitBehavior: .never)
        #expect(!never.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: compact)).limitsScrolls)
    }

    @Test func optionSetsNameTheirElements() {
        let placements: TextInputFormattingControlPlacement.Set = [.contextMenu]
        let element: TextInputFormattingControlPlacement.Set.Element = .contextMenu
        #expect(placements.contains(element))
        let options: ToolbarCustomizationOptions.ArrayLiteralElement = .alwaysAvailable
        #expect(ToolbarCustomizationOptions([options]).contains(.alwaysAvailable))
        let sizing: [Subview.ContainerSizingOptions] = [.uniform(axis: .horizontal), .variable]
        #expect(sizing[0] != sizing[1] && sizing[0] == .uniform(axis: .horizontal))
    }

    @Test func aBundleCanBeEmptyOrListAWidgetUnderACheck() {
        let empty = WidgetBundleBuilder.buildBlock()
        _ = empty.body
        let listed = WidgetBundleBuilder.buildOptional(NoteWidget())
        #expect(listed.widget != nil)
        #expect(WidgetBundleBuilder.buildOptional(NoteWidget?.none).widget == nil)
    }
}
#endif
