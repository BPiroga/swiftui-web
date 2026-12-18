// An outline group of table rows nests each element's children under its row; a container
// reading sections finds each section's actions on it; a content toolbar and a widget's
// background task keep what they modify (List.swift, Subviews.swift, TabCustomization.swift,
// WidgetKit's Widgets.swift).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WidgetKit

#if !os(WASI)
private struct Node: Identifiable { let id: Int; var children: [Node]? }

private struct WeeklyProvider: TimelineProvider {
    struct Entry: TimelineEntry { let date: Date }
    func placeholder(in context: Context) -> Entry { Entry(date: Date(timeIntervalSince1970: 0)) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(placeholder(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

@Suite @MainActor struct OutlineRowsAndSectionActionsTests {
    @Test func anOutlineGroupOfTableRowsNestsChildren() {
        let tree = [Node(id: 1, children: [Node(id: 2, children: nil), Node(id: 3, children: [Node(id: 5, children: nil)])]), Node(id: 4, children: nil)]
        let rows = _tableRows(OutlineGroup(tree, children: \.children))
        #expect(rows.map(\.value.id) == [1, 4])
        #expect(rows[0].children?.map(\.value.id) == [2, 3])
        #expect(rows[0].children?[1].children?.map(\.value.id) == [5])
        #expect(rows[0].children?[0].children == nil && rows[1].children == nil)
        // In a table's row builder, beside other rows.
        let built = _tableRows(_rows {
            TableRow(Node(id: 9, children: nil))
            OutlineGroup(tree, children: \.children)
        })
        #expect(built.map(\.value.id) == [9, 1, 4])
    }

    private func _rows<C: TableRowContent>(@TableRowBuilder<Node> _ content: () -> C) -> C where C.TableRowValue == Node { content() }

    @Test func anOutlineGroupOfViewsStillListsItsRows() {
        let runtime = Runtime()
        runtime.mount(List { OutlineGroup([Node(id: 1, children: nil), Node(id: 2, children: nil)], children: \.children) { Text("Row \($0.id)") } })
        runtime.layout(in: CGSize(width: 320, height: 480))
        let labels = runtime.semanticsTree().compactMap(\.label)
        #expect(labels.contains("Row 1") && labels.contains("Row 2"))
    }

    @Test func aSectionCarriesItsActions() {
        let view = TupleView((
            Section("Inbox") { Text("a") }.sectionActions { Button("Mark All Read") {} },
            Section("Sent") { Text("b") },
            Text("loose").sectionActions { Text("after") }
        ))
        let sections = _Subviews.sections(of: view)
        #expect(sections.count == 3)
        #expect(sections[0].actions.content != nil && sections[0].content.count == 1)
        #expect(sections[1].actions.content == nil)
        // A view that is not a section keeps its actions after it.
        #expect(sections[2].content.count == 2 && sections[2].actions.content == nil)

        let runtime = Runtime()
        runtime.mount(VStack { ForEach(sections: view) { section in section.actions } })
        runtime.layout(in: CGSize(width: 320, height: 480))
        #expect(runtime.semanticsTree().contains { $0.role == .button && $0.label == "Mark All Read" })
    }

    @Test func aContentToolbarAndAWidgetBackgroundTaskKeepWhatTheyModify() throws {
        #expect(ContentToolbarPlacement.tabViewSidebar == .tabViewSidebar)
        let runtime = Runtime()
        runtime.mount(TabView { Tab("Home", systemImage: "house") { Text("Home") } }
            .contentToolbar(for: .tabViewSidebar) { Button("Disconnect") {} })
        runtime.layout(in: CGSize(width: 320, height: 480))
        #expect(runtime.semanticsTree().contains { $0.label == "Home" })

        let widget = StaticConfiguration(kind: "Weekly", provider: WeeklyProvider()) { _ in Text("Week") }
            .configurationDisplayName("Weekly")
            .backgroundTask(.urlSession) { _ in }
        #expect(try #require(widget._widgetInfo).displayName == "Weekly")
    }
}
#endif
