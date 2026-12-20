// The document launch experience (DocumentGroupLaunchScene, DocumentLaunchView,
// NewDocumentButton, sw-windows). A page has no document browser: a document group opens with a
// new document (API/DocumentGroup.swift), so the launch scene adds no window, and a launch view
// shows its title, background and actions with nothing to browse. A new document button opens a
// new document window, as File > New does.
#if os(WASI) || os(Linux)
import WebFoundation
#else
import Foundation
#endif

/// A proxy for the frame of the launch interface and its title view.
public struct DocumentLaunchGeometryProxy {
    /// The frame of the document launch interface.
    public var frame: CGRect
    /// The frame of the title view within the interface.
    public var titleViewFrame: CGRect

    package init(frame: CGRect, titleViewFrame: CGRect) {
        self.frame = frame
        self.titleViewFrame = titleViewFrame
    }
}

/// A box whose document base can be set without knowing the box's exact type.
public protocol DocumentBaseBox<Document>: AnyObject {
    /// The underlying document type.
    associatedtype Document
    /// The underlying document.
    var base: Document? { get set }
}

/// What a launch scene or view shows: a title, its actions, a background and two accessories.
package struct _DocumentLaunchParts {
    package var title: Text?
    package var actions: AnyView
    package var background: AnyView
    package var backgroundAccessory: ((DocumentLaunchGeometryProxy) -> AnyView)?
    package var overlayAccessory: ((DocumentLaunchGeometryProxy) -> AnyView)?

    package init(title: Text?, actions: AnyView, background: AnyView,
                 backgroundAccessory: ((DocumentLaunchGeometryProxy) -> AnyView)? = nil,
                 overlayAccessory: ((DocumentLaunchGeometryProxy) -> AnyView)? = nil) {
        self.title = title
        self.actions = actions
        self.background = background
        self.backgroundAccessory = backgroundAccessory
        self.overlayAccessory = overlayAccessory
    }

    package static func styled<B: ShapeStyle>(_ style: B) -> AnyView {
        AnyView(Rectangle().fill(style).ignoresSafeArea())
    }

    package static func accessory<V: View>(_ make: @escaping (DocumentLaunchGeometryProxy) -> V) -> (DocumentLaunchGeometryProxy) -> AnyView {
        { AnyView(make($0)) }
    }
}

/// The launch interface: the background, then the title over the actions in the middle, with
/// the accessories behind and over it.
package struct _DocumentLaunchContent {
    package let parts: _DocumentLaunchParts
    package init(parts: _DocumentLaunchParts) { self.parts = parts }
}

extension _DocumentLaunchContent: View {
    package var body: some View {
        GeometryReader { proxy in
            let frame = CGRect(origin: .zero, size: proxy.size)
            // The title sits a third of the way down, a large-title line high.
            let geometry = DocumentLaunchGeometryProxy(frame: frame,
                                                       titleViewFrame: CGRect(x: 0, y: proxy.size.height / 3, width: proxy.size.width, height: 44))
            ZStack {
                parts.background
                if let accessory = parts.backgroundAccessory { accessory(geometry) }
                VStack(spacing: 20) {
                    if let title = parts.title { title.font(.largeTitle.bold()).multilineTextAlignment(.center) }
                    HStack(spacing: 12) { parts.actions }
                }
                .padding()
                if let accessory = parts.overlayAccessory { accessory(geometry) }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// The default actions of a launch scene or view: a button that creates a document.
public struct DefaultDocumentGroupLaunchActions {
    public init() {}
}

extension DefaultDocumentGroupLaunchActions: View {
    public var body: some View { NewDocumentButton() }
}

/// Opens a new document window (File > New); set by the runtime with the app's scenes.
package struct _NewDocumentKey: EnvironmentKey {
    package static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    package var _newDocument: (@MainActor () -> Void)? {
        get { self[_NewDocumentKey.self] }
        set { self[_NewDocumentKey.self] = newValue }
    }
}

/// A button that creates and opens a new document of the app's document group. A document the
/// preparation closure hands back is not opened: the new window starts from the group's new
/// document.
public struct NewDocumentButton<Label: View> {
    package let label: Text?
    package let prepare: (() async throws -> Void)?
    @Environment(\._newDocument) private var newDocument

    package init(label: Text?, prepare: (() async throws -> Void)?) {
        self.label = label
        self.prepare = prepare
    }
}

extension NewDocumentButton: View {
    public var body: some View {
        Button {
            guard let newDocument else { return }
            if let prepare {
                Task { @MainActor in
                    try? await prepare()
                    newDocument()
                }
            } else {
                newDocument()
            }
        } label: {
            label ?? Text("Create Document")
        }
    }
}

extension NewDocumentButton where Label == Text {
    /// Creates and opens new documents.
    public init(_ label: Text? = nil, contentType: UTType? = nil) {
        self.init(label: label, prepare: nil)
    }

    /// Creates and opens new documents, after preparing the new document's file.
    public init(_ label: Text? = nil, contentType: UTType, prepareDocumentURL: @escaping () async throws -> URL? = { nil }) {
        self.init(label: label, prepare: { _ = try await prepareDocumentURL() })
    }

    @_disfavoredOverload
    public init(_ title: LocalizedStringResource, contentType: UTType? = nil) {
        self.init(label: Text(title), prepare: nil)
    }

    @_disfavoredOverload
    public init(_ title: LocalizedStringResource, contentType: UTType, prepareDocumentURL: @escaping () async throws -> URL? = { nil }) {
        self.init(label: Text(title), prepare: { _ = try await prepareDocumentURL() })
    }

    /// Creates and opens a new document after preparing it.
    @_disfavoredOverload
    public init<D: FileDocument>(_ title: LocalizedStringResource, for documentType: D.Type = D.self, contentType: UTType? = nil,
                                 prepareDocument: @escaping () async throws -> D? = { nil }) {
        self.init(label: Text(title), prepare: { _ = try await prepareDocument() })
    }
}

/// A launch scene for a document-based app. A page has no document browser, so the scene adds
/// no window: the app's document group opens with a new document.
public struct DocumentGroupLaunchScene<Actions: View> {
    package let parts: _DocumentLaunchParts
    package init(parts: _DocumentLaunchParts) { self.parts = parts }
}

extension DocumentGroupLaunchScene: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("DocumentGroupLaunchScene has no body") }
    public static func _windows(of scene: DocumentGroupLaunchScene<Actions>) -> [_WindowDescriptor] { [] }
}

extension DocumentGroupLaunchScene {
    @_disfavoredOverload
    public init<BG: View>(_ title: LocalizedStringResource, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background())))
    }

    @_disfavoredOverload
    public init<BG: View, BA: View>(_ title: LocalizedStringResource, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    @_disfavoredOverload
    public init<BG: View, BA: View, OA: View>(_ title: LocalizedStringResource, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    @_disfavoredOverload
    public init<BG: View, OA: View>(_ title: LocalizedStringResource, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View, OA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, OA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<BG: View>(_ title: Text? = nil, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background())))
    }

    public init<BG: View, BA: View>(_ title: Text? = nil, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    public init<BG: View, BA: View, OA: View>(_ title: Text? = nil, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<BG: View, OA: View>(_ title: Text? = nil, @ViewBuilder _ actions: () -> Actions, @ViewBuilder background: () -> BG, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<B: ShapeStyle>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle)))
    }

    public init<B: ShapeStyle, BA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    public init<B: ShapeStyle, BA: View, OA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<B: ShapeStyle, OA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder _ actions: () -> Actions, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }
}

