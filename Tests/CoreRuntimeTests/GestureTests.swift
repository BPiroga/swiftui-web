// Phase 6: gestures — drag, long press (ticking on the animation clock), tap counts, composition,
// @GestureState, and priority over subviews.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Log { var events: [String] = [] }

@Suite @MainActor struct GestureTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    // A 40 × 20 box centred in 200 × 100: x 80…120, y 40…60.
    private func press(_ runtime: Runtime, from start: CGPoint, through points: [CGPoint] = [], to end: CGPoint, times: [Double]? = nil) {
        var t = 0.0
        runtime.pointerDown(at: start, time: t)
        for point in points { t += 0.05; runtime.pointerMoved(to: point, time: t) }
        t += 0.05
        runtime.pointerUp(at: end, time: times?.last ?? t)
    }

    @Test func dragReportsTranslationAfterTheMinimumDistance() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).gesture(
            DragGesture().onChanged { log.events.append("changed \(Int($0.translation.width)),\(Int($0.translation.height)) at \(Int($0.location.x)),\(Int($0.location.y))") }
                .onEnded { log.events.append("ended \(Int($0.translation.width)) v\(Int($0.velocity.width.rounded()))") }))
        press(runtime, from: CGPoint(x: 90, y: 50), through: [CGPoint(x: 95, y: 50), CGPoint(x: 110, y: 52), CGPoint(x: 130, y: 55)], to: CGPoint(x: 130, y: 55))
        // The 5 pt move is below the 10 pt minimum; then local translations from the start.
        #expect(log.events == ["changed 20,2 at 30,12", "changed 40,5 at 50,15", "ended 40 v400"])
        // A release without reaching the minimum ends nothing; global spaces report window points.
        log.events.removeAll()
        press(runtime, from: CGPoint(x: 90, y: 50), through: [CGPoint(x: 93, y: 50)], to: CGPoint(x: 93, y: 50))
        #expect(log.events.isEmpty)
        let global = Log()
        let g = self.runtime(Color.red.frame(width: 40, height: 20).gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { global.events.append("\(Int($0.startLocation.x)),\(Int($0.startLocation.y))→\(Int($0.location.x))") }))
        press(g, from: CGPoint(x: 90, y: 50), through: [CGPoint(x: 100, y: 50)], to: CGPoint(x: 100, y: 50))
        #expect(global.events == ["90,50→100"])
    }

    @Test func namedGesturesRespondUnlessDisabled() {
        let log = Log()
        let runtime = runtime(VStack(spacing: 0) {
            Color.red.frame(width: 40, height: 20).gesture(TapGesture().onEnded { log.events.append("tap") }, name: "tap")
            Color.blue.frame(width: 40, height: 20).highPriorityGesture(TapGesture().onEnded { log.events.append("high") }, name: "high", isEnabled: false)
            Color.green.frame(width: 40, height: 20).simultaneousGesture(TapGesture().onEnded { log.events.append("both") }, name: "both")
        })
        // Rows at y 20…40, 40…60 and 60…80.
        for y in [30.0, 50, 70] { press(runtime, from: CGPoint(x: 100, y: y), to: CGPoint(x: 100, y: y)) }
        #expect(log.events == ["tap", "both"])
    }

    @Test func typeErasedGesturesRecogniseLikeTheGestureTheyHold() {
        let log = Log()
        let tap = AnyGesture(TapGesture().onEnded { log.events.append("tap") })
        let erased: AnyGesture<Void> = AnyGesture(tap)
        let runtime = runtime(Color.red.frame(width: 40, height: 20).gesture(erased))
        press(runtime, from: CGPoint(x: 100, y: 50), to: CGPoint(x: 100, y: 50))
        #expect(log.events == ["tap"])
        // A drag behind the eraser still reports its translation.
        let moved = Log()
        let drag = AnyGesture(DragGesture(minimumDistance: 0).map { $0.translation.width }.onEnded { moved.events.append("\(Int($0))") })
        let dragging = self.runtime(Color.red.frame(width: 40, height: 20).gesture(drag))
        press(dragging, from: CGPoint(x: 90, y: 50), through: [CGPoint(x: 110, y: 50)], to: CGPoint(x: 110, y: 50))
        #expect(moved.events == ["20"])
    }

    @Test func theOlderLongPressSpellingReportsThePress() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).onLongPressGesture(minimumDuration: 0.5, maximumDistance: 100, pressing: { log.events.append($0 ? "down" : "up") }) { log.events.append("pressed") })
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 1)
        runtime.advanceAnimations(elapsed: 0.6)
        runtime.pointerUp(at: CGPoint(x: 100, y: 50), time: 2)
        #expect(log.events == ["down", "pressed", "up"])
    }

    @Test func longPressTicksOnTheAnimationClockAndCancelsOnMovement() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).onLongPressGesture(minimumDuration: 0.5) { log.events.append("pressed") } onPressingChanged: { log.events.append($0 ? "down" : "up") })
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 1)
        #expect(log.events == ["down"])
        #expect(runtime.advanceAnimations(elapsed: 0.2))
        #expect(log.events == ["down"])
        runtime.advanceAnimations(elapsed: 0.4)
        #expect(log.events == ["down", "pressed"])
        runtime.pointerUp(at: CGPoint(x: 100, y: 50), time: 2)
        #expect(log.events == ["down", "pressed", "up"])
        // Moving too far before the duration cancels; a short press never fires.
        log.events.removeAll()
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 3)
        runtime.pointerMoved(to: CGPoint(x: 130, y: 50), time: 3.1)
        runtime.advanceAnimations(elapsed: 1)
        runtime.pointerUp(at: CGPoint(x: 130, y: 50), time: 3.2)
        #expect(log.events == ["down", "up"])
        log.events.removeAll()
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 4)
        runtime.pointerUp(at: CGPoint(x: 100, y: 50), time: 4.1)
        #expect(log.events == ["down", "up"])
    }

    @Test func anOptionalGestureRunsOnlyWhenPresent() {
        let log = Log()
        func box(_ enabled: Bool) -> some View {
            Color.red.frame(width: 40, height: 20).gesture(enabled ? TapGesture().onEnded { log.events.append("tap") } : nil)
        }
        let p = CGPoint(x: 100, y: 50)
        let on = runtime(box(true))
        on.pointerDown(at: p, time: 0); on.pointerUp(at: p, time: 0.05)
        #expect(log.events == ["tap"])
        let off = runtime(box(false))
        off.pointerDown(at: p, time: 1); off.pointerUp(at: p, time: 1.05)
        #expect(log.events == ["tap"])
    }

    @Test func tapCountsAndGestureStateUpdating() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).gesture(TapGesture(count: 2).onEnded { log.events.append("double") }))
        let p = CGPoint(x: 100, y: 50)
        runtime.pointerDown(at: p, time: 0); runtime.pointerUp(at: p, time: 0.05)
        #expect(log.events.isEmpty)
        runtime.pointerDown(at: p, time: 0.2); runtime.pointerUp(at: p, time: 0.25)
        #expect(log.events == ["double"])
        // Two taps too far apart do not count.
        runtime.pointerDown(at: p, time: 1); runtime.pointerUp(at: p, time: 1.05)
        runtime.pointerDown(at: p, time: 2); runtime.pointerUp(at: p, time: 2.05)
        #expect(log.events == ["double"])
        // onTapGesture(count:) counts too.
        let modifier = self.runtime(Color.red.frame(width: 40, height: 20).onTapGesture(count: 2) { log.events.append("modifier") })
        modifier.pointerDown(at: p, time: 5); modifier.pointerUp(at: p, time: 5.05)
        #expect(!log.events.contains("modifier"))
        modifier.pointerDown(at: p, time: 5.2); modifier.pointerUp(at: p, time: 5.25)
        #expect(log.events.last == "modifier")
        // @GestureState follows the gesture and resets when it ends.
        struct Held: View {
            @GestureState var held = false
            let log: Log
            var body: some View {
                Text(held ? "Held" : "Idle")._probe(held ? "held" : "idle").frame(width: 40, height: 20)
                    .gesture(LongPressGesture(minimumDuration: 0.1).updating($held) { value, state, _ in state = value })
            }
        }
        let held = self.runtime(Held(log: log))
        #expect(held.probeFrames["idle"] != nil)
        held.pointerDown(at: p, time: 0)
        held.layout(in: CGSize(width: 200, height: 100))
        #expect(held.probeFrames["held"] != nil)
        held.advanceAnimations(elapsed: 0.2)
        held.pointerUp(at: p, time: 0.3)
        held.layout(in: CGSize(width: 200, height: 100))
        #expect(held.probeFrames["idle"] != nil)
    }

    @Test func spatialTapsReportWhereTheyLanded() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).gesture(SpatialTapGesture().onEnded { log.events.append("\(Int($0.location.x)),\(Int($0.location.y))") }))
        runtime.pointerDown(at: CGPoint(x: 90, y: 45), time: 0); runtime.pointerUp(at: CGPoint(x: 92, y: 46), time: 0.05)
        #expect(log.events == ["12,6"])
        // A press that moves away is no tap; a global space reports window points; counts hold.
        runtime.pointerDown(at: CGPoint(x: 90, y: 45), time: 1); runtime.pointerUp(at: CGPoint(x: 118, y: 46), time: 1.05)
        #expect(log.events == ["12,6"])
        let global = Log()
        let g = self.runtime(Color.red.frame(width: 40, height: 20).gesture(SpatialTapGesture(count: 2, coordinateSpace: .global).onEnded { global.events.append("\(Int($0.location.x)),\(Int($0.location.y))") }))
        g.pointerDown(at: CGPoint(x: 100, y: 50), time: 0); g.pointerUp(at: CGPoint(x: 100, y: 50), time: 0.05)
        #expect(global.events.isEmpty)
        g.pointerDown(at: CGPoint(x: 101, y: 51), time: 0.2); g.pointerUp(at: CGPoint(x: 101, y: 51), time: 0.25)
        #expect(global.events == ["101,51"])
    }

    @Test func tapActionsReceiveWhereTheTapLanded() {
        // IceCubes' zoomable media: `.onTapGesture(count: 2, perform: doubleTapAction)` with a
        // `(CGPoint) -> Void`; the location is in the view's own space unless another is named.
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).onTapGesture(count: 2) { point in
            log.events.append("double \(Int(point.x)),\(Int(point.y))")
        })
        runtime.pointerDown(at: CGPoint(x: 90, y: 45), time: 0); runtime.pointerUp(at: CGPoint(x: 90, y: 45), time: 0.05)
        #expect(log.events.isEmpty)
        runtime.pointerDown(at: CGPoint(x: 91, y: 46), time: 0.2); runtime.pointerUp(at: CGPoint(x: 91, y: 46), time: 0.25)
        #expect(log.events == ["double 11,6"])
        let global = Log()
        let g = self.runtime(Color.red.frame(width: 40, height: 20).onTapGesture(coordinateSpace: .global) { point in
            global.events.append("\(Int(point.x)),\(Int(point.y))")
        })
        g.pointerDown(at: CGPoint(x: 100, y: 50), time: 0); g.pointerUp(at: CGPoint(x: 100, y: 50), time: 0.05)
        #expect(global.events == ["100,50"])
        // A closure that takes no location still reaches the plain tap action.
        let plain = Log()
        let p = self.runtime(Color.red.frame(width: 40, height: 20).onTapGesture { plain.events.append("tap") })
        p.pointerDown(at: CGPoint(x: 100, y: 50), time: 0); p.pointerUp(at: CGPoint(x: 100, y: 50), time: 0.05)
        #expect(plain.events == ["tap"])
    }

    @Test func sequencedSimultaneousAndExclusive() {
        let log = Log()
        let sequence = LongPressGesture(minimumDuration: 0.1).sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                switch value {
                case .first: log.events.append("pressing")
                case .second(_, let drag): log.events.append(drag.map { "drag \(Int($0.translation.width))" } ?? "ready")
                }
            }
            .onEnded { _ in log.events.append("done") }
        let runtime = runtime(Color.red.frame(width: 40, height: 20).gesture(sequence))
        runtime.pointerDown(at: CGPoint(x: 90, y: 50), time: 0)
        runtime.advanceAnimations(elapsed: 0.2)
        runtime.pointerMoved(to: CGPoint(x: 100, y: 50), time: 0.3)
        runtime.pointerUp(at: CGPoint(x: 110, y: 50), time: 0.4)
        #expect(log.events == ["pressing", "ready", "drag 10", "done"])
        // Simultaneous: both values arrive; exclusive: the first to activate wins.
        let both = Log()
        let sim = self.runtime(Color.red.frame(width: 40, height: 20).gesture(
            DragGesture(minimumDistance: 0).simultaneously(with: TapGesture()).onEnded { both.events.append("drag \($0.first != nil) tap \($0.second != nil)") }))
        sim.pointerDown(at: CGPoint(x: 90, y: 50), time: 0); sim.pointerMoved(to: CGPoint(x: 92, y: 50), time: 0.1); sim.pointerUp(at: CGPoint(x: 92, y: 50), time: 0.2)
        #expect(both.events.contains("drag true tap false") && both.events.contains("drag true tap true"))
        let ex = Log()
        let exclusive = self.runtime(Color.red.frame(width: 40, height: 20).gesture(
            DragGesture(minimumDistance: 0).exclusively(before: LongPressGesture(minimumDuration: 0.1)).onEnded { value in
                if case .first = value { ex.events.append("drag") } else { ex.events.append("press") }
            }))
        exclusive.pointerDown(at: CGPoint(x: 90, y: 50), time: 0); exclusive.pointerMoved(to: CGPoint(x: 95, y: 50), time: 0.1)
        exclusive.advanceAnimations(elapsed: 1)
        exclusive.pointerUp(at: CGPoint(x: 95, y: 50), time: 0.2)
        #expect(ex.events == ["drag"])
    }

    /// A `focusable` view (a 2048 board taking its arrow keys) does not swallow the drag
    /// gesture of the view around it: the swipe reaches the gesture, and the press still gives
    /// the board focus when it ends on it.
    @Test func aFocusableViewPassesThePressToTheGestureAroundIt() {
        let log = Log()
        let runtime = runtime(Color.red.frame(width: 40, height: 20).focusable()
            .onKeyPress(.upArrow) { log.events.append("up"); return .handled }
            .gesture(DragGesture().onChanged { log.events.append("drag \(Int($0.translation.width))") }.onEnded { _ in log.events.append("ended") }))
        let board = runtime.semanticsTree().first { $0.isFocusable }!
        #expect(runtime.focusedIdentifier == nil)
        press(runtime, from: CGPoint(x: 85, y: 50), through: [CGPoint(x: 100, y: 50), CGPoint(x: 115, y: 50)], to: CGPoint(x: 115, y: 50))
        #expect(log.events == ["drag 15", "drag 30", "ended"])
        // The press that ended on the board focused it; its keys arrive now.
        #expect(runtime.focusedIdentifier == board.identifier)
        #expect(runtime.keyDown(KeyEvent(key: .upArrow, modifiers: [])) && log.events.last == "up")
        // A press released off the board leaves focus alone.
        runtime.focus(semanticsIdentifier: nil)
        press(runtime, from: CGPoint(x: 85, y: 50), to: CGPoint(x: 150, y: 90))
        #expect(runtime.focusedIdentifier == nil)
        // The gesture inside the focusable (the other order) takes the swipe too.
        let inner = Log()
        let inside = self.runtime(Color.red.frame(width: 40, height: 20)
            .gesture(DragGesture().onChanged { inner.events.append("drag \(Int($0.translation.width))") }).focusable())
        press(inside, from: CGPoint(x: 85, y: 50), through: [CGPoint(x: 100, y: 50)], to: CGPoint(x: 100, y: 50))
        #expect(inner.events == ["drag 15"])
        #expect(inside.focusedIdentifier == inside.semanticsTree().first { $0.isFocusable }!.identifier)
    }

    /// A card that opens on a tap (Scrumdinger's scrum list, issue 589) is named after what it
    /// holds, and Return on it, or the overlay's click, opens it as a pointer tap does.
    @Test func aTappableCardIsNamedAndOpensFromTheKeyboard() {
        let log = Log()
        let runtime = runtime(VStack(alignment: .leading) {
            Text("Design review")
            Text("3").accessibilityLabel("3 attendees")
        }.contentShape(.rect).onTapGesture { log.events.append("open") })
        let card = runtime.semanticsTree().first { $0.role == .button }!
        #expect(card.label == "Design review 3 attendees")
        runtime.activate(semanticsIdentifier: card.identifier)
        #expect(log.events == ["open"])
        runtime.focus(semanticsIdentifier: card.identifier)
        #expect(runtime.keyDown(KeyEvent(key: .return, modifiers: [])))
        #expect(log.events == ["open", "open"])
        // A double tap still takes two presses with a pointer; one activation is not one.
        let double = Log()
        let twice = self.runtime(Text("Zoom").onTapGesture(count: 2) { double.events.append("zoom") })
        twice.activate(semanticsIdentifier: twice.semanticsTree().first { $0.role == .button }!.identifier)
        #expect(double.events.isEmpty)
    }

    @Test func highPriorityGestureBeatsAnInnerButton() {
        let log = Log()
        let inner = self.runtime(Button("Tap") { log.events.append("button") }.gesture(TapGesture().onEnded { log.events.append("gesture") }))
        let p = CGPoint(x: 100, y: 50)
        inner.pointerDown(at: p, time: 0); inner.pointerUp(at: p, time: 0.1)
        #expect(log.events == ["button"])
        log.events.removeAll()
        let high = self.runtime(Button("Tap") { log.events.append("button") }.highPriorityGesture(TapGesture().onEnded { log.events.append("gesture") }))
        high.pointerDown(at: p, time: 0); high.pointerUp(at: p, time: 0.1)
        #expect(log.events == ["gesture"])
        // Gesture nodes expose their children rather than themselves.
        #expect(high.semanticsTree().contains { $0.label == "Tap" })
    }
}

