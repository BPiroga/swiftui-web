// Vectorized plots (charts/vectorized-plots): a plot draws what a `ForEach` of its marks draws,
// and the key path modifiers style each element's mark from the element.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
private struct PlotSale: Identifiable {
    let id: Int
    let month: String
    let units: Double
    let low: Double
    let region: String
    let weight: CGFloat
}

private let plotSales = [
    PlotSale(id: 0, month: "Jan", units: 40, low: 10, region: "North", weight: 1),
    PlotSale(id: 1, month: "Feb", units: 25, low: 5, region: "South", weight: 0.5),
    PlotSale(id: 2, month: "Mar", units: 60, low: 20, region: "North", weight: 0.25),
]

@Suite @MainActor struct ChartVectorizedPlotTests {
    private func fills(_ chart: some View) -> [CGRect] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime.render(scale: 2).commands.compactMap { command in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }
    }

    private func records(_ content: some ChartContent) -> [_MarkRecord] {
        var records: [_MarkRecord] = []
        content._collect(into: &records)
        return records
    }

    @Test func barPlotDrawsWhatItsMarksDraw() {
        let plot = fills(Chart { BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)) })
        let marks = fills(Chart { ForEach(plotSales) { BarMark(x: .value("Month", $0.month), y: .value("Units", $0.units)) } })
        #expect(plot.count == 3)
        #expect(plot == marks)

        let ranged = fills(Chart { BarPlot(plotSales, x: .value("Month", \.month), yStart: .value("Low", \.low), yEnd: .value("Units", \.units), width: .ratio(0.5)) })
        let rangedMarks = fills(Chart {
            ForEach(plotSales) { BarMark(x: .value("Month", $0.month), yStart: .value("Low", $0.low), yEnd: .value("Units", $0.units), width: .ratio(0.5)) }
        })
        #expect(ranged.count == 3)
        #expect(ranged == rangedMarks)
    }

    @Test func pointAndRectanglePlotsMatchTheirMarks() {
        let points = fills(Chart { PointPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)) })
        let pointMarks = fills(Chart { ForEach(plotSales) { PointMark(x: .value("Month", $0.month), y: .value("Units", $0.units)) } })
        #expect(!points.isEmpty)
        #expect(points == pointMarks)

        let cells = fills(Chart { RectanglePlot(plotSales, x: .value("Month", \.month), y: .value("Region", \.region)) })
        let cellMarks = fills(Chart { ForEach(plotSales) { RectangleMark(x: .value("Month", $0.month), y: .value("Region", $0.region)) } })
        #expect(cells.count == 3)
        #expect(cells == cellMarks)
    }

    @Test func eachKindMakesOneRecordPerElement() {
        #expect(records(LinePlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units))).map(\.kind) == [.line, .line, .line])
        #expect(records(AreaPlot(plotSales, x: .value("Month", \.month), yStart: .value("Low", \.low), yEnd: .value("Units", \.units))).map(\.kind) == [.area, .area, .area])
        #expect(records(RulePlot(plotSales, y: .value("Units", \.units))).map(\.kind) == [.rule, .rule, .rule])
        #expect(records(SectorPlot(plotSales, angle: .value("Units", \.units), innerRadius: .ratio(0.5))).map(\.innerRadius) == [.ratio(0.5), .ratio(0.5), .ratio(0.5)])
        #expect(records(LinePlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), series: .value("Region", \.region))).map(\.dodge) == ["North", "South", "North"])
    }

    @Test func keyPathModifiersStyleEachElement() {
        let styled = records(
            PointPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units))
                .foregroundStyle(by: .value("Region", \.region))
                .opacity(\.weight)
                .symbolSize(\.weight)
                .position(by: .value("Region", \.region))
        )
        #expect(styled.map(\.series) == ["North", "South", "North"])
        #expect(styled.map(\.seriesLabel) == ["Region", "Region", "Region"])
        #expect(styled.map(\.opacity) == [1, 0.5, 0.25])
        #expect(styled.map(\.symbolSize) == [1, 0.5, 0.25])
        #expect(styled.map(\.dodge) == ["North", "South", "North"])
        #expect(styled.map(\.index) == [0, 1, 2])

        // A plain modifier after the key path ones still applies to every mark.
        let faded = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)).opacity(\.weight).opacity(0.5))
        #expect(faded.map(\.opacity) == [0.5, 0.25, 0.125])
    }

    @Test func dimensionsReadFromEachElement() {
        let bars = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), width: .fixed(\.weight)))
        #expect(bars.map(\.width) == [.fixed(1), .fixed(0.5), .fixed(0.25)])
        let literal = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), width: 12))
        #expect(literal.map(\.width) == [.fixed(12), .fixed(12), .fixed(12)])
    }
}
#endif