extension DocumentGroupLaunchScene where Actions == DefaultDocumentGroupLaunchActions {
    @_disfavoredOverload
    public init<B: ShapeStyle>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle()) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View, OA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, OA: View>(_ title: LocalizedStringResource, backgroundStyle: B = BackgroundStyle(), @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<B: ShapeStyle>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle()) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle)))
    }

    public init<B: ShapeStyle, BA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)))
    }

    public init<B: ShapeStyle, BA: View, OA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }

    public init<B: ShapeStyle, OA: View>(_ title: Text? = nil, backgroundStyle: B = BackgroundStyle(), @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(DefaultDocumentGroupLaunchActions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)))
    }
}

/// A view to present when launching a document experience: the title, the actions and the
/// background. A page has no document browser, so it opens no document itself.
public struct DocumentLaunchView<Actions: View, DocumentView: View> {
    package let parts: _DocumentLaunchParts
    package let contentTypes: [UTType]
    package let onDocumentOpen: (URL) -> DocumentView
    package init(parts: _DocumentLaunchParts, contentTypes: [UTType], onDocumentOpen: @escaping (URL) -> DocumentView) {
        self.parts = parts
        self.contentTypes = contentTypes
        self.onDocumentOpen = onDocumentOpen
    }
}

extension DocumentLaunchView: View {
    public var body: some View { _DocumentLaunchContent(parts: parts) }
}

extension DocumentLaunchView {
    @_disfavoredOverload
    public init<BG: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background())),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<BG: View, BA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<BG: View, BA: View, OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<BG: View, OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(background()), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(Color.clear)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<BA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(Color.clear), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<BA: View, OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(Color.clear), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: AnyView(Color.clear), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<B: ShapeStyle>(_ title: LocalizedStringResource, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, BA: View, OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    @_disfavoredOverload
    public init<B: ShapeStyle, OA: View>(_ title: LocalizedStringResource, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: Text(title), actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BG: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background())),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BG: View, BA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BG: View, BA: View, OA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BG: View, OA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder background: () -> BG, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(background()), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(Color.clear)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(Color.clear), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<BA: View, OA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(Color.clear), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<OA: View>(_ title: Text, for contentTypes: [UTType], @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: AnyView(Color.clear), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<B: ShapeStyle>(_ title: Text, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<B: ShapeStyle, BA: View>(_ title: Text, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<B: ShapeStyle, BA: View, OA: View>(_ title: Text, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder backgroundAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> BA, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), backgroundAccessory: _DocumentLaunchParts.accessory(backgroundAccessoryView), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }

    public init<B: ShapeStyle, OA: View>(_ title: Text, for contentTypes: [UTType], backgroundStyle: B, @ViewBuilder _ actions: () -> Actions, @ViewBuilder onDocumentOpen: @escaping (URL) -> DocumentView, @ViewBuilder overlayAccessoryView: @escaping (DocumentLaunchGeometryProxy) -> OA) {
        self.init(parts: _DocumentLaunchParts(title: title, actions: AnyView(actions()), background: _DocumentLaunchParts.styled(backgroundStyle), overlayAccessory: _DocumentLaunchParts.accessory(overlayAccessoryView)),
                  contentTypes: contentTypes, onDocumentOpen: onDocumentOpen)
    }
}

// MARK: - Document browser context menus

extension View {
    /// Adds to a document launch view actions that take the selected files. A page has no
    /// document browser to select files in (the document group opens with a new document), so
    /// the menu is accepted and never shown.
    nonisolated public func documentBrowserContextMenu<M: View>(@ViewBuilder _ menu: @escaping ([URL]?) -> M) -> some View {
        self
    }
}

extension Scene {
    /// Adds to a document group launch scene actions that take the selected files. A page has
    /// no document browser, so the menu is accepted and never shown.
    public func documentBrowserContextMenu<M: View>(@ViewBuilder _ menu: @escaping ([URL]?) -> M) -> some Scene {
        self
    }
}
