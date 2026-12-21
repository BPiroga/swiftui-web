// Swift Charts' scroll target behaviors: `chartScrollTargetBehavior(.valueAligned(...))` with
// its major alignments and limit behaviors, the way scrollable charts declare them.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartScrollTargetTests {
    struct Sample: Identifiable {
        let id: Int
        let day: Date
        let steps: Double
    }

    @Test func valueAlignedBehaviorsKeepTheirOptions() {
        let daily = ValueAlignedChartScrollTargetBehavior(matching: DateComponents(hour: 0),
                                                          majorAlignment: .matching(DateComponents(day: 1)))
        if case .matching(let components) = daily.x { #expect(components.hour == 0) } else { Issue.record("x is not a calendar match") }
        if case .matching(let components) = daily.xMajor { #expect(components.day == 1) } else { Issue.record("major is not a calendar match") }
        #expect(daily.limitBehavior == .automatic)

        let units = ValueAlignedChartScrollTargetBehavior(unit: 5, majorAlignment: .page, limitBehavior: .always)
        if case .unit(let unit) = units.y { #expect(unit == 5) } else { Issue.record("y is not a unit") }
        if case .page = units.yMajor {} else { Issue.record("major is not a page") }
        #expect(units.limitBehavior == .always)

        let mixed = ValueAlignedChartScrollTargetBehavior(xMatching: DateComponents(minute: 0), yUnit: 2.5,
                                                          yMajorAlignment: .unit(10), limitBehavior: .never)
        if case .unit(let unit) = mixed.y { #expect(unit == 2.5) } else { Issue.record("y is not a unit") }
        if case .unit(let unit) = mixed.yMajor { #expect(unit == 10) } else { Issue.record("y major is not a unit") }
        #expect(mixed.xMajor == nil)
        #expect(mixed.limitBehavior == .never)
    }

    @Test func scrollableChartWithAValueAlignedBehaviorRenders() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let samples = (0..<14).map { Sample(id: $0, day: start.addingTimeInterval(Double($0) * 86_400), steps: Double($0 * 100)) }
        let chart = Chart(samples) { sample in
            BarMark(x: .value("Day", sample.day, unit: .day), y: .value("Steps", sample.steps))
        }
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: 7 * 86_400)
        .chartYVisibleDomain(length: 1_000)
        .chartScrollTargetBehavior(.valueAligned(matching: DateComponents(hour: 0),
                                                 majorAlignment: .matching(DateComponents(day: 1))))
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        #expect(!runtime.render(scale: 2).commands.isEmpty)

        let numeric = Chart(samples) { LineMark(x: .value("Index", $0.id), y: .value("Steps", $0.steps)) }
            .chartScrollTargetBehavior(.valueAligned(unit: 1, majorAlignment: .unit(7), limitBehavior: .always))
        let second = Runtime()
        second.textEngine = MetricsTextEngine()
        second.mount(numeric)
        second.layout(in: CGSize(width: 320, height: 240))
        #expect(!second.render(scale: 2).commands.isEmpty)
    }

    @Test func propertiesLimitScrollsOnlyWhenAlwaysLimited() {
        let always = ValueAlignedChartScrollTargetBehavior(unit: 1, limitBehavior: .always)
        let never = ValueAlignedChartScrollTargetBehavior(unit: 1, limitBehavior: .never)
        #expect(always.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: EnvironmentValues())).limitsScrolls)
        #expect(!never.properties(context: ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: EnvironmentValues())).limitsScrolls)
    }
}
#endif
