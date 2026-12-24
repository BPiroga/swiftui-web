// The iOS sheet's card and the full-screen cover as things that move: they slide up from the
// window's bottom, follow the finger between detents or off the screen, and settle with a
// spring that a new touch interrupts (Docs/elements/Presentation.md, "Movement").

/// A value carried to its target by a critically damped spring, advanced frame by frame so its
/// target and velocity can change on the way.
package struct MotionSpring {
    package var value: CGFloat
    package var velocity: CGFloat
    package var target: CGFloat
    /// Seconds: about the time the movement seems to take.
    package var response: Double

    package init(value: CGFloat, velocity: CGFloat = 0, target: CGFloat, response: Double) {
        self.value = value; self.velocity = velocity; self.target = target; self.response = response
    }

    package mutating func advance(by elapsed: Double) {
        let omega = 2 * Double.pi / max(0.01, response)
        let x = Double(value - target), v = Double(velocity)
        let envelope = _exp(-omega * elapsed)
        let c = v + omega * x
        value = target + CGFloat((x + c * elapsed) * envelope)
        velocity = CGFloat((v - omega * c * elapsed) * envelope)
    }

    /// Close enough to stop: under a third of a point and hardly moving.
    package var isSettled: Bool { abs(value - target) < 0.35 && abs(velocity) < 12 }
}

/// UIScrollView's rubber band: how far the content follows a finger `travel` past an edge, in a
/// view `length` long.
package func _rubberBand(_ travel: CGFloat, length: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
    guard travel != 0, length > 0 else { return 0 }
    let x = abs(travel)
    let moved = (1 - 1 / (x * constant / length + 1)) * length
    return travel < 0 ? -moved : moved
}

/// The travel that gives a rubber-banded displacement (`_rubberBand`'s inverse).
package func _rubberTravel(_ moved: CGFloat, length: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
    guard moved != 0, length > 0 else { return 0 }
    let x = min(abs(moved), length * 0.98)
    let travel = (1 / (1 - x / length) - 1) * length / constant
    return moved < 0 ? -travel : travel
}

/// Where an iOS sheet's card (or a cover) is and what moves it. Heights are measured from the
/// window's bottom edge to the card's top.
package struct SheetCard {
    /// The heights the card can rest at, ascending, with their detents.
    package var stops: [(detent: PresentationDetent, height: CGFloat)] = []
    package var detent: PresentationDetent = .large
    package var spring: MotionSpring?
    /// The height under a finger dragging the card (before the rubber band past its limits).
    package var drag: CGFloat?
    /// The runtime's animation clock at the last step; nil until the first frame of a movement,
    /// so the time the content took to build does not count.
    package var lastClock: Double?
    package var hasAppeared = false
    package var isLeaving = false
    /// With reduced motion the card fades in place instead of sliding.
    package var fades = false
    package var lastSelected: PresentationDetent?
    package var window: CGSize = .zero
    package var subscribed = false
    /// On its way in or out the card slides as it is from this height down, rather than
    /// shrinking through its smaller detents.
    package var floor: CGFloat?
    package var isPaintingPop = false
}

extension PresentationNode {
    /// Where the large detent's card starts: under the device's safe area; on a page without one
    /// (a phone's browser, whose own bars cover it) a sliver below the window's top.
    package func sheetTopInset(_ m: PlatformMetricsTable) -> CGFloat {
        m.barsUseDeviceSafeArea ? max(10, runtime.safeAreaInsets.top) : m.sheetTopInset
    }

    /// An iOS sheet or cover: it moves (macOS sheets and the other kinds do not).
    package var isCard: Bool { kind == .sheet && environment.platformProfile.metrics.sheetsFillWindow }
    /// Whether a frame that only scrolls or repaints can keep the presentation where it is.
    package var keepsPlace: Bool { isCard || kind == .alert || kind == .dialog }
    /// Whether the card is drawn from another place than it was laid out at.
    package var isInMotion: Bool { card.spring != nil || card.drag != nil }

    // MARK: Popping (alerts, dialogs, menus)

    /// Whether it grows out of its source as it appears, on an iPhone.
    private var pops: Bool {
        environment.platformProfile.metrics.barsUseDeviceSafeArea && (kind == .alert || kind == .dialog || kind.isMenu)
    }
    /// How present it is while it pops in or out, 0 to 1; nil at rest.
    package var popPresence: Double? {
        guard !isCard, !card.isPaintingPop, let spring = card.spring else { return nil }
        return min(1, max(0, Double(spring.value) / 1000))
    }
    /// Where it grows from without an arrow: its own centre, a menu the edge at its source.
    package var popSource: CGPoint {
        guard kind != .alert, let anchor else { return CGPoint(x: panel.midX, y: panel.midY) }
        let source = runtime.windowFrame(of: anchor)
        return CGPoint(x: min(max(source.midX, panel.minX), panel.maxX), y: min(max(source.midY, panel.minY), panel.maxY))
    }
    /// The first layout sets it off.
    package func beginPop() {
        guard !card.hasAppeared else { return }
        card.hasAppeared = true
        guard pops, runtime.animatesMotion else { return }
        card.spring = MotionSpring(value: 0, target: 1000, response: environment.platformProfile.metrics.presentationPopOpenResponse)
        startMoving()
    }

