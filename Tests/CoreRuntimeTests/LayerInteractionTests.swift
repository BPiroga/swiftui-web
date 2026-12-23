// Views in a background or overlay take part like any others: a button in an overlay (a
// floating button over a list or a scroll view) takes presses and reads to assistive
// technology, and one in a background does where nothing in front covers it.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct LayerInteractionTests {
    final class Log { var events: [String] = [] }

    private let size = CGSize(width: 300, height: 300)

    private func runtime(_ view: some View) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func press(_ r: Runtime, _ point: CGPoint) {
        r.pointerDown(at: point)
        r.pointerUp(at: point)
        r.layout(in: size)
    }

    @Test func aButtonInAnOverlayOverAScrollViewTakesPresses() throws {
        let log = Log()
        let r = runtime(
            ScrollView { VStack { ForEach(0..<20, id: \.self) { Text("Row \($0)").frame(height: 40) } } }
                .overlay(alignment: .bottomTrailing) {
                    Button("Add") { log.events.append("add") }.frame(width: 60, height: 40)
                }
        )
        let add = try #require(r.semanticsTree().first { $0.label == "Add" })
        #expect(add.role == .button)
        press(r, CGPoint(x: add.frame.midX, y: add.frame.midY))
        #expect(log.events == ["add"])
    }

    @Test func aButtonInABackgroundTakesPressesWhereNothingCoversIt() throws {
        let log = Log()
        let r = runtime(
            Color.clear.frame(width: 200, height: 200)
                .background(alignment: .topLeading) { Button("Back") { log.events.append("back") }.frame(width: 80, height: 40) }
                .overlay(alignment: .bottomTrailing) { Button("Front") { log.events.append("front") }.frame(width: 80, height: 40) }
        )
        let back = try #require(r.semanticsTree().first { $0.label == "Back" })
        let front = try #require(r.semanticsTree().first { $0.label == "Front" })
        press(r, CGPoint(x: back.frame.midX, y: back.frame.midY))
        press(r, CGPoint(x: front.frame.midX, y: front.frame.midY))
        #expect(log.events == ["back", "front"])
    }
}
#endif
