// Spring's motion maths, the Animation forms built on it, UnitCurve's inverse and slope,
// logicallyComplete(after:), the keyframe builders' partial blocks and the transaction's
// velocity flags.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Observable private final class BarModel {
    var wide = false
}

private struct Bar: View {
    let model: BarModel
    var body: some View { Color.red.frame(width: model.wide ? 100 : 50, height: 20) }
}

@Suite @MainActor struct SpringTests {
    private func close(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance * max(1, abs(b)) }

    @Test func durationAndBounceGiveTheDocumentedPhysics() {
        let spring = Spring(duration: 0.5, bounce: 0)
        #expect(spring.response == 0.5 && spring.dampingRatio == 1 && spring.mass == 1)
        // stiffness = (2π / response)² · mass; damping = 4π · ratio · mass / response.
        #expect(close(spring.stiffness, 16 * Double.pi * Double.pi))
        #expect(close(spring.damping, 8 * Double.pi))
        let bouncy = Spring(duration: 1, bounce: 0.3)
        #expect(close(bouncy.dampingRatio, 0.7))
        #expect(close(Spring(response: 0.4, dampingRatio: 0.6).bounce, 0.4))
        // An overdamped ratio is a negative bounce, and back.
        #expect(close(Spring(response: 1, dampingRatio: 2).bounce, -0.5))
        #expect(close(Spring(duration: 1, bounce: -0.5).dampingRatio, 2))
    }

    @Test func massStiffnessAndDampingRoundTrip() {
        let spring = Spring(mass: 2, stiffness: 100, damping: 10)
        #expect(close(spring.mass, 2) && close(spring.stiffness, 100) && close(spring.damping, 10))
        // Overdamping is held at critical unless allowed.
        #expect(close(Spring(stiffness: 100, damping: 100).dampingRatio, 1))
        let over = Spring(stiffness: 100, damping: 100, allowOverDamping: true)
        #expect(close(over.dampingRatio, 5) && over.bounce < 0 && close(over.damping, 100))
    }

    @Test func motionFollowsTheEquationOfMotion() {
        // m·x'' = force, for an under, a critically and an over damped spring.
        for spring in [Spring(duration: 0.6, bounce: 0.4), Spring(duration: 0.6, bounce: 0),
                       Spring(mass: 1.5, stiffness: 80, damping: 60, allowOverDamping: true)] {
            let target = 3.0, v0 = -2.0, h = 1e-5
            #expect(spring.value(target: target, initialVelocity: v0, time: 0) == 0)
            #expect(close(spring.velocity(target: target, initialVelocity: v0, time: 0), v0))
            for t in [0.05, 0.2, 0.45] {
                let x = spring.value(target: target, initialVelocity: v0, time: t)
                let v = spring.velocity(target: target, initialVelocity: v0, time: t)
                let slope = (spring.value(target: target, initialVelocity: v0, time: t + h) - spring.value(target: target, initialVelocity: v0, time: t - h)) / (2 * h)
                #expect(close(slope, v, 1e-4))
                let acceleration = (spring.velocity(target: target, initialVelocity: v0, time: t + h) - spring.velocity(target: target, initialVelocity: v0, time: t - h)) / (2 * h)
                #expect(close(spring.force(target: target, position: x, velocity: v), spring.mass * acceleration, 1e-3))
            }
            #expect(close(spring.value(target: target, initialVelocity: v0, time: 30), target, 1e-6))
        }
    }

    @Test func updateStepsAlongTheSameMotion() {
        let spring = Spring(duration: 0.5, bounce: 0.25)
        var value = 0.0, velocity = 1.0
        for _ in 0..<12 { spring.update(value: &value, velocity: &velocity, target: 5, deltaTime: 0.025) }
        #expect(close(value, spring.value(target: 5.0, initialVelocity: 1.0, time: 0.3)))
        #expect(close(velocity, spring.velocity(target: 5.0, initialVelocity: 1.0, time: 0.3)))
    }

    @Test func fromAndToValuesOffsetTheMotion() {
        let spring = Spring.bouncy
        for t in [0.1, 0.3] {
            #expect(close(spring.value(fromValue: 10.0, toValue: 20.0, initialVelocity: 0.0, time: t), 10 + spring.value(target: 10.0, time: t)))
            #expect(close(spring.velocity(fromValue: 10.0, toValue: 20.0, initialVelocity: 0.0, time: t), spring.velocity(target: 10.0, time: t)))
        }
        #expect(close(spring.force(fromValue: 0.0, toValue: 1.0, position: 0.5, velocity: 0.0), spring.stiffness * 0.5))
    }

    @Test func settlingDurationsAgree() {
        // A spring made to settle in a second settles in a second.
        let spring = Spring(settlingDuration: 1, dampingRatio: 0.7)
        #expect(close(spring.dampingRatio, 0.7))
        #expect(close(spring.settlingDuration(target: 1.0, epsilon: 0.001), 1, 1e-3))
        // Distance does not matter (epsilon is a fraction of it); a looser epsilon settles sooner.
        #expect(close(spring.settlingDuration(target: 40.0, epsilon: 0.001), 1, 1e-3))
        #expect(spring.settlingDuration(target: 1.0, epsilon: 0.05) < 1)
        #expect(spring.settlingDuration(fromValue: 2.0, toValue: 2.0, initialVelocity: 0.0, epsilon: 0.001) == 0)
        // The amplitude really is within epsilon from then on.
        let end = spring.settlingDuration(target: 1.0, epsilon: 0.001)
        for t in stride(from: end, through: end + 2, by: 0.01) {
            #expect(abs(1 - spring.value(target: 1.0, time: t)) <= 0.001 + 1e-9)
        }
    }

