// OldOS's keyboard: a view's layer has the view as its delegate, a window's layer renders into
// an image context for the magnifier, legacy buttons keep their image-adjusting flags, and its
// keys subclass UIButton through `init(frame:)`. Its Control Center hears brightness changes,
// and its scene's controller answers whether the home indicator hides.
import Testing
import UIKit
@testable import UIKitWebCore
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A keyboard key as OldOS's are: a UIButton subclass whose initializer calls `super.init(frame:)`.
@MainActor final class KeyButton: UIButton {
    init(title: String) {
        super.init(frame: .zero)
        setTitle(title, for: .normal)
    }
    required init?(coder: NSCoder) { nil }
}

/// A button subclass with no initializers of its own, which inherits `init(type:)`.
@MainActor final class BadgeButton: UIButton {
    var badge = "new"
}

@Suite @MainActor struct OldOSLayerTests {
    /// OldOS's camera iris sets and reads both the view's and its layer's opaque flags (#997).
    @Test func viewAndLayerOpacityFlags() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(CALayer().isOpaque == false)
        view.isOpaque = false
        view.layer.isOpaque = false
        #expect(!view.isOpaque && !view.layer.isOpaque)
        view.layer.isOpaque = true
        #expect(view.layer.isOpaque)
    }

    @Test func layerDelegateIsTheView() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(view.layer.delegate === view)
        #expect(CALayer().delegate == nil)
    }

    @Test func layerRendersIntoAContext() {
        let view = UIView(frame: CGRect(x: 40, y: 30, width: 20, height: 10))
        view.backgroundColor = .red
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 10)).image { context in
            view.layer.render(in: context.cgContext)
        }
        #expect(!(image.drawing?.commands.isEmpty ?? true))
    }

    @Test func aButtonSubclassStartsFromTheFrameInitializer() {
        let key = KeyButton(title: "q")
        #expect(key.buttonType == .custom && key.title(for: .normal) == "q" && key.frame == .zero)
        #expect(UIButton(type: .system).buttonType == .system)
        let framed = UIButton(frame: CGRect(x: 1, y: 2, width: 30, height: 40))
        #expect(framed.buttonType == .custom && framed.frame == CGRect(x: 1, y: 2, width: 30, height: 40))
        // A subclass with no initializers of its own takes the type initializer too.
        #expect(BadgeButton(type: .system).buttonType == .system && BadgeButton(type: .system).badge == "new")
    }

    @Test func theScreenPostsBrightnessChanges() {
        var posts = 0
        let token = NotificationCenter.default.addObserver(forName: UIScreen.brightnessDidChangeNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { posts += 1 }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        let before = UIScreen.main.brightness
        UIScreen.main.brightness = before == 0.4 ? 0.5 : 0.4
        let current = UIScreen.main.brightness
        UIScreen.main.brightness = current   // no change, no post
        UIScreen.main.brightness = before
        #expect(posts == 2)
        #expect(!UIViewController().prefersHomeIndicatorAutoHidden && UIViewController().childForHomeIndicatorAutoHidden == nil)
    }

    @Test func legacyButtonFlags() {
        let button = UIButton(type: .custom)
        #expect(button.adjustsImageWhenHighlighted && button.adjustsImageWhenDisabled)
        button.adjustsImageWhenHighlighted = false
        #expect(!button.adjustsImageWhenHighlighted)
    }
}
