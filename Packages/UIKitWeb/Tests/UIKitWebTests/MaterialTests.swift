// uk-materials (Views/UIVisualEffectView.swift, the substrate's backdropBlur): an effect view
// blurs what lies beneath and tints it, a vibrancy view is a transparent container, the
// rounded corners follow the layer, and the glass platters blur their ground.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct MaterialTests {
    private func render(_ build: (UIView) -> Void) -> [DisplayCommand] {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        build(root.view)
        scene.layout(in: CGSize(width: 320, height: 300))
        return scene.render(scale: 2, background: false).commands
    }

    @Test func effectViewsBlurAndTintTheirGround() {
        let effect = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        let label = UILabel()
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        let commands = render { root in
            let ground = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
            ground.backgroundColor = .systemBlue
            root.addSubview(ground)
            effect.frame = CGRect(x: 20, y: 40, width: 280, height: 60)
            effect.layer.cornerRadius = 12
            effect.clipsToBounds = true
            label.text = "Plain label"   // a recorded string (uikit/view/materials)
            label.sizeToFit()
            effect.contentView.addSubview(label)
            root.addSubview(effect)
        }
        #expect(effect.contentView.frame == CGRect(x: 0, y: 0, width: 280, height: 60) && label.superview === effect.contentView)
        // The ground, then the blur under the view's rounded path, its tint, then the content.
        let blurIndex = commands.firstIndex { if case .backdropBlur = $0 { return true } else { return false } }
        guard let blurIndex, case .backdropBlur(let path, let bounds, let radius, let saturation) = commands[blurIndex] else { Issue.record("no backdrop"); return }
        #expect(bounds == CGRect(x: 20, y: 40, width: 280, height: 60) && radius == 28 && saturation == 1 && path.elements.count > 5)
        guard case .fillPath(_, let tint, _) = commands[blurIndex + 1] else { Issue.record("no tint"); return }
        #expect(abs(tint.alpha - 0.78) < 0.001 && abs(tint.red * 255 - 245) < 0.5)
        let text = commands.lastIndex { if case .drawText = $0 { return true } else { return false } }
        #expect(text != nil && text! > blurIndex)
        let blueFill = commands.firstIndex { if case .fillRect(_, let c) = $0 { return c.blue > 0.9 && c.red < 0.1 } else { return false } }
        #expect(blueFill != nil && blueFill! < blurIndex)
    }

    @Test func stylesAndVibrancy() {
        #expect(UIBlurEffect(style: .systemUltraThinMaterial).look.sigma == 20 && UIBlurEffect(style: .dark).look.sigma == 16)
        #expect(UIBlurEffect(style: .regular).look.saturation == 1.6 && UIBlurEffect(style: .systemThickMaterial).look.saturation == 1)
        #expect(UIBlurEffect(style: .systemMaterialDark).look.light == UIBlurEffect(style: .systemMaterial).look.dark)
        let vibrancy = UIVibrancyEffect(blurEffect: UIBlurEffect(style: .systemMaterial), style: .label)
        let vibrant = UIVisualEffectView(effect: vibrancy)
        let commands = render { root in
            vibrant.frame = CGRect(x: 0, y: 0, width: 100, height: 40)
            root.addSubview(vibrant)
        }
        #expect(!commands.contains { if case .backdropBlur = $0 { return true } else { return false } })
        #expect(vibrancy.blurEffect.style == .systemMaterial && vibrancy.style == .label)
    }

    @Test func glassPlattersBlurTheirGround() {
        let commands = render { root in
            let tabs = UITabBar(frame: CGRect(x: 0, y: 217, width: 320, height: 83))
            tabs.items = [UITabBarItem(title: "Home", image: UIImage(systemName: "house"), tag: 0)]
            tabs.selectedItem = tabs.items?.first
            root.addSubview(tabs)
        }
        let blur = commands.first { if case .backdropBlur = $0 { return true } else { return false } }
        guard case .backdropBlur(_, let bounds, let radius, _)? = blur else { Issue.record("no glass"); return }
        #expect(radius == GlassPainter.sigma && bounds.height == 62)
        let tints = commands.compactMap { command -> RGBA? in if case .fillPath(_, let c, _) = command { return c } else { return nil } }
        #expect(tints.contains { $0.alpha == GlassPainter.lightTint.alpha })
    }

    /// iOS 26's glass effect view in a capsule, as SwiftUIExperiments' swipe-row action bar
    /// builds it: the platter blurs the ground under the glass tint, rounded to half its height.
    @Test func aGlassEffectViewInACapsule() {
        let effect = UIGlassEffect(style: .regular)
        effect.isInteractive = true
        let glass = UIVisualEffectView(effect: effect)
        let commands = render { root in
            glass.frame = CGRect(x: 20, y: 40, width: 200, height: 44)
            glass.cornerConfiguration = .capsule()
            root.addSubview(glass)
        }
        #expect(glass.layer.cornerRadius == 22 && glass.effectiveRadius(corner: .topLeft) == 22)
        let blur = commands.first { if case .backdropBlur = $0 { return true } else { return false } }
        guard case .backdropBlur(_, let bounds, let radius, _)? = blur else { Issue.record("no glass"); return }
        #expect(bounds == CGRect(x: 20, y: 40, width: 200, height: 44) && radius == GlassPainter.sigma)
        let tints = commands.compactMap { command -> RGBA? in if case .fillPath(_, let c, _) = command { return c } else { return nil } }
        #expect(tints.contains { $0.alpha == GlassPainter.lightTint.alpha })
        // A capsule follows the view's size.
        glass.frame = CGRect(x: 20, y: 40, width: 200, height: 60)
        #expect(glass.layer.cornerRadius == 30)
    }

    /// Glass whose corners differ: the platter's outline keeps each corner's own radius (top
    /// corners rounded, bottom square; then four radii of their own).
    @Test func glassKeepsEachCornersRadius() {
        let glass = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
        let rect = CGRect(x: 20, y: 40, width: 100, height: 40)
        func outline(_ commands: [DisplayCommand]) -> Path? {
            for command in commands { if case .backdropBlur(let path, _, _, _) = command { return path } }
            return nil
        }
        var commands = render { root in
            glass.frame = rect
            glass.cornerConfiguration = .uniformTopRadius(.fixed(8))
            root.addSubview(glass)
        }
        #expect(outline(commands) == Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: 8, topTrailing: 8)))
        commands = render { root in
            glass.cornerConfiguration = .corners(topLeftRadius: .fixed(4), topRightRadius: .fixed(12), bottomLeftRadius: .fixed(6), bottomRightRadius: .fixed(0))
            root.addSubview(glass)
        }
        let uneven = Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: 4, bottomLeading: 6, bottomTrailing: 0, topTrailing: 12))
        #expect(outline(commands) == uneven)
        // The glass's tint fills the same outline.
        #expect(commands.contains { if case .fillPath(let path, _, _) = $0 { return path == uneven } else { return false } })
        // A blur with masked layer corners and no configuration rounds only those corners.
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        commands = render { root in
            blur.frame = rect
            blur.layer.cornerRadius = 10
            blur.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            root.addSubview(blur)
        }
        #expect(outline(commands) == Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(bottomLeading: 10, bottomTrailing: 10), style: .circular))
    }

    @Test func cornerConfigurationsResolveAtTheViewsSize() {
        let size = CGSize(width: 100, height: 40)
        let capped = UICornerConfiguration.capsule(maximumRadius: 12).radii(for: size)
        #expect(capped.topLeft == 12 && capped.bottomRight == 12)
        let top = UICornerConfiguration.uniformTopRadius(.fixed(8)).radii(for: size)
        #expect(top.topLeft == 8 && top.topRight == 8 && top.bottomLeft == 0 && top.bottomRight == 0)
        let big = UICornerConfiguration.corners(radius: .fixed(50)).radii(for: size)
        #expect(big.topLeft == 20)
        let concentric = UICornerConfiguration.corners(radius: .containerConcentric(minimum: 6)).radii(for: size)
        #expect(concentric.bottomLeft == 6)
        let view = UIView(frame: CGRect(origin: .zero, size: size))
        view.layer.cornerRadius = 5
        #expect(view.cornerConfiguration == .corners(radius: .fixed(5)))
        view.cornerConfiguration = .uniformTopRadius(.fixed(8))
        #expect(view.layer.cornerRadius == 8 && view.layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        #expect(UIGlassEffect(style: .clear).style == .clear && UIGlassContainerEffect().spacing == 0)
    }
}
