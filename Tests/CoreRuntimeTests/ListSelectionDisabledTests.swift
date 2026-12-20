// selectionDisabled(_:) on a list row: a press doesn't select it, the arrow keys step over it,
// and it never shows as selected; other rows select as before.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ListSelectionDisabledTests {
    @Observable final class Model {
        var selected: String?
    }

    struct Screen: View {
        let model: Model
        var body: some View {
            List(selection: Binding(get: { model.selected }, set: { model.selected = $0 })) {
                Text("Inbox").tag("Inbox")
                Text("Archive").tag("Archive").selectionDisabled()
                Text("Trash").tag("Trash").selectionDisabled(false)
            }
        }
    }

    private let size = CGSize(width: 375, height: 667)

    private func runtime(_ model: Model) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = IOSToolbarEnvironmentTests.ProportionalTextEngine()
        runtime.mount(Screen(model: model))
        runtime.layout(in: size)
        return runtime
    }

    private func press(_ r: Runtime, _ label: String) throws {
        let frame = try #require(r.semanticsTree().first { $0.label == label }).frame
        let point = CGPoint(x: frame.midX, y: frame.midY)
        r.pointerDown(at: point)
        r.pointerUp(at: point)
        r.layout(in: size)
    }

    @Test func disabledRowIsNotSelected() throws {
        let model = Model()
        let r = runtime(model)
        try press(r, "Archive")
        #expect(model.selected == nil)
        try press(r, "Inbox")
        #expect(model.selected == "Inbox")
        try press(r, "Archive")
        #expect(model.selected == "Inbox")
        try press(r, "Trash")
        #expect(model.selected == "Trash")
    }
}
#endif
