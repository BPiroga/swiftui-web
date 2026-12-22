// uk-layers (Layers/CAAnimation.swift, LayerPainting.swift): a shape layer's stroke window,
// line width and colours animate, explicitly and implicitly (the progress-ring pattern); the
// fill keeps the whole path while the stroke is trimmed; CASpringAnimation's spring terms.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct ShapeLayerAnimationTests {
    private func setUp() -> (UIKitScene, UIView) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let box = UIView(frame: CGRect(x: 20, y: 20, width: 120, height: 120))
        window.addSubview(box)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 200, height: 200))
        return (scene, box)
    }

    private func line() -> CAShapeLayer {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 10))
        path.addLine(to: CGPoint(x: 100, y: 10))
        let shape = CAShapeLayer()
        shape.frame = CGRect(x: 0, y: 0, width: 100, height: 20)
        shape.path = path.cgPath
        shape.fillColor = nil
        shape.strokeColor = UIColor.red.cgColor
        shape.lineWidth = 2
        return shape
    }

    private func strokes(_ scene: UIKitScene) -> [CGRect] {
        scene.render(scale: 2, background: false).commands.compactMap {
            if case .strokePath(let path, _, _) = $0 { return path.boundingRect }
            return nil
        }
    }

    private func fills(_ scene: UIKitScene) -> [CGRect] {
        scene.render(scale: 2, background: false).commands.compactMap {
            if case .fillPath(let path, _, _) = $0 { return path.boundingRect }
            return nil
        }
    }

    private func strokeEnd(_ shape: CAShapeLayer) -> Double {
        shape.presented(.strokeEnd, model: .scalar(Double(shape.strokeEnd))).scalar
    }

    @Test func strokeEndAnimatesLikeAProgressRing() {
        let (scene, box) = setUp()
        let shape = line()
        box.layer.addSublayer(shape)
        _ = scene.render(scale: 2)
        let grow = CABasicAnimation(keyPath: "strokeEnd")
        grow.fromValue = 0
        grow.toValue = 1
        grow.duration = 1
        grow.timingFunction = CAMediaTimingFunction(name: .linear)
        shape.add(grow, forKey: "grow")
        #expect(shape.animation(forKey: "grow") != nil)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(strokeEnd(shape) - 0.5) < 0.01)
        // Half the line is stroked.
        #expect(abs((strokes(scene).last?.width ?? 0) - 50) < 0.5)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(strokeEnd(shape) == 1)
        #expect(abs((strokes(scene).last?.width ?? 0) - 100) < 0.5)
    }

    @Test func colourAndWidthAnimate() {
        let (scene, box) = setUp()
        let shape = line()
        box.layer.addSublayer(shape)
        _ = scene.render(scale: 2)
        let widen = CABasicAnimation(keyPath: "lineWidth")
        widen.fromValue = 2
        widen.toValue = 10
        widen.duration = 1
        widen.timingFunction = CAMediaTimingFunction(name: .linear)
        shape.add(widen, forKey: "widen")
        let tint = CABasicAnimation(keyPath: "strokeColor")
        tint.fromValue = UIColor.red.cgColor
        tint.toValue = UIColor.blue.cgColor
        tint.duration = 1
        tint.timingFunction = CAMediaTimingFunction(name: .linear)
        shape.add(tint, forKey: "tint")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(shape.presented(.lineWidth, model: .scalar(2)).scalar - 6) < 0.01)
        let color = shape.presented(.strokeColor, model: .color(nil)).color
        #expect(color.map { $0.red > 0.2 && $0.blue > 0.2 } == true)
    }

    @Test func theFillKeepsTheWholePath() {
        let (scene, box) = setUp()
        let shape = CAShapeLayer()
        shape.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 40, height: 40)).cgPath
        shape.fillColor = UIColor.green.cgColor
        shape.strokeColor = UIColor.black.cgColor
        shape.strokeEnd = 0.25   // the top edge only
        box.layer.addSublayer(shape)
        let filled = fills(scene).last
        #expect(abs((filled?.height ?? 0) - 40) < 0.5)
        let stroked = strokes(scene).last
        #expect(abs((stroked?.width ?? 0) - 40) < 0.5)
        #expect((stroked?.height ?? 40) < 0.5)
    }

    @Test func standaloneChangesAnimateImplicitly() {
        let (scene, box) = setUp()
        let shape = line()
        box.layer.addSublayer(shape)
        _ = scene.render(scale: 2)   // the first commit: values set before it show at once
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.4)
        shape.strokeEnd = 0
        CATransaction.commit()
        #expect(shape.strokeEnd == 0)
        #expect(scene.isAnimating)
        _ = scene.advanceFrame(elapsed: 0.2)
        let mid = strokeEnd(shape)
        #expect(mid > 0.05 && mid < 0.95)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(!scene.isAnimating)
        #expect(strokeEnd(shape) == 0)
        // Disabled actions apply at once.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.strokeEnd = 1
        CATransaction.commit()
        #expect(!scene.isAnimating)
    }

    @Test func springAnimationsSettle() {
        let defaults = CASpringAnimation(keyPath: "position.x")
        #expect(abs(defaults.settlingDuration - 1.3816) < 0.01)   // ζ = 0.5, ω = 10
        #expect(abs(defaults.bounce - 0.5) < 0.001)
        let perceptual = CASpringAnimation(perceptualDuration: 1, bounce: 0)
        #expect(abs(perceptual.perceptualDuration - 1) < 0.001)
        #expect(abs(perceptual.bounce) < 0.001)
        #expect(abs(perceptual.duration - perceptual.settlingDuration) < 0.0001)

        let (scene, box) = setUp()
        let spring = CASpringAnimation(keyPath: "position.x")
        spring.fromValue = 80
        spring.toValue = 180
        spring.duration = spring.settlingDuration
        box.layer.add(spring, forKey: "spring")
        _ = scene.advanceFrame(elapsed: spring.duration * 0.3)
        let x = box.layer.presented(.position, model: .point(box.layer.position)).point.x
        #expect(x > 100)   // underdamped: well on its way, maybe past the target
        _ = scene.advanceFrame(elapsed: spring.duration)
        #expect(box.layer.animation(forKey: "spring") == nil)   // removed on completion
    }
}
