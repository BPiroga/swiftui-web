// Text.Layout's character indices and slices, and Text.LayoutKey, which gathers each text view's
// lines and runs for a view that places things beside the text.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
/// Fills each run's bounds in a colour that encodes how many characters it shows (16 green
/// levels a character).
private struct CharacterBoxRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for run in layout.flatMap(\.self) {
            let count = run.characterIndices.count
            context.fill(Rectangle().path(in: run.typographicBounds.rect), with: .style(Color(red: 1, green: Double(count * 16) / 255, blue: 0)))
        }
    }
}

@Suite @MainActor struct TextLayoutKeyTests {
    private func commands<V: View>(_ view: V) -> [String] {
        let renderer = HeadlessRenderer(size: CGSize(width: 300, height: 100), textEngine: MonospaceTextEngine())
        renderer.mount(view)
        return renderer.renderFrame().commands.map(\.description)
    }

    @Test func runsReportTheCharactersTheyShow() {
        let painted = commands((Text("abc") + Text("de").bold()).textRenderer(CharacterBoxRenderer()))
        #expect(painted.contains { $0.hasSuffix("#FF3000") } && painted.contains { $0.hasSuffix("#FF2000") }, "\(painted)")
    }

    @Test func characterIndicesCompareAndStride() {
        let first = Text.Layout.CharacterIndex(2)
        #expect(first < first.advanced(by: 3))
        #expect(first.distance(to: first.advanced(by: 3)) == 3)
        #expect(Array(first..<first.advanced(by: 2)).count == 2)
        #expect(Text.Layout.TypographicBounds().width == 0)
    }

    @Test func theLayoutKeyGathersEveryTextView() {
        let view = VStack(spacing: 0) {
            Text("Hello")
            Text("World!")
        }
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            let characters = layouts.flatMap { $0.layout.flatMap(\.self) }.flatMap(\.characterIndices).count
            Color(red: 0, green: 1, blue: 0).frame(width: CGFloat(layouts.count * 7), height: CGFloat(characters))
        }
        let painted = commands(view)
        #expect(painted.contains { $0.hasPrefix("fillRect(") && $0.contains(", 14, 11) #00FF00") }, "\(painted)")
    }
}
#endif
