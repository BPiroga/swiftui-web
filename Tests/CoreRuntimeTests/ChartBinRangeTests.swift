// Chart bins (charts/bins): a bin holds values from its lower bound up to its upper bound, which
// only the last bin of a set includes, and a bin works as a range expression.
import Testing
import SwiftUI
import Charts

#if !os(WASI)
@Suite struct ChartBinRangeTests {
    @Test func onlyTheLastBinIncludesItsUpperBound() {
        let bins = NumberBins(thresholds: [0.0, 10, 20, 30])
        #expect(bins.count == 3)
        #expect(bins[0].contains(0) && bins[0].contains(9.5) && !bins[0].contains(10))
        #expect(bins[1].contains(10) && !bins[1].contains(20))
        #expect(bins[2].contains(20) && bins[2].contains(30) && !bins[2].contains(30.5))
        #expect(!bins[0].contains(-1))
        // Pattern matching goes through the range expression.
        #expect(bins[0] ~= 5)
        // Equality is by the bounds alone.
        #expect(bins[2] == ChartBinRange(lowerBound: 20, upperBound: 30))
    }

    @Test func dateBinsCloseTheirLastBin() {
        let start = Date(timeIntervalSince1970: 0)
        let bins = DateBins(timeInterval: 60, range: start...start.addingTimeInterval(120))
        #expect(bins.count == 2)
        #expect(!bins[0].contains(start.addingTimeInterval(60)))
        #expect(bins[1].contains(start.addingTimeInterval(120)))
    }

    @Test func aBinIsARangeOfIndices() {
        let values = Array(0..<10)
        let open = ChartBinRange(lowerBound: 2, upperBound: 5)
        #expect(open.relative(to: values) == 2..<5)
        #expect(values[open] == [2, 3, 4])
    }

    @Test func literalTypesAreSpelled() {
        let width: MarkDimension = 12
        #expect(width == .fixed(12))
        #expect(MarkDimension.FloatLiteralType.self == Double.self)
        #expect(NumberBins<Double>.Index.self == Int.self)
    }

    @Test @MainActor func axisStylesAreAccepted() {
        let chart = Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 3)) }
            .chartXAxisStyle { axis in axis.frame(height: 40) }
            .chartYAxisStyle { $0 }
        _ = chart
    }
}
#endif
