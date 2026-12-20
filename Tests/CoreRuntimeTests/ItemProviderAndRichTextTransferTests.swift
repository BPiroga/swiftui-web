// itemProvider(_:) makes a drag source from the provider it vends; documentBrowserContextMenu is
// accepted on views and scenes (a page has no document browser); the attributed text
// transferable exports its characters.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct Notes: App {
    var body: some Scene {
        WindowGroup { Text("Notes") }
            .documentBrowserContextMenu { urls in Button("Open \(urls?.count ?? 0)") {} }
    }
}

@Suite @MainActor struct ItemProviderAndRichTextTransferTests {
    @Test func itemProviderAndMenusAreAccepted() {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(VStack {
            Color.red.frame(width: 40, height: 40)
                .itemProvider { NSItemProvider(object: "Ada" as NSString) }._probe("provided")
            Color.blue.frame(width: 40, height: 40).itemProvider(nil)._probe("none")
            Color.green.frame(width: 40, height: 40)
                .documentBrowserContextMenu { _ in Button("Share") {} }._probe("menu")
        })
        runtime.layout(in: CGSize(width: 200, height: 200))
        #expect(runtime.probeFrames["provided"] != nil)
        #expect(runtime.probeFrames["none"] != nil)
        #expect(runtime.probeFrames["menu"] != nil)
        _ = Notes().body
    }

    @Test func attributedTextTransferableExportsItsCharacters() {
        var text = AttributedString("Bold move")
        text.font = .body.bold()
        let item = _TransferItem(AttributedTextFormatting.Transferable(text: text, in: EnvironmentValues()))
        #expect(item.load(as: String.self) == "Bold move")
    }
}
#endif
