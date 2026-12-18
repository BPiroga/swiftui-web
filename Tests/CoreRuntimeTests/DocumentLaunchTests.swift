// The document launch experience: a launch view shows its title, actions and accessories; a
// new document button opens a document through the runtime; a launch scene adds no window
// (API/DocumentLaunch.swift).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
private final class Count: @unchecked Sendable { var value = 0; var frame: CGRect? }

@Suite @MainActor struct DocumentLaunchTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 480))
        return runtime
    }

    @Test func aLaunchViewShowsItsTitleActionsAndAccessories() throws {
        let seen = Count()
        let view = DocumentLaunchView("Books", for: [.plainText]) {
            NewDocumentButton("New Book")
        } onDocumentOpen: { url in
            Text(url.lastPathComponent)
        } background: {
            Color.orange
        } overlayAccessoryView: { geometry in
            let _ = seen.frame = geometry.frame
            EmptyView()
        }
        let runtime = runtime(view.environment(\._newDocument, { seen.value += 1 }))
        let tree = runtime.semanticsTree()
        #expect(tree.contains { $0.label == "Books" })
        let button = try #require(tree.first { $0.role == .button && $0.label == "New Book" })
        runtime.pointerDown(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        runtime.pointerUp(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        #expect(seen.value == 1)
        #expect(seen.frame?.size == CGSize(width: 320, height: 480))
    }

    @Test func theDefaultActionsCreateADocument() {
        let view = DocumentLaunchView(Text("Notes"), for: [.plainText], backgroundStyle: .blue) {
            DefaultDocumentGroupLaunchActions()
        } onDocumentOpen: { _ in EmptyView() }
        let runtime = runtime(view)
        // Without a document group the button does nothing, but it shows.
        #expect(runtime.semanticsTree().contains { $0.role == .button && $0.label == "Create Document" })
    }

    @Test func aLaunchSceneAddsNoWindow() {
        let scene = DocumentGroupLaunchScene("Books") {
            NewDocumentButton()
            Button("Import") {}
        } background: {
            Color.green
        }
        #expect(DocumentGroupLaunchScene._windows(of: scene).isEmpty)
        let plain = DocumentGroupLaunchScene()
        #expect(DocumentGroupLaunchScene._windows(of: plain).isEmpty)
        _ = DocumentGroupLaunchScene(Text("Books"), backgroundStyle: .red) { NewDocumentButton() } overlayAccessoryView: { _ in Color.clear }
        _ = NewDocumentButton("Blank", contentType: .plainText) { nil }
        let proxy = DocumentLaunchGeometryProxy(frame: .zero, titleViewFrame: .zero)
        #expect(proxy.titleViewFrame == .zero)
    }
}
#endif
