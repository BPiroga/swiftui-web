// `onReceive` over WebCombine's publishers (decision 0021): the Combine-free `Publisher`,
// `Just`, the subjects, `Timer.publish`, `NotificationCenter.publisher`, `objectWillChange`
// and `$published` live in Packages/WebGraphics' WebCombine, which SwiftUI re-exports (and
// `import Combine` names on wasm).
import WebCombine

// MARK: - onReceive

/// `onReceive`: the action runs with every value the publisher delivers while the view is mounted.
public struct _OnReceiveModifier {
    /// Subscribes the action (called on the main actor, where the node mounts).
    package let subscribe: () -> AnyCancellable
    package init(subscribe: @escaping () -> AnyCancellable) { self.subscribe = subscribe }
}

extension _OnReceiveModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        OnReceiveNode(context)
    }
}

extension View {
    /// Adds an action to perform when this view detects data emitted by the given publisher.
    /// The subscription is made when the view appears and ends when it disappears.
    nonisolated public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping @MainActor (P.Output) -> Void) -> some View where P.Failure == Never {
        // The publisher is used on the main actor only (the node subscribes when it mounts).
        nonisolated(unsafe) let held = publisher
        return modifier(_OnReceiveModifier(subscribe: { MainActor.assumeIsolated { held._subscribe(action) } }))
    }
}

/// A view that subscribes to a publisher with an action: `content` with `onReceive`.
@frozen
public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    /// The content view.
    nonisolated(unsafe) public var content: Content
    /// The publisher the view subscribes to.
    nonisolated(unsafe) public var publisher: PublisherType
    /// The action to perform when the publisher produces an output.
    nonisolated(unsafe) public var action: @MainActor (PublisherType.Output) -> Void

    nonisolated public init(content: Content, publisher: PublisherType, action: @escaping @MainActor (PublisherType.Output) -> Void) {
        self.content = content
        self.publisher = publisher
        self.action = action
    }

    public var body: some View { content.onReceive(publisher, perform: action) }
}
