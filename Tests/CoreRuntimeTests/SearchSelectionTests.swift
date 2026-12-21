// searchSelection(_:) hands the search field a selection binding: the environment carries it to
// the searchable view, and the search still draws its field.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class SelectionLog { var sawBinding = false }

private struct Probe: View {
    let log: SelectionLog
    @Environment(\._searchSelection) private var selection
    var body: some View {
        log.sawBinding = selection != nil
        return Color.clear.frame(width: 10, height: 10)
    }
}

@Suite @MainActor struct SearchSelectionTests {
    @Test func searchSelectionReachesTheSearchField() {
        let log = SelectionLog()
        var query = "kiwi"
        var selection: TextSelection? = nil
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = IOSToolbarEnvironmentTests.ProportionalTextEngine()
        runtime.mount(NavigationStack {
            List {
                Text("Kiwi")
                Probe(log: log)
            }
                .navigationTitle("Fruit")
                .searchable(text: Binding(get: { query }, set: { query = $0 }), prompt: "Find fruit")
                .searchSelection(Binding(get: { selection }, set: { selection = $0 }))
        })
        runtime.layout(in: CGSize(width: 375, height: 667))
        #expect(log.sawBinding)
        #expect(runtime.semanticsTree().contains { $0.textInput != nil })
        _ = selection
    }
}
#endif