    private var smallestStop: CGFloat { options.fullScreen ? card.window.height : card.stops.first?.height ?? card.window.height }
    private var largestStop: CGFloat { options.fullScreen ? card.window.height : card.stops.last?.height ?? card.window.height }

    /// The height the card rests at.
    package var restingHeight: CGFloat {
        if options.fullScreen { return card.window.height }
        return card.stops.first(where: { $0.detent == card.detent })?.height ?? largestStop
    }

    /// The card's height now: under the finger (resisting past its limits), on its spring, or at rest.
    package var cardHeight: CGFloat {
        if let drag = card.drag {
            if drag > largestStop { return largestStop + _rubberBand(drag - largestStop, length: card.window.height) * 0.35 }
            if drag < smallestStop, options.interactiveDismissDisabled {
                return smallestStop - _rubberBand(smallestStop - drag, length: card.window.height) * 0.5
            }
            return max(0, drag)
        }
        if card.fades { return restingHeight }
        return card.spring?.value ?? restingHeight
    }

    /// How present the card is, 0 off the screen to 1: the dimming behind follows it.
    package var cardPresence: Double {
        if card.fades, let spring = card.spring { return min(1, max(0, Double(spring.value))) }
        return min(1, max(0, Double(cardHeight / max(1, slidingHeight))))
    }

    /// The height under which the card slides off whole.
    private var slidingHeight: CGFloat { max(smallestStop, card.floor ?? 0) }

    /// Whether the view behind takes the touches now (`presentationBackgroundInteraction`).
    package var letsBackgroundThrough: Bool {
        guard isCard, !options.fullScreen else { return false }
        switch options.backgroundInteraction {
        case .automatic, .disabled: return false
        case .enabled: return true
        case .enabledUpThrough(let detent):
            guard let limit = card.stops.first(where: { $0.detent == detent })?.height else { return false }
            return restingHeight <= limit + 0.5
        }
    }

    /// The dimming's strength for a card `height` tall: none while the view behind is interactive.
    package var dimStrength: Double {
        switch options.backgroundInteraction {
        case .automatic, .disabled: return cardPresence
        case .enabled: return 0
        case .enabledUpThrough(let detent):
            guard let limit = card.stops.first(where: { $0.detent == detent })?.height else { return cardPresence }
            guard largestStop > limit else { return 0 }
            return min(1, max(0, Double((cardHeight - limit) / (largestStop - limit))))
        }
    }

    // MARK: Geometry

    /// The card as laid out for a height, and what draws it elsewhere: its content's scale and
    /// how far below its place it is (on its way in or out).
    package struct CardGeometry: Equatable {
        package var card: CGRect
        package var scale: CGFloat
        package var shift: CGFloat
        /// 0 for a card floating off the window's edges, 1 for the full-width one.
        package var spread: CGFloat
    }

    package func geometry(height: CGFloat) -> CardGeometry {
        let window = card.window
        if options.fullScreen {
            return CardGeometry(card: CGRect(origin: .zero, size: window), scale: 1, shift: window.height - height, spread: 1)
        }
        let m = environment.platformProfile.metrics
        let large = window.height - sheetTopInset(m)
        // The card never gets smaller than its smallest detent (it slides off as it is) nor
        // larger than its largest (it is lifted a little).
        let body = min(max(height, slidingHeight), largestStop)
        let shift = body - height
        let floating = card.stops.last(where: { $0.height < large - 0.5 })?.height
        let spread = floating.map { large > $0 ? min(1, max(0, (body - $0) / (large - $0))) : 1 } ?? 1
        let side = m.sheetMediumSideInset * (1 - spread), bottom = m.sheetMediumBottomInset * (1 - spread)
        let card = CGRect(x: side, y: window.height - body, width: window.width - 2 * side, height: max(1, body - bottom))
        return CardGeometry(card: card, scale: m.sheetScalesFloatingContent ? card.width / max(1, window.width) : 1, shift: shift, spread: spread)
    }

    /// Where the card is drawn now.
    package var drawnGeometry: CardGeometry { geometry(height: cardHeight) }

    /// A window point in the space the content was laid out in.
    package func layoutPoint(_ point: CGPoint) -> CGPoint {
        guard isCard else { return point }
        let g = drawnGeometry
        guard g.shift != 0 || g.scale != 1 || g.card.origin != panel.origin else { return point }
        return CGPoint(x: panel.minX + (point.x - g.card.minX) / g.scale, y: panel.minY + (point.y - g.card.minY - g.shift) / g.scale)
    }

