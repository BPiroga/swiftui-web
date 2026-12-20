// An app's TextEditorStyle or NavigationSplitViewStyle draws its body around the standard editor
// or split view (the configuration's content) instead of recursing into itself, and the system
// styles' bodies draw the standard view.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct FramedEditor: TextEditorStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Text("Notes")._probe("editor-title")
            PlainTextEditorStyle().makeBody(configuration: configuration)._probe("editor-body")
        }
    }
}

private struct BannerSplit: NavigationSplitViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Text("Banner")._probe("split-banner")
            AutomaticNavigationSplitViewStyle().makeBody(configuration: configuration)._probe("split-body")
        }
    }
}

@Suite @MainActor struct CustomEditorAndSplitStylesTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 600, height: 400))
        return runtime
    }

    @Test func customEditorStyleWrapsTheStandardEditor() {
        let r = runtime(TextEditor(text: .constant("Buy milk")).textEditorStyle(FramedEditor()))
        #expect(r.probeFrames["editor-title"] != nil)
        let body = r.probeFrames["editor-body"]
        #expect(body != nil && body!.height > 0)
    }

    @Test func systemEditorStylesDrawTheEditorThemselves() {
        let r = runtime(VStack {
            TextEditor(text: .constant("A")).textEditorStyle(.plain)._probe("plain")
            TextEditor(text: .constant("B")).textEditorStyle(.automatic)._probe("automatic")
        })
        #expect(r.probeFrames["plain"] != nil && r.probeFrames["automatic"] != nil)
    }

    @Test func customSplitStyleWrapsTheStandardSplitView() {
        let r = runtime(NavigationSplitView {
            Text("Sidebar")
        } detail: {
            Text("Detail")._probe("detail")
        }.navigationSplitViewStyle(BannerSplit()))
        #expect(r.probeFrames["split-banner"] != nil)
        #expect(r.probeFrames["split-body"] != nil)
        #expect(r.probeFrames["detail"] != nil)
    }

    @Test func systemSplitStylesKeepTheSplitView() {
        let r = runtime(NavigationSplitView {
            Text("Sidebar")
        } detail: {
            Text("Detail")._probe("detail")
        }.navigationSplitViewStyle(.balanced))
        #expect(r.probeFrames["detail"] != nil)
    }
}
#endif
