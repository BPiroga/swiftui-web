// Chart marks (charts/marks): bars between heights or widths given in points, edges moved on
// their own with `offset(xStart:xEnd:yStart:yEnd:)`, area bands per series across x painted down
// the y values, and the accepted compositing layers.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartMarkRangeTests {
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

    private func close(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

    @Test func barsBetweenPointsAcrossThePlot() throws {
        let full = try #require(fills(Chart { BarMark(x: .value("Month", "Jan")) }).first)
        let part = try #require(fills(Chart { BarMark(x: .value("Month", "Jan"), yStart: 10, yEnd: 50) }).first)
        #expect(close(part.minY - full.minY, 10) && close(part.height, 40) && close(part.width, full.width))

        let row = try #require(fills(Chart { BarMark(y: .value("Row", "A")) }).first)
        let span = try #require(fills(Chart { BarMark(xStart: 20, xEnd: 60, y: .value("Row", "A")) }).first)
        #expect(close(span.minX - row.minX, 20) && close(span.width, 40) && close(span.height, row.height))
    }

    @Test func edgesMoveOnTheirOwn() throws {
        func bar() -> BarMark { BarMark(x: .value("Month", "Jan"), y: .value("Sales", 40)) }
        let plain = try #require(fills(Chart { bar() }).first)
        let wider = try #require(fills(Chart { bar().offset(xStart: -2, xEnd: 2) }).first)
        #expect(close(wider.minX, plain.minX - 2) && close(wider.width, plain.width + 4) && wider.height == plain.height)
        let taller = try #require(fills(Chart { bar().offset(yStart: -3, yEnd: 3) }).first)
        #expect(close(taller.minY, plain.minY - 3) && close(taller.height, plain.height + 6))
        let shifted = try #require(fills(Chart { bar().offset(x: 5, yStart: 0, yEnd: 0) }).first)
        #expect(close(shifted.minX, plain.minX + 5) && shifted.size == plain.size)
        let lowered = try #require(fills(Chart { bar().offset(xStart: 1, xEnd: -1, y: 4) }).first)
        #expect(close(lowered.minY, plain.minY + 4) && close(lowered.width, plain.width - 2))
    }

    @Test func areaBandsAcrossXAndCompositingLayersDraw() {
        // A band across x keeps its range, its y value and its series.
        var records: [_MarkRecord] = []
        AreaMark(xStart: .value("Low", 1), xEnd: .value("High", 3), y: .value("Day", "Mon"), series: .value("City", "A"))._collect(into: &records)
        #expect(records.count == 1)
        #expect(records.first?.xStart == .number(1) && records.first?.xEnd == .number(3))
        #expect(records.first?.y == .category("Mon") && records.first?.dodge == "A")
        // It paints as one filled band down the y values, from each start to each end.
        func band(_ low: Double) -> [CGRect] {
            fills(Chart {
                AreaMark(xStart: .value("Low", low), xEnd: .value("High", 3), y: .value("Day", "Mon"))
                AreaMark(xStart: .value("Low", low + 1), xEnd: .value("High", 5), y: .value("Day", "Tue"))
            })
        }
        let raised = band(1), fromZero = band(0)
        #expect(raised.count == 1 && fromZero.count == 1)
        if let r = raised.first, let z = fromZero.first {
            #expect(r.width > 0 && r.height > 0)
            #expect(z.minX < r.minX && close(z.maxX, r.maxX) && close(z.minY, r.minY) && close(z.height, r.height))
        }
        let plain = fills(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Sales", 40)) })
        let layered = fills(Chart {
            BarMark(x: .value("Month", "Jan"), y: .value("Sales", 40)).compositingLayer()
            BarMark(x: .value("Month", "Jan"), y: .value("Sales", 40)).compositingLayer { $0.opacity(0.5) }
        }
        .chartYAxis { AxisMarks().compositingLayer { $0.blur(radius: 1) } })
        #expect(layered.count == 2 * plain.count)
    }

    @Test func areaBandsOfBothOrientationsShareAChart() {
        // Rows across x and columns up y each keep a filled band, whichever is declared first (#947).
        func mixed(rowsFirst: Bool) -> [CGRect] {
            fills(Chart {
                if rowsFirst {
                    AreaMark(xStart: .value("Low", 1), xEnd: .value("High", 3), y: .value("Row", 1)).foregroundStyle(.red)
                    AreaMark(xStart: .value("Low", 2), xEnd: .value("High", 4), y: .value("Row", 2)).foregroundStyle(.red)
                }
                AreaMark(x: .value("Column", 3), yStart: .value("Low", 3), yEnd: .value("High", 5)).foregroundStyle(.blue)
                AreaMark(x: .value("Column", 4), yStart: .value("Low", 4), yEnd: .value("High", 6)).foregroundStyle(.blue)
                if !rowsFirst {
                    AreaMark(xStart: .value("Low", 1), xEnd: .value("High", 3), y: .value("Row", 1)).foregroundStyle(.red)
                    AreaMark(xStart: .value("Low", 2), xEnd: .value("High", 4), y: .value("Row", 2)).foregroundStyle(.red)
                }
            })
        }
        let rowsFirst = mixed(rowsFirst: true), columnsFirst = mixed(rowsFirst: false)
        #expect(rowsFirst.count == 2 && columnsFirst.count == 2)
        #expect(rowsFirst.allSatisfy { $0.width > 0 && $0.height > 0 })
        let a = rowsFirst.sorted { $0.minX < $1.minX }, b = columnsFirst.sorted { $0.minX < $1.minX }
        for (p, q) in zip(a, b) {
            #expect(close(p.minX, q.minX) && close(p.minY, q.minY) && close(p.width, q.width) && close(p.height, q.height))
        }
    }
}
#endif
