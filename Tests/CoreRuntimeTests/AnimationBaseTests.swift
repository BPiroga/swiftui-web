// Animation.base: an animation made from a custom one hands it back; a built-in one runs its
// own timing as a custom animation.
import Testing
import SwiftUI
import SwiftUIWebCore

private struct Halfway: CustomAnimation {
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time < 1 ? value.scaled(by: 0.5) : nil
    }
}

@Suite @MainActor struct AnimationBaseTests {
    @Test func aCustomAnimationIsItsOwnBase() {
        let base = Animation(Halfway()).base
        #expect(base is Halfway)
    }

    @Test func aBuiltInAnimationRunsItsTimingAsItsBase() {
        let base = Animation.linear(duration: 2).base
        var context = AnimationContext<Double>()
        #expect(base.animate(value: 10.0, time: 1, context: &context) == 5)
        #expect(base.animate(value: 10.0, time: 3, context: &context) == nil)
    }
}
