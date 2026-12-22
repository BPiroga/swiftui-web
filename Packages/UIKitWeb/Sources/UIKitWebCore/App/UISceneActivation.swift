// Scene activation requests (iOS 17): what `UIApplication.activateSceneSession(for:errorHandler:)`
// takes. The host has one window scene, as an iPhone does, so a request for a new UIKit scene
// fails with `multipleScenesNotSupported` and a request for the open session leaves it as it
// is. A request SwiftUI makes for a hosting scene delegate's scene (`UIHostingSceneDelegate`,
// SwiftUIWebUIKit) carries its own activation, which opens the scene as a window of the app.
import WebFoundation

extension UIScene {
    /// Options for activating a scene: the scene that asks.
    @preconcurrency @MainActor
    open class ActivationRequestOptions {
        open weak var requestingScene: UIScene?
        public init() {}
    }
}

extension UIWindowScene {
    /// How a window scene asks to be shown when it is activated.
    public enum PresentationStyle: Int, Sendable {
        case automatic = 0, standard = 1, prominent = 2
    }

    /// Options for activating a window scene: the scene that asks and how it is shown.
    @preconcurrency @MainActor
    open class ActivationRequestOptions: UIScene.ActivationRequestOptions {
        open var preferredPresentationStyle: PresentationStyle = .automatic
    }
}

/// What activates a scene that a framework above UIKit describes (SwiftUI's hosting scene
/// delegates): `true` when the scene opened.
public final class _SceneActivation {
    public let activate: @MainActor () -> Bool
    public init(_ activate: @escaping @MainActor () -> Bool) { self.activate = activate }
}

/// A request to activate a scene: a new one for a role, or an existing session.
public struct UISceneSessionActivationRequest: Hashable {
    public var role: UISceneSession.Role
    public var session: UISceneSession?
    public var userActivity: NSUserActivity?
    public var options: UIScene.ActivationRequestOptions?
    /// The activation of a SwiftUI scene (set by SwiftUIWebUIKit's hosting-delegate initializers).
    public var _activation: _SceneActivation?

    public init(role: UISceneSession.Role = .windowApplication, userActivity: NSUserActivity? = nil, options: UIScene.ActivationRequestOptions? = nil) {
        self.role = role
        self.userActivity = userActivity
        self.options = options
    }

    public init(session: UISceneSession, userActivity: NSUserActivity? = nil, options: UIScene.ActivationRequestOptions? = nil) {
        self.role = session.role
        self.session = session
        self.userActivity = userActivity
        self.options = options
    }

    // Sessions, activities, options and activations are objects: requests compare them by identity.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.role == rhs.role && lhs.session === rhs.session && lhs.userActivity === rhs.userActivity
            && lhs.options === rhs.options && lhs._activation === rhs._activation
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(role)
        hasher.combine(session.map(ObjectIdentifier.init))
        hasher.combine(userActivity.map(ObjectIdentifier.init))
        hasher.combine(options.map(ObjectIdentifier.init))
        hasher.combine(_activation.map(ObjectIdentifier.init))
    }
}

extension UIApplication {
    /// Activates the scene a request describes. The open session is already active; a SwiftUI
    /// scene opens as a window of the app when the app has a SwiftUI window host; anything else
    /// would need a second scene, which the host (like an iPhone) does not support.
    public func activateSceneSession(for request: UISceneSessionActivationRequest, errorHandler: ((any Error) -> Void)? = nil) {
        if let activation = request._activation {
            if !activation.activate() { errorHandler?(UISceneError(.multipleScenesNotSupported)) }
            return
        }
        if let session = request.session, openSessions.contains(session) { return }
        errorHandler?(UISceneError(.multipleScenesNotSupported))
    }
}