    /// A frame of the content where the card shows it at rest, in window coordinates.
    package func windowRect(_ rect: CGRect) -> CGRect {
        guard isCard else { return rect }
        let g = geometry(height: restingHeight)
        guard g.scale != 1 else { return rect }
        return CGRect(x: g.card.minX + (rect.minX - panel.minX) * g.scale, y: g.card.minY + (rect.minY - panel.minY) * g.scale,
                      width: rect.width * g.scale, height: rect.height * g.scale)
    }

    /// Where the card is on screen, for hit testing.
    package var drawnPanel: CGRect {
        guard isCard else { return panel }
        let g = drawnGeometry
        return g.card.offsetBy(dx: 0, dy: g.shift)
    }

    // MARK: Detents

    /// Works out the heights for the window, the detent the card rests at (the bound selection,
    /// else the one it had, else the smallest) and moves the card when that changed.
    package func updateStops(window: CGSize, heights: [(detent: PresentationDetent, height: CGFloat)]) {
        let changedWindow = card.window != window
        let from = card.hasAppeared ? cardHeight : 0
        card.window = window
        card.stops = heights
        let before = card.detent
        if let selected = options.selectedDetent, selected != card.lastSelected {
            card.lastSelected = selected
            if heights.contains(where: { $0.detent == selected }) { card.detent = selected }
        } else if !card.hasAppeared || !heights.contains(where: { $0.detent == card.detent }) {
            card.detent = heights.first?.detent ?? .large
        }
        if !card.hasAppeared {
            card.hasAppeared = true
            card.floor = restingHeight
            guard runtime.animatesMotion else { card.floor = nil; return }
            if runtime.hostReducesMotion {
                card.fades = true
                card.spring = MotionSpring(value: 0, target: 1, response: 0.2)
            } else {
                let m = environment.platformProfile.metrics
                card.spring = MotionSpring(value: 0, target: restingHeight, response: options.fullScreen ? m.coverOpenResponse : m.sheetOpenResponse)
            }
            startMoving()
        } else if card.drag == nil, !card.isLeaving, !card.fades {
            if var spring = card.spring {
                spring.target = restingHeight
                card.spring = spring
            } else if card.detent != before, !changedWindow {
                move(to: restingHeight, from: from)
            }
        }
    }

    // MARK: Movement

    private func startMoving() {
        card.lastClock = nil
        guard !card.subscribed else { return }
        card.subscribed = true
        runtime.paintAnimations += 1
        runtime.subscribeFrames(self)
    }

    package func stopMoving() {
        card.spring = nil
        guard card.subscribed else { return }
        card.subscribed = false
        runtime.paintAnimations -= 1
        runtime.unsubscribeFrames(self)
    }

    /// Carries the card to `target`, keeping the velocity it has.
    private func move(to target: CGFloat, from: CGFloat? = nil, velocity: CGFloat? = nil, response: Double? = nil) {
        guard runtime.animatesMotion else { cardDidMove(); return }
        let m = environment.platformProfile.metrics
        let start = from ?? cardHeight
        card.spring = MotionSpring(value: start, velocity: velocity ?? card.spring?.velocity ?? 0, target: target, response: response ?? m.sheetOpenResponse)
        card.drag = nil
        card.floor = nil
        startMoving()
        runtime.requestRepaint()
    }

    /// The card's height changed: between detents its content is laid out again, elsewhere the
    /// frame only repaints.
    private func cardDidMove() {
        let g = drawnGeometry
        if !options.fullScreen, g.card != panel {
            runtime.requestPresentationLayout()
        } else {
            runtime.requestRepaint()
        }
    }

    package func frameDidAdvance() {
        guard var spring = card.spring else { stopMoving(); return }
        let now = runtime.animationClock
        let elapsed = card.lastClock.map { now - $0 } ?? 1.0 / 60
        card.lastClock = now
        spring.advance(by: max(0, elapsed))
        if !isCard {
            card.spring = spring
            if card.isLeaving ? spring.value < 15 : abs(spring.value - spring.target) < 2 {
                stopMoving()
                if card.isLeaving { finishLeaving() }
            }
            runtime.requestRepaint()
            return
        }
        if spring.isSettled || (card.isLeaving && spring.value <= (card.fades ? 0.01 : 0.5)) {
            stopMoving()
            card.fades = false
            if !card.isLeaving { card.floor = nil }
            if card.isLeaving { finishLeaving() } else { cardDidMove() }
            return
        }
        card.spring = spring
        cardDidMove()
    }

