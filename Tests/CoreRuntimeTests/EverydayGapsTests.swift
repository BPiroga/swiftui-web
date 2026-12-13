// The everyday API Apple's SDK has and apps reach for: the gesture `updating` returns, an
// asymmetric transition type, type-erased scroll target behaviors and their properties, the
// scroll position's offsets, focused observable objects, a publisher's subscription view and
// the control options (dialog severity, button sizing, palette selection, page index style).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebCombine

#if !os(WASI)
@MainActor private final class GapsLog { var seen: [String] = [] }

private final class Editor: ObservableObject {
    @Published var title: String
    init(_ title: String) { self.title = title }
}

private struct EditorWatcher: View {
    @FocusedObject private var editor: Editor?
    let log: GapsLog
    var body: some View {
        let _ = log.seen.append("editor=\(editor?.title ?? "none") binding=\($editor.map { _ in "yes" } ?? "no")")
        return Text("Hi")
    }
}

private struct Dragging: View {
    @GestureState private var offset: CGFloat = 0
    var gesture: GestureStateGesture<DragGesture, CGFloat> {
        DragGesture().updating($offset) { value, state, _ in state = value.translation.width }
    }
    var body: some View { Color.red.gesture(gesture) }
}

private struct OptionsReader: View {
    @Environment(\.buttonSizing) private var sizing
    @Environment(\.dialogSeverity) private var severity
    @Environment(\.paletteSelectionEffect) private var palette
    @Environment(\.pageIndexBackground) private var index
    let log: GapsLog
    var body: some View {
        let _ = log.seen.append([
            sizing == .flexible ? "flexible" : "other",
            severity == .critical ? "critical" : "other",
            palette == .symbolVariant(.slash) ? "slash" : "other",
            index == .always ? "always" : "other",
        ].joined(separator: " "))
        return Text("Hi")
    }
}

@Suite @MainActor struct EverydayGapsTests {
    @Test func updatingReturnsAGestureStateGesture() {
        let state = GestureState(initialValue: 0)
        let gesture = GestureStateGesture(base: TapGesture(), state: state) { _, value, _ in value += 1 }
        let typed: GestureStateGesture<TapGesture, Int> = gesture
        #expect(typed.state.wrappedValue == 0)
        _ = Dragging().gesture
    }

    @Test func asymmetricTransitionsInsertAndRemoveDifferently() {
        let move = AsymmetricTransition(insertion: MoveTransition(edge: .leading), removal: OpacityTransition())
        #expect(type(of: move).properties.hasMotion)
        #expect(!AsymmetricTransition<OpacityTransition, IdentityTransition>.properties.hasMotion)
        guard case .asymmetric(.move(.leading), .opacity) = AnyTransition(move).kind else {
            Issue.record("expected a move in and a fade out")
            return
        }
        let runtime = Runtime()
        runtime.mount(Text("Hi").transition(move))
        runtime.layout(in: CGSize(width: 100, height: 40))
    }

    @Test func scrollPositionsKeepTheirOffsets() {
        let x = ScrollPosition(idType: Int.self, x: 12)
        #expect(x.x == 12 && x.y == nil && x.point == nil)
        let both = ScrollPosition(idType: String.self, x: 3, y: 4)
        #expect(both.point == CGPoint(x: 3, y: 4) && both.x == 3 && both.y == 4)
        #expect(ScrollPosition(idType: Int.self, y: 9).y == 9)
        #expect(ScrollPosition(idType: Int.self) == ScrollPosition())
    }

    @Test func typeErasedScrollBehaviorsKeepTheirTargets() {
        let context = ScrollTargetBehaviorPropertiesContext(axes: .horizontal, environment: EnvironmentValues())
        #expect(AnyScrollTargetBehavior(.paging).properties(context: context).limitsScrolls)
        #expect(!AnyScrollTargetBehavior(.viewAligned).properties(context: context).limitsScrolls)
        #expect(AnyScrollTargetBehavior(.paging).base is PagingScrollTargetBehavior)
        let runtime = Runtime()
        runtime.mount(ScrollView(.horizontal) { Text("Hi") }
            .scrollTargetBehavior(AnyScrollTargetBehavior(.paging))
            .scrollInputBehavior(.disabled, for: .look(axes: .vertical)))
        runtime.layout(in: CGSize(width: 100, height: 40))
    }

    @Test func focusedObjectsReadTheSceneOrTheFocusedView() {
        let log = GapsLog()
        let scene = Editor("scene"), first = Editor("one")
        let runtime = Runtime()
        runtime.mount(VStack {
            EditorWatcher(log: log)
            Button("One") {}.focusedObject(first)
        }.focusedSceneObject(scene))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "editor=scene binding=yes")
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "editor=one binding=yes")
        // A change to the focused object updates the view that reads it.
        first.title = "renamed"
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "editor=renamed binding=yes")
    }

    @Test func subscriptionViewsRunTheirAction() {
        let subject = PassthroughSubject<Int, Never>()
        let log = GapsLog()
        let runtime = Runtime()
        runtime.mount(SubscriptionView(content: Text("Hi"), publisher: subject) { log.seen.append("got \($0)") })
        runtime.layout(in: CGSize(width: 100, height: 40))
        subject.send(4)
        #expect(log.seen == ["got 4"])
    }

    @Test func controlOptionsReachTheEnvironment() {
        let log = GapsLog()
        let runtime = Runtime()
        runtime.mount(OptionsReader(log: log)
            .buttonSizing(.flexible)
            .dialogSeverity(.critical)
            .paletteSelectionEffect(.symbolVariant(.slash))
            .indexViewStyle(.page(backgroundDisplayMode: .always)))
        runtime.layout(in: CGSize(width: 100, height: 40))
        #expect(log.seen.last == "flexible critical slash always")
        #expect(PageIndexViewStyle.page.backgroundDisplayMode == .automatic)
        #expect(PaletteSelectionEffect.symbolVariant(.slash) != .custom)
    }
}
#endif
