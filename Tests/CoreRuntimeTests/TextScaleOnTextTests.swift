// Text.textScale(_:isEnabled:) returns a Text and draws as the view modifier does.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TextScaleOnTextTests {
    private func commands<V: View>(_ view: V) -> [String] {
        let renderer = HeadlessRenderer(size: CGSize(width: 300, height: 100), textEngine: MonospaceTextEngine())
        renderer.mount(view)
        return renderer.renderFrame().commands.map(\.description)
    }

    @Test func theTextFormDrawsLikeTheViewModifier() {
        let onText: Text = Text("Hello").textScale(.secondary)
        let viaEnvironment = commands(Text("Hello").environment(\._textScale, .secondary))
        #expect(commands(onText) == viaEnvironment)
        #expect(commands(Text("Hello").textScale(.secondary, isEnabled: false)) == commands(Text("Hello")))
    }
}
#endif