    /// Slides the card off (a dismissal); false when it cannot (it never appeared, or nothing
    /// animates) and should simply go.
    package func beginLeaving() -> Bool {
        guard isCard || pops, runtime.animatesMotion, card.hasAppeared, !card.isLeaving else { return false }
        guard isCard else {
            card.isLeaving = true
            card.spring = MotionSpring(value: card.spring?.value ?? 1000, velocity: card.spring?.velocity ?? 0, target: 0, response: environment.platformProfile.metrics.presentationPopCloseResponse)
            startMoving()
            runtime.requestRepaint()
            return true
        }
        let m = environment.platformProfile.metrics
        let height = cardHeight, velocity = card.spring?.velocity ?? 0
        card.floor = max(slidingHeight, min(height, largestStop))
        card.isLeaving = true
        card.drag = nil
        if runtime.hostReducesMotion {
            card.fades = true
            card.spring = MotionSpring(value: 1, target: 0, response: 0.2)
        } else {
            card.spring = MotionSpring(value: height, velocity: velocity, target: options.fullScreen ? 0 : -8, response: options.fullScreen ? m.coverCloseResponse : m.sheetCloseResponse)
        }
        startMoving()
        runtime.requestRepaint()
        return true
    }

    // MARK: Dragging

    package var canDrag: Bool { isCard && !options.fullScreen && !card.isLeaving && card.hasAppeared }
    /// Whether a taller detent is left above the one the card rests at.
    package var canGrow: Bool { restingHeight < largestStop - 0.5 }
    package var isAtLargest: Bool { cardHeight >= largestStop - 0.5 }

    /// The finger took the card, moving or not.
    package func beginCardDrag() {
        let height = cardHeight
        if card.fades { card.fades = false }
        stopMoving()
        card.floor = nil
        card.drag = height
    }

    /// The finger moved up by `distance` (down when negative). With `stopsAtLargest` the card
    /// takes no more than what brings it to its largest detent; returns what is left.
    package func dragCard(by distance: CGFloat, stopsAtLargest: Bool) -> CGFloat {
        guard let height = card.drag else { return distance }
        var next = height + distance
        var remaining: CGFloat = 0
        if stopsAtLargest, next > largestStop { remaining = next - largestStop; next = largestStop }
        card.drag = next
        cardDidMove()
        return remaining
    }

    /// The finger lifted at `velocity` (points per second, upwards positive): the card goes on to
    /// the detent it was heading for, or off the screen.
    package func endCardDrag(velocity: CGFloat) {
        guard card.drag != nil else { return }
        let height = cardHeight
        let projected = height + velocity * 0.18
        card.drag = nil
        if !options.interactiveDismissDisabled, projected < smallestStop * 0.55 || (velocity < -900 && height <= smallestStop + 1) {
            card.spring = MotionSpring(value: height, velocity: velocity, target: 0, response: 0.4)
            dismiss()
            return
        }
        let stop = card.stops.min { abs($0.height - projected) < abs($1.height - projected) }
        if let stop { select(stop.detent) }
        move(to: restingHeight, from: height, velocity: velocity)
    }

    /// Rests at `detent`, telling the bound selection.
    private func select(_ detent: PresentationDetent) {
        guard detent != card.detent else { return }
        card.detent = detent
        if let selectDetent = options.selectDetent {
            card.lastSelected = detent
            selectDetent(detent)
        }
    }

    /// The grabber was tapped: the next detent, back to the first after the last.
    package func cycleDetent() {
        guard card.stops.count > 1, let index = card.stops.firstIndex(where: { $0.detent == card.detent }) else { return }
        let from = cardHeight
        select(card.stops[(index + 1) % card.stops.count].detent)
        move(to: restingHeight, from: from)
    }
}

extension PresentationNode: _FrameSubscriber {}

/// What is outside a card or a dialog: a press that begins and ends there dismisses it (iOS).
@MainActor
package final class PresentationOutsideNode: ViewNode, _Interactive {
    package enum Action { case dismiss, grabber }
    private weak var owner: PresentationNode?
    private let action: Action

    package init(presentation: PresentationNode, action: Action) {
        self.owner = presentation
        self.action = action
        super.init(parent: presentation.runtime.root, runtime: presentation.runtime, environment: presentation.environment)
    }

    override package var frame: CGRect {
        get { CGRect(origin: .zero, size: runtime.layoutSize) }
        set {}
    }

    package func pressBegan() {}
    package func pressEnded(inside: Bool) {
        guard inside, let owner else { return }
        switch action {
        case .dismiss: if !owner.options.interactiveDismissDisabled { owner.dismiss() }
        case .grabber: owner.cycleDetent()
        }
    }
    package var semantics: SemanticsNode {
        SemanticsNode(role: .button, label: "", frame: frame, identifier: ObjectIdentifier(self).hashValue)
    }
    override package var nodeDescription: String { "PresentationOutside" }
}