    @Test func animationsFromSpringsMatchTheirCurves() {
        let spring = Spring(duration: 0.5, bounce: 0.2)
        let direct = Animation.spring(duration: 0.5, bounce: 0.2), viaSpring = Animation.spring(spring)
        for t in [0.05, 0.2, 0.4] {
            #expect(close(viaSpring.value(at: t), direct.value(at: t), 1e-9))
            #expect(close(viaSpring.value(at: t), spring.value(target: 1.0, time: t), 1e-9))
        }
        #expect(close(Animation.interpolatingSpring(spring, initialVelocity: 3).value(at: 0.1), spring.value(target: 1.0, initialVelocity: 3.0, time: 0.1), 1e-9))
        #expect(Animation.interpolatingSpring.value(at: 0.2) == Animation.interpolatingSpring(duration: 0.5, bounce: 0).value(at: 0.2))
        // The duration form of interactiveSpring is the default, as with spring().
        #expect(Animation.interactiveSpring() == Animation.interactiveSpring(duration: 0.15, extraBounce: 0, blendDuration: 0.25))
        #expect(Animation.timingCurve(.easeIn, duration: 2) == Animation.easeIn(duration: 2))
        #expect(Animation.timingCurve(.linear, duration: 2) == Animation.linear(duration: 2))
    }

    @Test func unitCurvesInvertAndHaveASlope() {
        for curve in [UnitCurve.easeIn, .easeInOut, .circularEaseOut, .bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.6), endControlPoint: UnitPoint(x: 0.7, y: 0.9))] {
            for x in [0.1, 0.4, 0.8] {
                #expect(close(curve.inverse.value(at: curve.value(at: x)), x, 1e-4))
                // A wide step: value(at:) solves for the curve parameter to about 1e-7.
                let h = 1e-3
                #expect(close(curve.velocity(at: x), (curve.value(at: x + h) - curve.value(at: x - h)) / (2 * h), 1e-3))
            }
        }
        #expect(UnitCurve.linear.inverse == .linear && UnitCurve.linear.velocity(at: 0.3) == 1)
    }

    @Test func logicallyCompleteAfterRunsCompletionsEarly() {
        let model = BarModel()
        let runtime = Runtime()
        runtime.mount(Bar(model: model))
        runtime.layout(in: CGSize(width: 300, height: 200))
        var completed = 0
        withAnimation(.linear(duration: 1).logicallyComplete(after: 0.3)) { model.wide = true } completion: { completed += 1 }
        runtime.layout(in: CGSize(width: 300, height: 200))
        _ = runtime.advanceAnimations(elapsed: 0.2)
        #expect(completed == 0)
        _ = runtime.advanceAnimations(elapsed: 0.15)
        // Complete, though the bar is still on its way.
        #expect(completed == 1 && runtime.isAnimating)
        let animation = Animation.linear(duration: 1).logicallyComplete(after: 0.3)
        #expect(close(animation.value(at: 0.5), 0.5, 1e-9) && animation.logicalDuration < 0.35 && animation.duration >= 1)
        // A 20-second animation keeps all 20 seconds (#743): only its completion comes early.
        let long = Animation.linear(duration: 20).logicallyComplete(after: 1)
        let plain = Animation.linear(duration: 20)
        #expect(!long.isFinished(at: 12) && !plain.isFinished(at: 12))
        #expect(close(long.value(at: 12), 0.6, 1e-9))
        #expect(long.isFinished(at: 20) && close(long.logicalDuration, 1, 1e-9))
        // A delay and a slower speed stretch the end the same way the plain animation's is.
        let slow = Animation.easeIn(duration: 8).delay(2).speed(0.5).logicallyComplete(after: 3)
        #expect(!slow.isFinished(at: 17) && slow.isFinished(at: 18) && close(slow.logicalDuration, 3, 1e-9))
        // Completing after the animation ends is the same as completing at its end.
        #expect(close(Animation.linear(duration: 2).logicallyComplete(after: 5).logicalDuration, 2, 1e-9))
    }

    @Test func keyframeBlocksJoinPairwise() {
        let track = KeyframeTimeline(initialValue: 0.0) {
            KeyframeTrack {
                LinearKeyframe(1.0, duration: 1)
                LinearKeyframe(3.0, duration: 1)
                MoveKeyframe(5.0)
            }
        }
        #expect(close(track.value(time: 1.5), 2) && track.duration == 2)
        // Bare keyframes run one after another, as one track.
        let bare = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(1.0, duration: 1)
            LinearKeyframe(2.0, duration: 1)
            LinearKeyframe(4.0, duration: 2)
        }
        #expect(bare.duration == 4 && close(bare.value(time: 3), 3))
        #expect(KeyframesBuilder<Double>.buildBlock()._tracks.isEmpty)
    }

    @Test func transactionsCarryTheVelocityFlags() {
        var transaction = Transaction()
        #expect(!transaction.tracksVelocity && !transaction.scrollPositionUpdatePreservesVelocity)
        transaction.tracksVelocity = true
        transaction.scrollPositionUpdatePreservesVelocity = true
        #expect(transaction.tracksVelocity && transaction.scrollPositionUpdatePreservesVelocity)
    }

    @Test func animationsDescribeThemselves() {
        #expect(Animation.linear(duration: 2).delay(1).description == "linear(duration: 2.0).delay(1.0)")
        #expect(Animation.easeIn(duration: 1).repeatForever(autoreverses: false).debugDescription == "timingCurve(0.42, 0.0, 1.0, 1.0, duration: 1.0).repeatForever(autoreverses: false)")
        #expect(Animation.spring(response: 0.5, dampingFraction: 0.8).description == "spring(response: 0.5, dampingFraction: 0.8)")
    }
}
#endif
