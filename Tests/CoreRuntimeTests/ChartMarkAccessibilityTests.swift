// Chart mark accessibility (#967): a mark's label, value and identifier give it an element over
// the mark, a hidden mark gives none, and a vectorized plot reads them from each element.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
private struct AccessRow: Identifiable {
    let id: Int
    let x: Double
    let y: Double
    let hidden: Bool
    let label: Text
    let name: String
    let key: LocalizedStringKey
}

private var accessRows: [AccessRow] { [
    AccessRow(id: 0, x: 1, y: 10, hidden: false, label: Text("First"), name: "one", key: "Ten"),
    AccessRow(id: 1, x: 2, y: 20, hidden: true, label: Text("Second"), name: "two", key: "Twenty"),
    AccessRow(id: 2, x: 3, y: 30, hidden: false, label: Text("Third"), name: "three", key: "Thirty"),
] }

@Suite @MainActor struct ChartMarkAccessibilityTests {
    private func tree(_ chart: some View) -> [SemanticsNode] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartLegend(.hidden).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime.semanticsTree()
    }

    @Test func vectorizedPlotReadsEachElement() {
        let nodes = tree(Chart {
            PointPlot(accessRows, x: .value("X", \.x), y: .value("Y", \.y))
                .accessibilityHidden(\.hidden)
                .accessibilityLabel(\.label)
                .accessibilityValue(\.key)
                .accessibilityIdentifier(\.name)
        })
        let marks = nodes.filter { $0.accessibilityIdentifier != nil }
        #expect(marks.map(\.label) == ["First", "Third"])
        #expect(marks.map(\.value) == ["Ten", "Thirty"])
        #expect(marks.map(\.accessibilityIdentifier) == ["one", "three"])
        // The first point sits left of and below the third.
        #expect(marks[0].frame.midX < marks[1].frame.midX && marks[0].frame.midY > marks[1].frame.midY)
        #expect(!nodes.contains { $0.label == "Second" })
    }

    @Test func stringLabelsAndValues() {
        let nodes = tree(Chart {
            PointPlot(accessRows, x: .value("X", \.x), y: .value("Y", \.y))
                .accessibilityLabel(\.name)
        })
        #expect(nodes.filter { ["one", "two", "three"].contains($0.label) }.count == 3)
    }

    @Test func eachMarkTakesItsOwnElement() {
        let nodes = tree(Chart {
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 4))
                .accessibilityLabel("January")
                .accessibilityValue(Text("4 units"))
                .accessibilityIdentifier("jan")
            BarMark(x: .value("Month", "Feb"), y: .value("Units", 6))
                .accessibilityLabel(LocalizedStringKey("February"))
                .accessibilityHidden(true)
            BarMark(x: .value("Month", "Mar"), y: .value("Units", 8))
        })
        let jan = nodes.first { $0.label == "January" }
        #expect(jan?.value == "4 units" && jan?.accessibilityIdentifier == "jan")
        #expect(!nodes.contains { $0.label == "February" })
    }

    @Test func aChartWithoutLabelsAddsNoElements() {
        let plain = tree(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 4)) })
        #expect(!plain.contains { $0.accessibilityIdentifier != nil })
    }
}
#endif
