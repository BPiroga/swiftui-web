// LayoutSubview.containerValues: a custom layout reads the values each subview's
// containerValue(_:_:) writers set, the outer writer winning as in the structural pass, and the
// defaults for a subview with none.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
extension ContainerValues {
    @Entry var layoutRank: Int = 0
    @Entry var layoutTitle: String = "untitled"
}

@MainActor private final class RankLog { var ranks: [Int] = []; var titles: [String] = [] }

/// Stacks its subviews in rank order and records what it read.
private struct RankedStack: Layout {
    let log: RankLog
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: 100, height: CGFloat(subviews.count) * 20)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ranks = subviews.map { $0.containerValues.layoutRank }
        let titles = subviews.map { $0.containerValues.layoutTitle }
        let log = self.log
        MainActor.assumeIsolated {
            log.ranks = ranks
            log.titles = titles
        }
        let order = subviews.indices.sorted { ranks[$0] < ranks[$1] }
        for (slot, index) in order.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(slot) * 20), proposal: ProposedViewSize(width: 100, height: 20))
        }
    }
}

@Suite @MainActor struct LayoutContainerValuesTests {
    @Test func layoutReadsEachSubviewsContainerValues() {
        let log = RankLog()
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(RankedStack(log: log) {
            Color.red.containerValue(\.layoutRank, 2)._probe("red")
            Color.green.containerValue(\.layoutRank, 1).containerValue(\.layoutTitle, "green")._probe("green")
            Color.blue._probe("blue")
            Color.gray.containerValue(\.layoutRank, 5).containerValue(\.layoutRank, 3)
        })
        runtime.layout(in: CGSize(width: 200, height: 200))
        #expect(log.ranks == [2, 1, 0, 3])
        #expect(log.titles == ["untitled", "green", "untitled", "untitled"])
        // Placed in rank order, 20 pt apart: blue (0), green (1), red (2). The stack is centred
        // in the window, so compare against blue's place.
        let top = runtime.probeFrames["blue"]!.minY
        #expect(runtime.probeFrames["green"]?.minY == top + 20)
        #expect(runtime.probeFrames["red"]?.minY == top + 40)
    }
}
#endif
