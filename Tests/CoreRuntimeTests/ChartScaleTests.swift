// Chart scales (charts/scales): domains given as `ScaleDomain` values, a domain with a position
// range, the scale types, and colour and symbol scales worked out from a domain and a mapping.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartScaleTests {
    private func commands(_ chart: some View) -> [DisplayCommand] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime.render(scale: 2).commands
    }

    private func labels(_ chart: some View) -> [String] {
        commands(chart).compactMap { command in
            if case .drawText(let string, _, _, _) = command { return string }
            return nil
        }
    }

    private func picture(_ chart: some View) -> String {
        String(describing: commands(chart))
    }

    private var bars: some View {
        Chart {
            BarMark(x: .value("Day", "Mon"), y: .value("Ms", 120))
            BarMark(x: .value("Day", "Tue"), y: .value("Ms", 340))
        }
    }

    private var points: some View {
        Chart {
            PointMark(x: .value("X", 1), y: .value("Y", 2)).foregroundStyle(by: .value("Kind", "A"))
            PointMark(x: .value("X", 2), y: .value("Y", 3)).foregroundStyle(by: .value("Kind", "B"))
        }
    }

    @Test func scaleTypesCompareByKindAndParameter() {
        #expect(ScaleType.power(exponent: 2) == .power(exponent: 2))
        #expect(ScaleType.power(exponent: 2) != .power(exponent: 3))
        #expect(ScaleType.symmetricLog != .symmetricLog(slopeAtZero: 1))
        #expect(ScaleType.log != .linear)
    }

    @Test func aDomainWithARangeSetsTheScaleAsTheDomainAlone() {
        let ranged = labels(bars.chartYScale(domain: 0...1000))
        #expect(ranged != labels(bars))
        #expect(labels(bars.chartYScale(domain: 0...1000, range: .plotDimension(padding: 8), type: .linear)) == ranged)
        #expect(labels(bars.chartYScale(domain: [0, 1000], range: .plotDimension(startPadding: 4))) == ranged)
        // A type, a range alone and an automatic domain leave the data's scale.
        #expect(labels(bars.chartYScale(type: .log)) == labels(bars))
        #expect(labels(bars.chartYScale(range: .plotDimension)) == labels(bars))
        #expect(labels(bars.chartYScale(domain: .automatic)) == labels(bars))
        #expect(labels(bars.chartXScale(domain: ["Mon", "Tue"], type: .category)) == labels(bars))
    }

    @Test func anAutomaticDomainWithAFunctionChangesTheInferredDomain() {
        // The function gets the inferred domain and the scale spans what it leaves (#937).
        let fitted = labels(bars.chartYScale(domain: .automatic(includesZero: false)))
        #expect(fitted != labels(bars))
        var seen: [[Int]] = []
        let widened = labels(bars.chartYScale(domain: .automatic(includesZero: false, dataType: Int.self) { domain in
            seen.append(domain)
            domain.append(0)
        }))
        #expect(seen.first == [120, 340])
        #expect(widened != fitted && widened == labels(bars))
        // A categorical scale gets its categories, in order, and takes the order it is given.
        let reordered = picture(bars.chartXScale(domain: .automatic(dataType: String.self) { $0.reverse() }))
        #expect(reordered != picture(bars) && reordered == picture(bars.chartXScale(domain: ["Tue", "Mon"])))
    }

    @Test func coloursAndSymbolsFromADomainAndAMapping() {
        let mapped = picture(points.chartForegroundStyleScale(["A": Color.red, "B": Color.blue]))
        #expect(mapped != picture(points))
        #expect(picture(points.chartForegroundStyleScale(domain: ["A", "B"]) { $0 == "A" ? Color.red : Color.blue }) == mapped)

        let symbols = picture(points.chartSymbolScale(["A": BasicChartSymbolShape.square, "B": BasicChartSymbolShape.triangle]))
        #expect(symbols != picture(points))
        #expect(picture(points.chartSymbolScale(domain: ["A", "B"], range: [BasicChartSymbolShape.square, BasicChartSymbolShape.triangle])) == symbols)
        #expect(picture(points.chartSymbolScale(domain: ["A", "B"]) { $0 == "A" ? BasicChartSymbolShape.square : BasicChartSymbolShape.triangle }) == symbols)
    }

    @Test func lineStyleAndSymbolSizeScalesAreAccepted() {
        let plain = picture(points)
        #expect(picture(points.chartLineStyleScale(["A": StrokeStyle(lineWidth: 2)])) == plain)
        #expect(picture(points.chartLineStyleScale(domain: ["A", "B"], range: [StrokeStyle(lineWidth: 1), StrokeStyle(lineWidth: 3)])) == plain)
        #expect(picture(points.chartSymbolSizeScale(["A": CGFloat(20)])) == plain)
        #expect(picture(points.chartSymbolSizeScale(type: .squareRoot)) == plain)
        #expect(picture(points.chartSymbolSizeScale(domain: ["A", "B"]) { $0 == "A" ? CGFloat(10) : CGFloat(40) }) == plain)
        #expect(picture(points.chartForegroundStyleScale(type: .category).chartSymbolScale(domain: ["A", "B"])) == plain)
    }
}
#endif
