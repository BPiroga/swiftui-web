// Environment keys that bridge to UIKit traits (UITraitBridgedEnvironmentKey, iOS 17;
// Sources/SwiftUIWebUIKit/Bridging.swift): SwiftUI content in a hosting controller reads the key
// from the controller's traits until an `.environment` above it sets the key, and a value set in
// the environment becomes the trait of the UIKit views a representable hosts. Counted repeats of
// a SwiftUI animation driving UIKit views (UIView.animate(_:changes:completion:)) are here too.
#if !os(WASI)
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Foundation

/// An app's own trait and the key that bridges to it, as an app declares them.
private enum LevelTrait: UITraitDefinition {
    static let defaultValue = 0
}

private struct LevelKey: EnvironmentKey, UITraitBridgedEnvironmentKey {
    static let defaultValue = 0
    static func read(from traitCollection: UITraitCollection) -> Int { traitCollection[LevelTrait.self] }
    static func write(to mutableTraits: inout any UIMutableTraits, value: Int) { mutableTraits[LevelTrait.self] = value }
}

extension EnvironmentValues {
    fileprivate var level: Int {
        get { self[LevelKey.self] }
        set { self[LevelKey.self] = newValue }
    }
}

/// The level a test drives through the environment.
@Observable
private final class LevelModel {
    var level = 2
}

@Suite @MainActor struct TraitBridgedEnvironmentTests {
    /// The levels the readers saw, by name, outside observation.
    final class Seen {
        var levels: [String: Int] = [:]
        var updates: [Int] = []
        func record(_ name: String, _ level: Int) { levels[name] = level }
    }

    struct Reader: View {
        let name: String
        let seen: Seen
        @Environment(\.level) private var level
        var body: some View {
            let _ = seen.record(name, level)
            Color.green.frame(width: 20, height: 20)
        }
    }

    struct Content: View {
        let seen: Seen
        var body: some View {
            VStack(spacing: 0) {
                Reader(name: "inherited", seen: seen)
                Reader(name: "set", seen: seen).environment(\.level, 2)
            }
        }
    }

    /// A view that records the traits it is laid out with.
    final class TraitView: UIView {
        var seen = UITraitCollection()
        override func layoutSubviews() {
            super.layoutSubviews()
            seen = traitCollection
        }
        override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
            super.traitCollectionDidChange(previousTraitCollection)
            seen = traitCollection
        }
    }

    struct Hosted: UIViewRepresentable {
        let view: TraitView
        func makeUIView(context: Context) -> TraitView { view }
        func updateUIView(_ uiView: TraitView, context: Context) {}
    }

    @Test func aHostingControllersTraitReachesTheContentUntilTheEnvironmentSetsIt() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = RecordedTextEngine(entries: [:])
        scene.configureScreen(size: CGSize(width: 100, height: 100), scale: 2)
        let seen = Seen()
        let controller = UIHostingController(rootView: Content(seen: seen))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.rootViewController = controller
        window.traitOverrides[LevelTrait.self] = 7
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 100, height: 100))
        _ = scene.render(scale: 2, background: false)
        #expect(seen.levels["inherited"] == 7)
        #expect(seen.levels["set"] == 2)

        // A new value above the controller reaches the content at the next frame.
        window.traitOverrides[LevelTrait.self] = 9
        scene.layout(in: CGSize(width: 100, height: 100))
        _ = scene.render(scale: 2, background: false)
        #expect(seen.levels["inherited"] == 9)
        #expect(seen.levels["set"] == 2)
        scene.removeAllWindows()
    }

    @Test func aValueTheEnvironmentSetsBecomesTheHostedViewsTrait() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [:])
        let set = TraitView(), unset = TraitView()
        runtime.mount(VStack(spacing: 0) {
            Hosted(view: set).frame(width: 40, height: 20).environment(\.level, 5)
            Hosted(view: unset).frame(width: 40, height: 20)
        })
        runtime.layout(in: CGSize(width: 100, height: 100))
        #expect(set.seen[LevelTrait.self] == 5)
        #expect(unset.seen[LevelTrait.self] == 0)
        // The environment reads its own value back.
        var values = EnvironmentValues()
        #expect(values.level == 0)
        values.level = 3
        #expect(values.level == 3)
    }

    /// A representable whose update records the bridged trait its view has then.
    struct UpdateRecorder: UIViewRepresentable {
        let seen: Seen
        func makeUIView(context: Context) -> UIView { UIView() }
        func updateUIView(_ uiView: UIView, context: Context) {
            seen.updates.append(uiView.traitCollection[LevelTrait.self])
        }
    }

    struct Driven: View {
        let model: LevelModel
        let seen: Seen
        var body: some View {
            UpdateRecorder(seen: seen).frame(width: 40, height: 20).environment(\.level, model.level)
        }
    }

    /// The update runs with the traits of the environment it is given, as in UIKit: a value
    /// set before the update is the trait the view has inside `updateUIView`.
    @Test func theUpdateSeesTheEnvironmentsTraitAlready() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [:])
        let seen = Seen(), model = LevelModel()
        runtime.mount(Driven(model: model, seen: seen))
        runtime.layout(in: CGSize(width: 100, height: 100))
        model.level = 4
        runtime.layout(in: CGSize(width: 100, height: 100))
        model.level = 6
        runtime.layout(in: CGSize(width: 100, height: 100))
        #expect(seen.updates.first == 2)
        #expect(seen.updates.last == 6)
        #expect(seen.updates.contains(4))
        #expect(!seen.updates.contains(0))
    }

    /// `.repeatCount(3, autoreverses: false)` plays three cycles before the completion; a
    /// reversing count of two plays there and back once.
    @Test func aCountedRepeatPlaysItsCycles() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        root.view.addSubview(view)
        var done = 0
        UIView.animate(.linear(duration: 0.2).repeatCount(3, autoreverses: false), changes: { view.alpha = 0.5 }, completion: { done += 1 })
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(done == 0 && scene.isAnimating)
        _ = scene.advanceFrame(elapsed: 0.15)
        #expect(done == 1 && !scene.isAnimating)

        UIView.animate(.linear(duration: 0.2).repeatCount(2), changes: { view.alpha = 1 }, completion: { done += 1 })
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(done == 1 && scene.isAnimating)
        _ = scene.advanceFrame(elapsed: 0.15)
        #expect(done == 2 && !scene.isAnimating)
        scene.removeAllWindows()
    }
}
#endif
