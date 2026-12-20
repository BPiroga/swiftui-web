// The pasteboard: `copyable` and `cuttable` put Transferable values on the app's pasteboard
// on ⌘C / ⌘X when the view is in the focused chain, `pasteDestination` takes them on ⌘V,
// `PasteButton` offers them as a button. Hosts that can write the system clipboard get the
// text export of every copy; reading the system clipboard is not attempted.

import WebFoundation
#if !os(WASI)
import Foundation   // on wasm WebFoundation stands in for it
#endif

public struct _CopyableModifier<T: Transferable> {
    package let payload: () -> [T]
}

extension _CopyableModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        CopyableNode(context)
    }
}

public struct _CuttableModifier<T: Transferable> {
    package let action: () -> [T]
}

extension _CuttableModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        CuttableNode(context)
    }
}

public struct _PasteDestinationModifier<T: Transferable> {
    package let action: ([T]) -> Void
    package let validator: ([T]) -> [T]
}

extension _PasteDestinationModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        PasteDestinationNode(context)
    }
}

extension View {
    /// Copies `payload` to the pasteboard on ⌘C while this view (or a view inside it) is focused.
    nonisolated public func copyable<T: Transferable>(_ payload: @autoclosure @escaping () -> [T]) -> some View {
        modifier(_CopyableModifier(payload: payload))
    }

    /// Cuts on ⌘X: `action` removes the values and returns what goes on the pasteboard.
    nonisolated public func cuttable<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping () -> [T]) -> some View {
        modifier(_CuttableModifier(action: action))
    }

    /// Takes pasted values of `payloadType` on ⌘V while this view is focused.
    nonisolated public func pasteDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T]) -> Void,
                                                              validator: @escaping ([T]) -> [T] = { $0 }) -> some View {
        modifier(_PasteDestinationModifier(action: action, validator: validator))
    }
}

/// A system button that reads items from the pasteboard and delivers them to a closure;
/// disabled while none of them fit.
public struct PasteButton: View {
    /// Given the pasteboard's items, the paste to run, or nil when none of them fit.
    package let resolve: @MainActor ([_TransferItem]) -> (() -> Void)?
    @Environment(\._pasteboardGeneration) private var generation
    @Environment(\._pasteboardProbe) private var probe

    /// Creates a button that pastes the pasteboard's values of `payloadType`.
    public init<T: Transferable>(payloadType: T.Type = T.self, onPaste: @escaping ([T]) -> Void) {
        resolve = { items in
            let values = items.compactMap { $0.load(as: T.self) }
            return values.isEmpty ? nil : { onPaste(values) }
        }
    }

    /// Creates a button that pastes the pasteboard's items of the given content types as item
    /// providers.
    public init(supportedContentTypes: [UTType], payloadAction: @escaping ([NSItemProvider]) -> Void) {
        resolve = { items in
            let providers = PasteButton.providers(items, supportedContentTypes)
            return providers.isEmpty ? nil : { payloadAction(providers) }
        }
    }

    /// Creates a button that pastes the pasteboard's items of the given type identifiers as item
    /// providers.
    public init(supportedTypes: [String], payloadAction: @escaping ([NSItemProvider]) -> Void) {
        self.init(supportedContentTypes: supportedTypes.map { UTType(_declared: $0) }, payloadAction: payloadAction)
    }

    /// Creates a button that pastes what `validator` makes of the pasteboard's items of the given
    /// content types; disabled while the validator makes nothing of them.
    public init<Payload>(supportedContentTypes: [UTType], validator: @escaping ([NSItemProvider]) -> Payload?,
                         payloadAction: @escaping (Payload) -> Void) {
        resolve = { items in
            let providers = PasteButton.providers(items, supportedContentTypes)
            guard !providers.isEmpty, let payload = validator(providers) else { return nil }
            return { payloadAction(payload) }
        }
    }

    /// Creates a button that pastes what `validator` makes of the pasteboard's items of the given
    /// type identifiers.
    public init<Payload>(supportedTypes: [String], validator: @escaping ([NSItemProvider]) -> Payload?,
                         payloadAction: @escaping (Payload) -> Void) {
        self.init(supportedContentTypes: supportedTypes.map { UTType(_declared: $0) }, validator: validator, payloadAction: payloadAction)
    }

    private static func providers(_ items: [_TransferItem], _ types: [UTType]) -> [NSItemProvider] {
        items.flatMap { $0.itemProviders(for: types) }
    }

    public var body: some View {
        let paste = resolve(probe.items())
        Button {
            paste?()
        } label: {
            Label("Paste", systemImage: "doc.on.clipboard")
        }
        .disabled(paste == nil)
        .id(generation)
    }
}

/// Lets views read the runtime's pasteboard (installed by the runtime).
package struct _PasteboardProbe {
    package var items: () -> [_TransferItem] = { [] }
}

package struct PasteboardProbeKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue = _PasteboardProbe()
}

package struct PasteboardGenerationKey: EnvironmentKey {
    package static let defaultValue = 0
}

extension EnvironmentValues {
    package var _pasteboardProbe: _PasteboardProbe {
        get { self[PasteboardProbeKey.self] }
        set { self[PasteboardProbeKey.self] = newValue }
    }
    /// Bumped on every copy or cut so paste buttons re-evaluate.
    package var _pasteboardGeneration: Int {
        get { self[PasteboardGenerationKey.self] }
        set { self[PasteboardGenerationKey.self] = newValue }
    }
}