// sw-shape-shortcuts (decision 0021): `contentShape` decides where a gesture above it is hit.
@Suite @MainActor struct ContentShapeTests {
    @Test func gesturesHitInsideTheContentShape() {
        let log = Log()
        let runtime = Runtime()
        runtime.mount(
            Color.clear.frame(width: 100, height: 100)
                .contentShape(.circle)
                .onTapGesture { log.events.append("tap") }
        )
        runtime.layout(in: CGSize(width: 100, height: 100))
        // The centre is inside the circle, a corner is not.
        runtime.pointerDown(at: CGPoint(x: 50, y: 50), time: 0)
        runtime.pointerUp(at: CGPoint(x: 50, y: 50), time: 0.05)
        runtime.pointerDown(at: CGPoint(x: 3, y: 3), time: 1)
        runtime.pointerUp(at: CGPoint(x: 3, y: 3), time: 1.05)
        #expect(log.events == ["tap"])
        #expect(runtime.interactiveNode(at: CGPoint(x: 50, y: 50)) != nil && runtime.interactiveNode(at: CGPoint(x: 3, y: 3)) == nil)
    }

    @Test func shortcutsAreTheShapes() {
        let rect = CGRect(x: 0, y: 0, width: 40, height: 20)
        func path<S: Shape>(_ shape: S) -> Path { shape.path(in: rect) }
        #expect(path(.rect) == Rectangle().path(in: rect))
        #expect(path(.rect(cornerRadius: 5)) == RoundedRectangle(cornerRadius: 5).path(in: rect))
        #expect(path(.capsule) == Capsule().path(in: rect) && path(.circle) == Circle().path(in: rect))
        #expect(path(.ellipse) == Ellipse().path(in: rect))
        #expect(path(.rect(topLeadingRadius: 4)) == UnevenRoundedRectangle(topLeadingRadius: 4).path(in: rect))
        #expect(path(.buttonBorder) == RoundedRectangle(cornerRadius: 8).path(in: rect))
        #expect(path(.containerRelative) == ContainerRelativeShape().path(in: rect))
        #expect(ButtonBorderShape.capsule.path(in: rect) == Capsule().path(in: rect))
        #expect(ButtonBorderShape.capsule.inset(by: 2).path(in: rect) == Capsule().path(in: rect.insetBy(dx: 2, dy: 2)))
    }
}
#endif
