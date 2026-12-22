// SwiftUI scenes activated from UIKit (iOS 26): a hosting scene delegate declares SwiftUI scenes
// in its `rootScene`, and `UISceneSessionActivationRequest`'s hosting initializers pick one of
// them by id, by the type of value it presents, or both, and are nil when none matches, as
// SwiftUI's are. Activating such a request opens the scene as a window of the app's SwiftUI
// window host (the runtime behind the app's scene window); with none, the request fails as a
// second scene does (`multipleScenesNotSupported`).
import SwiftUIWebCore
import UIKitWebCore

/// A UIKit scene delegate whose scenes are SwiftUI scenes.
@preconcurrency @MainActor
public protocol UIHostingSceneDelegate: UISceneDelegate {
    associatedtype RootScene: Scene
    @SceneBuilder @MainActor static var rootScene: RootScene { get }
}

extension UISceneSessionActivationRequest {
    /// A request for the first scene of the delegate's `rootScene`.
    @MainActor public init?<D: UIHostingSceneDelegate>(hostingDelegateClass: D.Type) {
        guard let scene = Self._hostingScene(D.self, id: nil, valueType: nil) else { return nil }
        self.init(activating: scene, value: nil, delegate: D.self)
    }

    /// A request for the delegate's scene with `id`.
    @MainActor public init?<D: UIHostingSceneDelegate>(hostingDelegateClass: D.Type, id: String) {
        guard let scene = Self._hostingScene(D.self, id: id, valueType: nil) else { return nil }
        self.init(activating: scene, value: nil, delegate: D.self)
    }

    /// A request for the delegate's scene with `id` that presents `value`.
    @MainActor public init?<H: UIHostingSceneDelegate, D: Codable & Hashable>(hostingDelegateClass: H.Type, id: String, value: D) {
        guard let scene = Self._hostingScene(H.self, id: id, valueType: D.self) else { return nil }
        self.init(activating: scene, value: value, delegate: H.self)
    }

    /// A request for the delegate's first scene that presents values of `value`'s type.
    @MainActor public init?<H: UIHostingSceneDelegate, D: Codable & Hashable>(hostingDelegateClass: H.Type, value: D) {
        guard let scene = Self._hostingScene(H.self, id: nil, valueType: D.self) else { return nil }
        self.init(activating: scene, value: value, delegate: H.self)
    }

    /// Activating opens the scene's window; a window opened for it gets a new instance of the
    /// delegate class and a window scene of its own, which connects to the delegate and
    /// disconnects when the window closes. A window already open for the scene and value
    /// comes forward with the delegate it has.
    @MainActor private init<D: UIHostingSceneDelegate>(activating scene: _WindowDescriptor, value: AnyHashable?, delegate: D.Type) {
        self.init(role: .windowApplication)
        _activation = _SceneActivation {
            guard let runtime = _hostingRuntime() else { return false }
            let windowScene = UIWindowScene(session: UISceneSession(persistentIdentifier: _nextHostedSessionIdentifier(), role: .windowApplication))
            let opened = runtime.openWindow(scene, value: value, onClose: { UIKitScene.shared.disconnectHostedScene(windowScene) })
            guard let opened else { return false }
            if opened.isNew, let instance = UIKitScene._makeSceneDelegate(D.self) {
                UIKitScene.shared.connectHostedScene(windowScene, delegate: instance)
            }
            return true
        }
    }

    /// The window scene of the delegate's `rootScene` that matches: the first window group or
    /// window, with `id` when one is given and presenting `valueType` when one is given.
    @MainActor package static func _hostingScene<D: UIHostingSceneDelegate>(_ delegate: D.Type, id: String?, valueType: Any.Type?) -> _WindowDescriptor? {
        D.RootScene._windows(of: D.rootScene).first { scene in
            guard scene.kind == .windowGroup || scene.kind == .window else { return false }
            if let id, scene.id != id { return false }
            if let valueType { return scene.valueType.map { ObjectIdentifier($0) == ObjectIdentifier(valueType) } ?? false }
            return true
        }
    }
}

/// The runtime that paints the app's SwiftUI scene, if the app has one.
@MainActor func _hostingRuntime() -> Runtime? {
    UIKitScene.shared.windows.lazy.compactMap { ($0 as? _SwiftUISceneWindow)?.runtime }.first
}

/// A new persistent identifier for a hosted scene's session.
@MainActor private func _nextHostedSessionIdentifier() -> String {
    _hostedSessionCount += 1
    return "hosted-scene-\(_hostedSessionCount)"
}
@MainActor private var _hostedSessionCount = 0
