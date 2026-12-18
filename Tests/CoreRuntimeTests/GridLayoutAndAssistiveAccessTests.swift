// The grid layout's cache and spacing members, an animation schedule's own entries, an Assistive
// Access scene that adds no window, and the literal and element types small value types declare
// (Grid.swift, TimelineView.swift, AssistiveAccess.swift).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct GridLayoutAndAssistiveAccessTests {
    @Test func aGridLayoutStillLaysOutItsRows() {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(AnyLayout(GridLayout(horizontalSpacing: 0, verticalSpacing: 0)) {
            GridRow {
                Color.red.frame(width: 10, height: 10)._probe("a")
                Color.blue.frame(width: 20, height: 10)._probe("b")
            }
            GridRow {
                Color.green.frame(width: 30, height: 20)._probe("c")
                Color.gray.frame(width: 5, height: 5)._probe("d")
            }
        })
        runtime.layout(in: CGSize(width: 200, height: 200))
        let a = runtime.probeFrames["a"], c = runtime.probeFrames["c"]
        #expect(a != nil && c != nil)
        if let a, let c { #expect(c.minY >= a.maxY && abs(a.midX - c.midX) < 0.5) }
        let layout = GridLayout()
        #expect(GridLayout.Cache.self != Void.self as Any.Type)
        #expect(layout.animatableData == GridLayout.AnimatableData(-1, -1))
    }

    @Test func anAnimationScheduleStepsByItsMinimumInterval() {
        let start = Date(timeIntervalSince1970: 100)
        var entries: AnimationTimelineSchedule.Entries = AnimationTimelineSchedule(minimumInterval: 0.5).entries(from: start, mode: .normal)
        #expect(entries.next() == start)
        #expect(entries.next() == start.addingTimeInterval(0.5))
    }

    @Test func anAssistiveAccessSceneAddsNoWindow() {
        let scene = AssistiveAccess { Text("Simple") }
        #expect(AssistiveAccess<Text>._windows(of: scene).isEmpty)
        let triggers: SubmitTriggers = [.text, .search]
        #expect(triggers.contains(.search))
        let device: PreviewDevice = "iPhone 16"
        #expect(device.rawValue == "iPhone 16")
    }
}
#endif
