// ChartProxy (charts/proxy): the span a value covers, the scales' domains, the colour and
// symbol each series got, and angles around the plot's centre.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartProxyValueTests {
    private func capture(_ chart: some View) -> ChartProxy? {
        var captured: ChartProxy?
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartOverlay { proxy in _ProxyCapture(proxy: proxy) { captured = $0 } }.padding(16).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        _ = runtime.render(scale: 2)
        return captured
    }

    private var bars: some View {
        Chart {
            BarMark(x: .value("Month", "Jan"), y: .value("Sales", 42))
            BarMark(x: .value("Month", "Feb"), y: .value("Sales", 58))
            BarMark(x: .value("Month", "Mar"), y: .value("Sales", 90))
        }
    }

    private var points: some View {
        Chart {
            PointMark(x: .value("X", 1), y: .value("Y", 2)).foregroundStyle(by: .value("Kind", "Online"))
            PointMark(x: .value("X", 2), y: .value("Y", 3)).foregroundStyle(by: .value("Kind", "Store"))
        }
    }

    @Test func positionRangesCoverBandsAndPoints() throws {
        let proxy = try #require(capture(bars))
        let width = proxy.plotSize.width
        let feb = try #require(proxy.positionRange(forX: "Feb"))
        #expect(abs(feb.lowerBound - width / 3) < 0.01 && abs(feb.upperBound - 2 * width / 3) < 0.01)
        let y = try #require(proxy.positionRange(forY: 50.0))
        let position = try #require(proxy.position(forY: 50.0))
        #expect(y.lowerBound == position && y.upperBound == position)
        let rect = try #require(proxy.positionRange(for: (x: "Jan", y: 50.0)))
        #expect(abs(rect.minX) < 0.01 && abs(rect.width - width / 3) < 0.01 && rect.minY == position && rect.height == 0)
        #expect(proxy.positionRange(forX: "Dec") == nil)
    }

    @Test func domainsListCategoriesOrEnds() throws {
        let proxy = try #require(capture(bars))
        #expect(proxy.xDomain(dataType: String.self) == ["Jan", "Feb", "Mar"])
        let y = proxy.yDomain(dataType: Double.self)
        #expect(y.count == 2 && y.first == 0 && (y.last ?? 0) >= 90)
    }

    @Test func seriesColoursAndSymbols() throws {
        let plain = try #require(capture(points))
        #expect(plain.foregroundStyleDomain(dataType: String.self) == ["Online", "Store"])
        #expect(plain.foregroundStyle(for: "Online") != nil && plain.foregroundStyle(for: "Elsewhere") == nil)
        #expect(plain.symbol(for: "Online") == nil && plain.symbolDomain(dataType: String.self).isEmpty)
        #expect(plain.lineStyle(for: "Online") == nil && plain.symbolSize(for: "Online") == nil)

        let shaped = try #require(capture(points.chartSymbolScale(["Online": BasicChartSymbolShape.square])))
        #expect(shaped.symbol(for: "Online")?._symbol == .square)
        #expect(shaped.symbolDomain(dataType: String.self) == ["Online"])
    }

    @Test func dateSeriesComeBackAsDates() throws {
        // Series encoded by a date list those dates in the typed domain, matching their colours (#943).
        let first = Date(timeIntervalSinceReferenceDate: 0), second = Date(timeIntervalSinceReferenceDate: 86_400 * 31)
        let proxy = try #require(capture(Chart {
            PointMark(x: .value("Day", 1), y: .value("Sales", 10)).foregroundStyle(by: .value("Series date", first))
            PointMark(x: .value("Day", 2), y: .value("Sales", 20)).foregroundStyle(by: .value("Series date", second))
        }))
        let domain = proxy.foregroundStyleDomain(dataType: Date.self)
        #expect(domain == [first, second])
        #expect(proxy.foregroundStyle(for: first) != nil && proxy.foregroundStyle(for: second) != nil)
        // A number series still comes back as a number, and strings as strings.
        let counted = try #require(capture(Chart {
            PointMark(x: .value("Day", 1), y: .value("Sales", 10)).foregroundStyle(by: .value("Size", 3))
        }))
        #expect(counted.foregroundStyleDomain(dataType: Int.self) == [3])
    }

    @Test func anglesRunClockwiseFromTwelveOClock() throws {
        let proxy = try #require(capture(bars))
        let size = proxy.plotSize
        #expect(abs(proxy.angle(at: CGPoint(x: size.width / 2, y: 0)).radians) < 1e-9)
        #expect(abs(proxy.angle(at: CGPoint(x: size.width, y: size.height / 2)).degrees - 90) < 1e-9)
        #expect(abs(proxy.angle(at: CGPoint(x: 0, y: size.height / 2)).degrees - 270) < 1e-9)
    }

    @Test func anErasedSymbolDrawsAsItsShape() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        let erased = AnyChartSymbolShape(BasicChartSymbolShape.diamond)
        #expect(erased.path(in: rect).boundingRect == BasicChartSymbolShape.diamond.path(in: rect).boundingRect)
        #expect(erased._symbol == .diamond && erased.perceptualUnitRect == BasicChartSymbolShape.diamond.perceptualUnitRect)
    }
}
#endif
