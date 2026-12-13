// SpatialEventGesture: a press reports one contact as a SpatialEventCollection, active while
// it moves and ended (or cancelled) when it lets go, with the held modifier keys.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class SpatialLog {
    var changed: [SpatialEventCollection] = []
    var ended: [SpatialEventCollection] = []
}

@Suite @MainActor struct SpatialEventGestureTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    // A 40 × 20 box centred in 200 × 100: x 80…120, y 40…60.
    private func box(_ gesture: SpatialEventGesture, _ log: SpatialLog) -> some View {
        Color.red.frame(width: 40, height: 20).gesture(
            gesture.onChanged { log.changed.append($0) }.onEnded { log.ended.append($0) })
    }

    @Test func aPressIsOneActiveContactThatEnds() {
        let log = SpatialLog()
        let runtime = runtime(box(SpatialEventGesture(), log))
        runtime.pointerDown(at: CGPoint(x: 90, y: 50), time: 1)
        runtime.pointerMoved(to: CGPoint(x: 100, y: 52), time: 1.1)
        runtime.pointerUp(at: CGPoint(x: 104, y: 55), time: 1.2)

        #expect(log.changed.count == 2)
        #expect(log.ended.count == 1)
        let first = log.changed[0], moved = log.changed[1], last = log.ended[0]
        #expect(first.count == 1)
        #expect(first.first?.phase == .active)
        #expect(first.first?.kind == .touch)
        #expect(first.first?.location == CGPoint(x: 10, y: 10))
        #expect(first.first?.timestamp == 1)
        #expect(first.first?.inputDevicePose == nil)
        #expect(moved.first?.location == CGPoint(x: 20, y: 12))
        #expect(last.first?.phase == .ended)
        #expect(last.first?.location == CGPoint(x: 24, y: 15))
        // One contact keeps its identity through the press.
        #expect(first.first?.id == last.first?.id)
        #expect(Array(last.map(\.phase)) == [.ended])
        #expect(last[last.startIndex].phase == .ended)
        #expect(last.index(after: last.startIndex) == last.endIndex)
    }

    @Test func eachPressIsANewContact() throws {
        let log = SpatialLog()
        let runtime = runtime(box(SpatialEventGesture(), log))
        runtime.pointerDown(at: CGPoint(x: 90, y: 50), time: 1)
        runtime.pointerUp(at: CGPoint(x: 90, y: 50), time: 1.1)
        runtime.pointerDown(at: CGPoint(x: 95, y: 50), time: 2)
        runtime.pointerUp(at: CGPoint(x: 95, y: 50), time: 2.1)
        #expect(log.ended.count == 2)
        #expect(log.ended[0].first?.id != log.ended[1].first?.id)
        // An ID saved from one callback finds that contact in a later collection (#774).
        let saved = try #require(log.ended[1].first?.id)
        #expect(log.ended[1][saved]?.location == log.ended[1].first?.location)
        #expect(log.ended[0][saved] == nil)
    }

    @Test func globalSpaceReportsWindowPointsAndModifiers() {
        let log = SpatialLog()
        let runtime = runtime(box(SpatialEventGesture(coordinateSpace: .global), log))
        runtime.pointerModifiersChanged(.shift)
        runtime.pointerDown(at: CGPoint(x: 90, y: 50), time: 1)
        runtime.pointerUp(at: CGPoint(x: 92, y: 50), time: 1.1)
        #expect(log.changed.first?.first?.location == CGPoint(x: 90, y: 50))
        #expect(log.ended.first?.first?.location == CGPoint(x: 92, y: 50))
        #expect(log.ended.first?.first?.modifierKeys == .shift)
    }
}
#endif
