// The Transition protocol (iOS 17): built-in transition types paint as their AnyTransition, their
// bodies style the view per phase, and an app's own transition compiles, applies its body through
// apply(content:phase:) and enters as the identity transition with its animation.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TransitionProtocolTests {
    @Observable final class Model: @unchecked Sendable {
        var show = true
    }

    static let red = "#FF383C"

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }

    struct HalfFade: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content.opacity(phase.isIdentity ? 1 : 0.5)
        }
    }

    struct Sliding<T: Transition>: View {
        let model: Model
        let transition: T
        var body: some View {
            VStack(spacing: 0) {
                Color.blue.frame(width: 40, height: 16)
                if model.show { Color.red.frame(width: 40, height: 40).transition(transition) }
            }
        }
    }

    struct SlidingAny: View {
        let model: Model
        var body: some View {
            VStack(spacing: 0) {
                Color.blue.frame(width: 40, height: 16)
                if model.show { Color.red.frame(width: 40, height: 40).transition(AnyTransition.move(edge: .leading)) }
            }
        }
    }

    @Test func phases() {
        #expect(TransitionPhase.willAppear.value == -1 && TransitionPhase.identity.value == 0 && TransitionPhase.didDisappear.value == 1)
        #expect(TransitionPhase.identity.isIdentity && !TransitionPhase.willAppear.isIdentity)
        #expect(!OpacityTransition.properties.hasMotion && MoveTransition.properties.hasMotion && HalfFade.properties.hasMotion)
        #expect(TransitionProperties(hasMotion: false).hasMotion == false)
    }

    // A built-in transition type moves the view as its AnyTransition does, frame for frame.
    @Test func builtInTypesPaintAsTheirAnyTransition() {
        let typed = Model(), erased = Model()
        let t = runtime(Sliding(model: typed, transition: MoveTransition(edge: .leading)))
        let a = runtime(SlidingAny(model: erased))
        withAnimation(.linear(duration: 1)) { typed.show = false; erased.show = false }
        t.layout(in: CGSize(width: 320, height: 200))
        a.layout(in: CGSize(width: 320, height: 200))
        t.advanceAnimations(elapsed: 0.5)
        a.advanceAnimations(elapsed: 0.5)
        let painted = commands(t)
        #expect(painted.contains("fillRect(120, 98, 40, 40) \(Self.red)"))
        #expect(painted == commands(a))
    }

    @Test func erasure() {
        #expect(AnyTransition(OpacityTransition()).effects(insertion: true).fades)
        #expect(AnyTransition(MoveTransition(edge: .trailing)).effects(insertion: false).fraction == CGSize(width: 1, height: 0))
        #expect(AnyTransition(ScaleTransition(0.5, anchor: .top)).effects(insertion: true).scale == 0.5)
        #expect(AnyTransition(PushTransition(edge: .top)).effects(insertion: false).fraction == CGSize(width: 0, height: 1))
        #expect(AnyTransition(SlideTransition()).effects(insertion: true).fraction == CGSize(width: -1, height: 0))
        #expect(AnyTransition(OffsetTransition(CGSize(width: 3, height: 4))).effects(insertion: true).points == CGSize(width: 3, height: 4))
        #expect(AnyTransition(IdentityTransition()).effects(insertion: true).isIdentity)
        #expect(AnyTransition(SymbolEffectTransition.symbolEffect).effects(insertion: true).symbols)
        let drawn = AnyTransition(SymbolEffectTransition(effect: DrawOnSymbolEffect(), options: .speed(0.25))).effects(insertion: true)
        #expect(drawn.symbols && drawn.symbolStyle.draws && drawn.symbolStyle.speed == 0.25)
        #expect(!AnyTransition(SymbolEffectTransition.symbolEffect).effects(insertion: false).symbolStyle.draws)
        // An app's own transition is the identity here; combined with a built-in, it keeps the
        // built-in's effects and the animation it was given.
        #expect(AnyTransition(HalfFade()).effects(insertion: true).isIdentity)
        let combined = AnyTransition(HalfFade().animation(.linear(duration: 2)).combined(with: .opacity))
        #expect(combined.effects(insertion: false).fades)
        #expect(combined.animation != nil)
        // The static members name the types.
        let push: PushTransition = .push(from: .bottom)
        let blur: BlurReplaceTransition = .blurReplace(.upUp)
        let scale: ScaleTransition = .scale
        #expect(push.edge == .bottom && blur.configuration == .upUp && scale.scale == 0)
    }

    // A transition's body styles the view for the phase it is handed.
    @Test func bodiesApplyThePhase() {
        let square = Color.red.frame(width: 40, height: 40)
        let custom = commands(runtime(HalfFade().apply(content: square, phase: .willAppear)))
        #expect(custom.contains("beginGroup(opacity: 0.5)"))
        #expect(!commands(runtime(HalfFade().apply(content: square, phase: .identity))).contains("beginGroup(opacity: 0.5)"))
        // Moving out towards the leading edge: drawn in its place, shifted a view's width to the left.
        let moved = commands(runtime(MoveTransition(edge: .leading).apply(content: square, phase: .didDisappear)))
        #expect(moved == ["save", "concat(1, 0, 0, 1, -40, 0)", "fillRect(140, 80, 40, 40) \(Self.red)", "restore"])
        let inPlace = commands(runtime(MoveTransition(edge: .leading).apply(content: square, phase: .identity)))
        #expect(inPlace.contains("fillRect(140, 80, 40, 40) \(Self.red)"))
        #expect(commands(runtime(OpacityTransition().apply(content: square, phase: .willAppear))) != inPlace)
    }

    // An app's own transition can be attached and leaves the view on screen as it is.
    @Test func customTransitionAttaches() {
        let model = Model()
        let r = runtime(Sliding(model: model, transition: HalfFade()))
        #expect(commands(r).contains("fillRect(140, 88, 40, 40) \(Self.red)"))
    }
}
#endif
