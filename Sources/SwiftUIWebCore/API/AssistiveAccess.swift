// SwiftUI's Assistive Access scene: the root view an app shows in place of its own while
// Assistive Access, iOS's simplified mode, is turned on. A page never runs in that mode (the
// environment's `accessibilityAssistiveAccessEnabled` stays false), so the scene opens no window
// and the app's other scenes show as they would.

/// A scene that presents an interface appropriate for Assistive Access. Unused here, as on the
/// platforms without the mode.
public struct AssistiveAccess<Content: View> {
    package let content: () -> Content

    /// Creates an Assistive Access scene, whose view becomes the app's root view while the mode
    /// is on.
    nonisolated public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }
}

extension AssistiveAccess: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("AssistiveAccess has no body") }
    public static func _windows(of scene: AssistiveAccess<Content>) -> [_WindowDescriptor] { [] }
}
