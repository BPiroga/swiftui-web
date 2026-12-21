// Chart axes (charts/axes): type-erased axis content and marks draw as what they wrap, the axis
// builders take empty blocks, `if` and loops, labels can be fixed text, and the axis option types
// (tick lengths, collision resolution, orientation, positions, presets, values) compare and
// describe themselves.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartAxisOptionsTests {
    struct Sale: Identifiable {
        let id = UUID()
        let month: String
        let amount: Double
    }

    static let sales = [Sale(month: "Jan", amount: 42), Sale(month: "Feb", amount: 58), Sale(month: "Mar", amount: 90)]

    private func labels(_ chart: some View) -> [String] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.padding(16))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime.render(scale: 2).commands.compactMap { command in
            if case .drawText(let string, _, _, _) = command { return string }
            return nil
        }
    }

    private var chart: some View {
        Chart(Self.sales) { sale in BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
    }

    @Test func erasedAxisContentAndMarksDrawAsWhatTheyWrap() {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
        let plain = labels(chart.chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisValueLabel(format: format) } }
            .chartXAxis { AxisMarks { AxisValueLabel() } })
        let erased = labels(chart.chartYAxis { AnyAxisContent(AxisMarks(values: [0, 50, 100]) { AnyAxisMark(AxisValueLabel(format: format)) }) }
            .chartXAxis { AnyAxisContent(erasing: AxisMarks { AnyAxisMark(erasing: AxisValueLabel()) }) })
        #expect(plain == ["Jan", "Feb", "Mar", "0.0", "50.0", "100.0"])
        #expect(erased == plain)
    }

    @Test func axisBuildersTakeEmptyBlocksConditionsAndLoops() {
        #expect(AxisContentBuilder.buildBlock().isEmpty && AxisMarkBuilder.buildBlock().isEmpty)
        let showGrid = false
        @AxisContentBuilder func axes(_ both: Bool) -> [AxisMarks] {
            AxisMarks(position: .leading)
            if both { AxisMarks(position: .trailing) }
            for _ in 0..<2 { AxisMarks(position: .top) }
        }
        #expect(axes(true).count == 4 && axes(false).count == 3)
        // `if` without `else` among marks: the label alone when the grid is off.
        let onlyLabels = labels(chart.chartXAxis(.hidden).chartYAxis {
            AxisMarks(values: [0, 100]) {
                if showGrid { AxisGridLine() }
                AxisValueLabel()
            }
        })
        #expect(onlyLabels == ["0", "100"])
    }

    @Test func labelsWithFixedText() {
        let word = "Tick"
        #expect(labels(chart.chartXAxis(.hidden).chartYAxis { AxisMarks(values: [0, 100]) { AxisValueLabel("Sales", orientation: .vertical) } }) == ["Sales", "Sales"])
        #expect(labels(chart.chartXAxis(.hidden).chartYAxis { AxisMarks(values: [0, 100]) { AxisValueLabel(word, collisionResolution: .greedy(priority: 2)) } }) == ["Tick", "Tick"])
    }

    @Test func axisOptionsCompareAndDescribeThemselves() {
        #expect(AxisTick.Length.label == .label(extendPastBy: 0) && AxisTick.Length.label != .longestLabel)
        #expect(AxisTick.Length.label(extendPastBy: 4).description == "label(extendPastBy: 4)" && AxisTick.Length.automatic.description == "automatic")
        #expect(AxisValueLabelCollisionResolution.greedy != .greedy(priority: 2, minimumSpacing: 4))
        #expect(AxisValueLabelCollisionResolution.greedy(priority: 2, minimumSpacing: 4).description == "greedy(priority: 2, minimumSpacing: 4)")
        #expect(AxisValueLabelCollisionResolution.truncate.description == "truncate")
        #expect(AxisValueLabelOrientation.automatic != .horizontal && AxisValueLabelOrientation.verticalReversed.description == "verticalReversed")
        #expect(AxisMarkPosition.leading.description == "leading" && AxisMarkPreset.extended.description == "extended")
        #expect(AxisMarkValues.stride(by: 5, roundLowerBound: false).description == "stride(by: 5)")
        #expect(AxisMarkValues.automatic(desiredCount: 4).description == "automatic(desiredCount: 4)")
        #expect(AxisMarkValues.automatic.description == "automatic")
        // A tick of a fixed length keeps it.
        #expect(AxisTick(length: 6)._part.length == 6 && AxisTick(length: .longestLabel(extendPastBy: 2))._part.length == nil)
    }
}
#endif
