// Small SwiftUICore gaps: every-minute timeline entries, hashable scroll targets, the content
// offset adjustment behaviours, the preferred colour scheme key and mesh gradients from
// resolved colours.
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct CoreGapsDec21cTests {
    @Test func everyMinuteEntriesStepByAMinute() {
        var entries = EveryMinuteTimelineSchedule().entries(from: Date(timeIntervalSinceReferenceDate: 125), mode: .normal)
        #expect(entries.next() == Date(timeIntervalSinceReferenceDate: 120))
        #expect(entries.next() == Date(timeIntervalSinceReferenceDate: 180))
        let first = Array(EveryMinuteTimelineSchedule().entries(from: Date(timeIntervalSinceReferenceDate: 60), mode: .normal).prefix(3))
        #expect(first.count == 3 && first[2] == Date(timeIntervalSinceReferenceDate: 180))
    }

    @Test func scrollTargetsHashByRectAndAnchor() {
        let a = ScrollTarget(rect: CGRect(x: 0, y: 10, width: 20, height: 30), anchor: .top)
        let b = ScrollTarget(rect: CGRect(x: 0, y: 10, width: 20, height: 30), anchor: .top)
        let c = ScrollTarget(rect: CGRect(x: 0, y: 10, width: 20, height: 30), anchor: nil)
        #expect(a == b && a != c)
        #expect(Set([a, b, c]).count == 2)
        #expect(ScrollContentOffsetAdjustmentBehavior.automatic != .disabled)
    }

    @Test func thePreferredSchemeNearestTheRootWins() {
        var value = PreferredColorSchemeKey.defaultValue
        #expect(value == nil)
        PreferredColorSchemeKey.reduce(value: &value) { .dark }
        PreferredColorSchemeKey.reduce(value: &value) { .light }
        #expect(value == .dark)
    }

    @Test func meshGradientsFromResolvedColours() {
        let points: [SIMD2<Float>] = [[0, 0], [1, 0], [0, 1], [1, 1]]
        let red = Color.Resolved(red: 1, green: 0, blue: 0)
        let a = MeshGradient(width: 2, height: 2, points: points, resolvedColors: [red, red, red, red])
        let b = MeshGradient(width: 2, height: 2, points: points, colors: [Color(red), Color(red), Color(red), Color(red)])
        #expect(a == b)
        let point = MeshGradient.BezierPoint(position: [0.5, 0.5], leadingControlPoint: [0.4, 0.5], topControlPoint: [0.5, 0.4],
                                             trailingControlPoint: [0.6, 0.5], bottomControlPoint: [0.5, 0.6])
        #expect(point.topLeadingControlPoint == point.position)
    }
}

@Suite struct TransactionOffsetAdjustmentTests {
    @Test func aTransactionCarriesTheOffsetAdjustment() {
        var transaction = Transaction()
        #expect(transaction.scrollContentOffsetAdjustmentBehavior == .automatic)
        transaction.scrollContentOffsetAdjustmentBehavior = .disabled
        #expect(transaction.scrollContentOffsetAdjustmentBehavior == .disabled)
    }
}
