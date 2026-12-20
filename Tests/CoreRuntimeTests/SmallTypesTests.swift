// Small API shapes: GestureState's reset-transaction and nil-starting forms, PreviewPlatform,
// InsetTableStyle and hashable simultaneous gesture values.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class TableStyleLog { var style: _TableAppearance? }

private struct TableStyleProbe: View {
    let log: TableStyleLog
    @Environment(\._tableStyle) private var style
    var body: some View {
        log.style = style
        return Color.clear
    }
}

private struct PhonePreviews: PreviewProvider {
    static var previews: some View { Text("Phone") }
    static var platform: PreviewPlatform? { .iOS }
}

private struct AnyPreviews: PreviewProvider {
    static var previews: some View { Text("Any") }
}

@MainActor private final class Seen { var lineLimit: Int?? }

private struct LineLimitProbe: View {
    let seen: Seen
    @Environment(\.lineLimit) private var lineLimit
    var body: some View {
        seen.lineLimit = .some(lineLimit)
        return Color.clear
    }
}

@Suite @MainActor struct SmallTypesTests {
    @Test func gestureStateResetTransactions() {
        let animated = GestureState(wrappedValue: 3, resetTransaction: Transaction(animation: .default))
        var transaction = Transaction()
        animated.resetTransaction?(3, &transaction)
        #expect(animated.wrappedValue == 3 && transaction.animation != nil)
        let initial = GestureState(initialValue: 4, resetTransaction: Transaction())
        #expect(initial.wrappedValue == 4)
        let empty = GestureState<CGSize?>()
        #expect(empty.wrappedValue == nil && empty.resetValue == nil)
        let closure = GestureState<Int?>(reset: { _, transaction in transaction.disablesAnimations = true })
        var plain = Transaction()
        closure.resetTransaction?(nil, &plain)
        #expect(closure.wrappedValue == nil && plain.disablesAnimations)
    }

    @Test func previewPlatformsAreHints() {
        #expect(PhonePreviews.platform == .iOS)
        #expect(AnyPreviews.platform == nil)
        #expect(Set<PreviewPlatform>([.iOS, .macOS, .tvOS, .watchOS, .iOS]).count == 4)
    }

    @Test func insetTableStyleSetsTheInsetStyle() {
        let log = TableStyleLog()
        let runtime = Runtime()
        runtime.mount(VStack {
            TableStyleProbe(log: log).tableStyle(InsetTableStyle(alternatesRowBackgrounds: false))
        })
        runtime.layout(in: CGSize(width: 100, height: 100))
        #expect(log.style == _TableAppearance.inset(alternatesRowBackgrounds: false))
        let banded = TableStyleLog()
        let second = Runtime()
        second.mount(TableStyleProbe(log: banded).tableStyle(InsetTableStyle()))
        second.layout(in: CGSize(width: 100, height: 100))
        #expect(banded.style == _TableAppearance.inset)
    }

    /// Scene commands can be taken out or replaced; a scene's transformEnvironment reaches the
    /// windows' roots; DefaultToolbarItem adds no item; TypedPayloadError is hashable.
    @Test func sceneCommandsEnvironmentAndSystemItems() {
        let base = WindowGroup { Color.clear }.commands { CommandMenu("Edit A") { Button("x") {} } }
        let removed = base.commandsRemoved()
        #expect(type(of: removed)._windows(of: removed).first?.commands.isEmpty == true)
        let replaced = base.commandsReplaced { CommandMenu("Edit B") { Button("y") {} } }
        #expect(type(of: replaced)._windows(of: replaced).first?.commands.map(\.title) == ["Edit B"])
        let seen = Seen()
        let scene = WindowGroup { LineLimitProbe(seen: seen) }
            .transformEnvironment(\.lineLimit) { $0 = ($0 ?? 0) + 3 }
            .persistentSystemOverlays(.hidden)
        let runtime = Runtime()
        runtime.installWindows(type(of: scene)._windows(of: scene))
        runtime.mount(type(of: scene)._windows(of: scene)[0].make(nil))
        runtime.layout(in: CGSize(width: 100, height: 100))
        #expect(seen.lineLimit == .some(3))
        #expect(DefaultToolbarItem(kind: .search, placement: .bottomBar)._toolbarItems.isEmpty)
        #expect(ToolbarDefaultItemKind.search != .title)
        #expect(Set<NSUserActivity.TypedPayloadError>([.invalidContent, .encodingError, .invalidContent]).count == 2)
    }

    @Test func simultaneousValuesAreHashable() {
        typealias Both = SimultaneousGesture<LongPressGesture, LongPressGesture>
        let values: Set<Both.Value> = [Both.Value(first: true, second: nil), Both.Value(first: true, second: nil), Both.Value(first: nil, second: false)]
        #expect(values.count == 2)
        #expect(Both.Value(first: true, second: false) == Both.Value(first: true, second: false))
    }
}
#endif
