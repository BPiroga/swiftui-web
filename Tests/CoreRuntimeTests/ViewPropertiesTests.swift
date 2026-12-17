// Properties apps read and set on views and renderers: a Canvas's renderer, opacity, colour
// mode, asynchronous flag and symbols; an ImageRenderer's dynamic range and observation flag;
// a TextSelection's affinity and hashing.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ViewPropertiesTests {
    /// A canvas's properties read back what it was made with, and a renderer set through the
    /// property is the one that draws.
    @Test func canvasPropertiesReadAndWrite() {
        var canvas = Canvas(opaque: true, colorMode: .linear, rendersAsynchronously: true) { context, _ in
            context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.red))
        } symbols: {
            Color.blue.tag(1)
        }
        #expect(canvas.isOpaque && canvas.colorMode == .linear && canvas.rendersAsynchronously)
        canvas.isOpaque = false
        canvas.colorMode = .extendedLinear
        canvas.rendersAsynchronously = false
        #expect(!canvas.isOpaque && canvas.colorMode == .extendedLinear && !canvas.rendersAsynchronously)
        canvas.renderer = { context, _ in
            context.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 20)), with: .color(.green))
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(canvas.frame(width: 100, height: 60))
        runtime.layout(in: CGSize(width: 200, height: 100))
        let commands = runtime.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("fillPath(5 elements) #34C759") }, "\(commands)")
        #expect(!commands.contains { $0.hasPrefix("fillPath(5 elements) #FF383C") }, "\(commands)")
    }

    @Test func imageRendererOptions() {
        let renderer = ImageRenderer(content: Color.red.frame(width: 10, height: 10))
        #expect(renderer.allowedDynamicRange == .standard && renderer.isObservationEnabled)
        renderer.allowedDynamicRange = .high
        renderer.isObservationEnabled = false
        #expect(renderer.allowedDynamicRange == .high && !renderer.isObservationEnabled)
    }

    @Test func textSelectionAffinityAndHashing() {
        let text = "hello"
        var selection = TextSelection(insertionPoint: text.startIndex)
        #expect(selection.affinity == .automatic)
        selection.affinity = .upstream
        let again = TextSelection(insertionPoint: text.startIndex)
        #expect(selection != again)
        #expect(Set([again, again, TextSelection(range: text.startIndex..<text.endIndex)]).count == 2)
    }

    /// A hidden thumb leaves the track and fill but draws no knob; the bar, picker, search and
    /// gesture modifiers build and keep the view.
    @Test func sliderThumbAndBarOptions() {
        func draw(_ view: some View) -> [String] {
            let runtime = Runtime()
            runtime.textEngine = RecordedTextEngine(entries: [:])
            runtime.mount(view.frame(width: 200, height: 40))
            runtime.layout(in: CGSize(width: 200, height: 40))
            return runtime.render(scale: 2).commands.map(\.description)
        }
        let shown = draw(Slider(value: .constant(0.5)) { Text("Level") }.labelsHidden())
        let hidden = draw(Slider(value: .constant(0.5)) { Text("Level") }.labelsHidden().sliderThumbVisibility(.hidden))
        #expect(hidden.count < shown.count, "\(shown) vs \(hidden)")
        #expect(draw(Slider(value: .constant(0.5)).sliderThumbVisibility(.visible)) == draw(Slider(value: .constant(0.5))))

        let plain = draw(Color.blue)
        #expect(draw(Color.blue.toolbarColorScheme(.dark, for: .navigationBar).toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .searchDictationBehavior(.inline(activation: .onSelect)).defersSystemGestures(on: .bottom).pickerStyle(.wheel)) == plain)
        #expect(TextInputDictationBehavior.inline(activation: .onLook) != .inline(activation: .onSelect))
        #expect(TextInputDictationBehavior.automatic != .preventDictation)
    }
}
#endif
