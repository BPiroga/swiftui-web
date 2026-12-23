// Function plots (charts/function-plots): a curve or area drawn from a function, sampled across
// its own domain, the chart's fixed x domain, or the x extent of the other marks.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartFunctionPlotTests {
    private func model(_ content: some ChartContent, xDomain: _ScaleDomain? = nil) -> _ChartModel {
        var records: [_MarkRecord] = []
        content._collect(into: &records)
        return model(records, xDomain: xDomain)
    }

    private func model<C: ChartContent>(xDomain: _ScaleDomain? = nil, @ChartContentBuilder _ content: () -> C) -> _ChartModel {
        model(content(), xDomain: xDomain)
    }

    private func model(_ records: [_MarkRecord], xDomain: _ScaleDomain?) -> _ChartModel {
        var configuration = _ChartConfiguration()
        configuration.xDomain = xDomain
        return _ChartModel(records: records, configuration: configuration)
    }

    @Test func aCurveIsSampledAcrossItsDomain() throws {
        let line = model(LinePlot(x: "x", y: "y", domain: 0...2) { $0 * $0 })
        #expect(line.records.count == 201)
        #expect(line.records.allSatisfy { $0.kind == .line && $0.lineGroup == 0 })
        let first = try #require(line.records.first)
        let last = try #require(line.records.last)
        #expect(first.x == .number(0) && first.y == .number(0))
        #expect(last.x == .number(2) && last.y == .number(4))
        #expect(first.xLabel == "x" && first.yLabel == "y")
    }

    @Test func withoutADomainItFollowsTheChart() throws {
        let fixed = model(LinePlot(x: "x", y: "y") { $0 }, xDomain: .numbers(-1...3))
        #expect(fixed.records.first?.x == .number(-1) && fixed.records.last?.x == .number(3))

        // Beside other marks, the curve spans their x values.
        let mixed = model {
            PointMark(x: .value("x", 10.0), y: .value("y", 1.0))
            PointMark(x: .value("x", 20.0), y: .value("y", 2.0))
            LinePlot(x: "x", y: "y") { $0 / 10 }
        }
        let samples = mixed.records.filter { $0.lineGroup != nil }
        #expect(samples.first?.x == .number(10) && samples.last?.x == .number(20))
        #expect(mixed.records.filter { $0.kind == .point }.count == 2)
    }

    @Test func undefinedValuesAreLeftOutAndBandsHaveTwoEdges() throws {
        let gaps = model(LinePlot(x: "x", y: "y", domain: -1...1) { 1 / $0 })
        #expect(gaps.records.allSatisfy { $0.y?.number?.isFinite == true })
        #expect(gaps.records.count < 201)

        let band = model(AreaPlot(x: "x", yStart: "low", yEnd: "high", domain: 0...1) { (yStart: $0, yEnd: $0 + 1) })
        let last = try #require(band.records.last)
        #expect(last.kind == .area && last.y == nil && last.yStart == .number(1) && last.yEnd == .number(2))

        let circle = model(LinePlot(x: "x", y: "y", t: "t", domain: 0...(2 * .pi)) { (x: cos($0), y: sin($0)) })
        #expect(circle.records.count == 201)
        #expect(abs((circle.records[50].x.flatMap(\.number) ?? 1)) < 0.01)
    }

    /// Labels as Text and as resources (#973).
    @Test func labelsTakeTextAndResources() throws {
        let x = Text("Time")
        let y = Text("Distance")
        let line = model(LinePlot(x: x, y: y, domain: 0...1) { $0 })
        #expect(line.records.first?.xLabel == "Time" && line.records.first?.yLabel == "Distance")
        let area = model(AreaPlot(x: x, yStart: Text("Low"), yEnd: Text("High"), domain: 0...1) { (yStart: 0, yEnd: $0) })
        #expect(area.records.first?.yLabel == "Low")
        let tx = LocalizedStringResource("t")
        let resource = model(LinePlot(x: LocalizedStringResource("Time"), y: LocalizedStringResource("Distance"), t: tx, domain: 0...1) { (x: $0, y: $0) })
        #expect(resource.records.count == 201)
        _ = model(AreaPlot(x: x, y: y, domain: 0...1) { $0 })
    }

    /// A typed Float step for axis values (#945).
    @Test func strideTakesAFloatStep() {
        let step: Float = 2.5
        _ = AxisMarks(values: .stride(by: step))
    }

    @Test func twoCurvesStaySeparateLines() {
        let both = model {
            LinePlot(x: "x", y: "y", domain: 0...1) { $0 }
            LinePlot(x: "x", y: "y", domain: 0...1) { 1 - $0 }
        }
        #expect(Set(both.records.compactMap(\.lineGroup)).count == 2)
    }
}
#endif
