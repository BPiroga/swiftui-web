import Testing
import WebGraphics
@testable import SwiftUIWebCore

/// A presented screen that focuses its field as it appears (a composer ready to type in).
@Suite @MainActor struct PresentedFocusTests {
    struct Bar: View {
        @Binding var text: String
        let focus: FocusState<Bool>.Binding
        var body: some View { HStack { TextField("Question", text: $text, axis: .vertical).focused(focus).lineLimit(1...5) } }
    }
    struct Composer: View {
        @State private var text = ""
        @FocusState private var composing: Bool
        var body: some View {
            NavigationStack {
                ScrollView { Text(composing ? "composing" : "idle") }
                    .safeAreaBar(edge: .bottom) { Bar(text: $text, focus: $composing) }
                    .onAppear { composing = true }
            }
        }
    }
    struct Screen: View {
        @State private var shown = false
        var body: some View { Button { shown = true } label: { Color.blue.frame(width: 100, height: 44) }.sheet(isPresented: $shown) { Composer() } }
    }

    @Test func aFieldFocusedAsItsSheetAppearsKeepsTheFocus() {
        for profile in [PlatformProfile.iOS, .iPhone] {
            let runtime = Runtime()
            let size = CGSize(width: 402, height: 874)
            runtime.hostPlatformProfile = profile; runtime.mount(Screen())
            runtime.layout(in: size)
            let button = runtime.interactiveNodes[0].frameInRoot
            runtime.pointerDown(at: CGPoint(x: button.midX, y: button.midY), type: .touch, time: 0)
            runtime.pointerUp(at: CGPoint(x: button.midX, y: button.midY), time: 0.05)
            for _ in 1...80 { _ = runtime.advanceFrame(elapsed: 1.0 / 60); runtime.layout(in: size) }
            #expect(runtime.focusedTextFieldIdentifier != nil)
        }
    }
}
