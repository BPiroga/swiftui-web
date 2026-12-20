// Scene phase, URLs and user activities (Docs/elements/Lifecycle.md): the phase follows the
// page's visibility and focus through the host; `onOpenURL` handlers run for the URLs the host
// hands the runtime (`Runtime.openURL`); user activities are accepted and continued only when
// a host passes one (`Runtime.continueUserActivity`).
import WebFoundation

/// The operational state of a scene: visible and focused, visible without focus, or hidden.
public enum ScenePhase: Hashable, Comparable, Sendable {
    case background
    case inactive
    case active

    /// Phases order from hidden to focused: background, inactive, active.
    public static func < (a: ScenePhase, b: ScenePhase) -> Bool { a.rank < b.rank }

    private var rank: Int {
        switch self {
        case .background: return 0
        case .inactive: return 1
        case .active: return 2
        }
    }
}

package struct ScenePhaseKey: EnvironmentKey {
    package static let defaultValue = ScenePhase.active
}

extension EnvironmentValues {
    /// The scene's phase: `active` while the page is visible and focused, `inactive` while visible
    /// without focus, `background` while hidden.
    public var scenePhase: ScenePhase {
        get { self[ScenePhaseKey.self] }
        set { self[ScenePhaseKey.self] = newValue }
    }
}

/// `onOpenURL`: registers a handler while the view is mounted.
public struct _OnOpenURLModifier {
    package let action: @MainActor (URL) -> Void
    package init(action: @escaping @MainActor (URL) -> Void) { self.action = action }
}

extension _OnOpenURLModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        OpenURLHandlerNode(context)
    }
}

/// `onInteractiveResizeChange`: hears the enclosing window's grip drags while mounted.
public struct _InteractiveResizeModifier {
    package let action: (Bool) -> Void
    package init(action: @escaping (Bool) -> Void) { self.action = action }
}

extension _InteractiveResizeModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        InteractiveResizeNode(context)
    }
}

/// `onContinueUserActivity`: registers a handler for an activity type while the view is mounted.
public struct _OnContinueUserActivityModifier {
    package let activityType: String
    package let action: @MainActor (NSUserActivity) -> Void
    package init(activityType: String, action: @escaping @MainActor (NSUserActivity) -> Void) {
        self.activityType = activityType
        self.action = action
    }
}

extension _OnContinueUserActivityModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        ContinueActivityHandlerNode(context)
    }
}

/// `userActivity`: advertises an activity of the type while the view is mounted and active.
public struct _UserActivityModifier {
    package let activityType: String
    package let isActive: Bool
    package let update: @MainActor (NSUserActivity) -> Void
    package init(activityType: String, isActive: Bool, update: @escaping @MainActor (NSUserActivity) -> Void) {
        self.activityType = activityType
        self.isActive = isActive
        self.update = update
    }
}

extension _UserActivityModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        UserActivityNode(context)
    }
}

extension View {
    /// Advertises a user activity of the type while the view is mounted and `isActive`: the view
    /// keeps one activity, has `update` fill it in each time the view updates, and makes it
    /// current (`Runtime.currentUserActivity(ofType:)`). A page has no Handoff or search to send
    /// it to; it is what a scene would save and continue.
    nonisolated public func userActivity(_ activityType: String, isActive: Bool = true,
                                         _ update: @escaping @MainActor (NSUserActivity) -> Void) -> some View {
        modifier(_UserActivityModifier(activityType: activityType, isActive: isActive, update: update))
    }

    /// Advertises a user activity of the type for the element while it is not nil.
    nonisolated public func userActivity<P>(_ activityType: String, element: P?,
                                            _ update: @escaping @MainActor (P, NSUserActivity) -> Void) -> some View {
        nonisolated(unsafe) let element = element
        return modifier(_UserActivityModifier(activityType: activityType, isActive: element != nil) { activity in
            if let element { update(element, activity) }
        })
    }

    /// Registers a handler to invoke when the view receives a URL for the scene or window the
    /// view is in (the host's URL changes, `Runtime.openURL`).
    nonisolated public func onOpenURL(perform action: @escaping @MainActor (URL) -> Void) -> some View {
        modifier(_OnOpenURLModifier(action: action))
    }

    /// Registers a handler to invoke in response to a user activity of the type (never from the
    /// web hosts; `Runtime.continueUserActivity` delivers one).
    nonisolated public func onContinueUserActivity(_ activityType: String, perform action: @escaping @MainActor (NSUserActivity) -> Void) -> some View {
        modifier(_OnContinueUserActivityModifier(activityType: activityType, action: action))
    }

    /// Says which external events (URLs, activities) the view's window prefers or allows. A page
    /// is one window, which gets every event, so the preference is accepted without effect.
    nonisolated public func handlesExternalEvents(preferring: Set<String>, allowing: Set<String>) -> some View { self }

    /// Adds an action to perform when the enclosing window starts (true) and stops (false)
    /// being resized by its grip. The page itself is resized by the browser, which reports no
    /// interactive resize.
    nonisolated public func onInteractiveResizeChange(_ action: @escaping (Bool) -> Void) -> some View {
        modifier(_InteractiveResizeModifier(action: action))
    }
}

extension NSUserActivity {
    /// Why a typed payload couldn't be read or written.
    public enum TypedPayloadError: Error, Hashable, Sendable {
        /// The activity's content doesn't decode as the payload type.
        case invalidContent
        /// The payload couldn't be encoded.
        case encodingError
    }
}
