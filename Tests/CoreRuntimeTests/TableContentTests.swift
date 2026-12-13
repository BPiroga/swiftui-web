// Table content as typed content: the row builder's tuples, conditionals, collections,
// sections, groups and disclosure rows; the row modifiers; the column builder's tuples,
// conditionals, collections and unsortable columns in a table that sorts.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TableContentTests {
    typealias Fruit = TableTests.Fruit
    static let fruits = TableTests.fruits

    struct Tree: Identifiable { let id: Int; var children: [Tree]? }

    private func rows<C: TableRowContent>(@TableRowBuilder<Fruit> _ content: () -> C) -> C where C.TableRowValue == Fruit { content() }

    @TableRowBuilder<Fruit>
    private func picked(_ all: Bool) -> some TableRowContent<Fruit> {
        if all { ForEach(Self.fruits) } else { TableRow(Self.fruits[0]) }
        if all { TableRow(Self.fruits[2]) }
    }

    @TableRowBuilder<Fruit>
    private func sections() -> some TableRowContent<Fruit> {
        Section("Red") {
            ForEach(Self.fruits.filter { $0.color == "Red" }) { TableRow($0) }
        }
        Section {
            TableRow(Self.fruits[1])
        } header: {
            Text("Yellow")
        }
        Group {
            TableRow(Self.fruits[0])
        }
    }

    @TableColumnBuilder<Fruit, KeyPathComparator<Fruit>>
    private func sortedColumns(_ withCount: Bool) -> some TableColumnContent<Fruit, KeyPathComparator<Fruit>> {
        TableColumn("Name", value: \.name)
        TableColumn("Color") { (fruit: Fruit) in Text(fruit.color) }
        if withCount {
            TableColumn("Count", value: \.count) { (fruit: Fruit) in Text("\(fruit.count)") }
        }
        TableColumnForEach(["A", "B"], id: \.self) { key in
            TableColumn(key) { (_: Fruit) in Text(key) }
        }
    }

    @TableColumnBuilder<Fruit, Never>
    private func either(_ byName: Bool) -> some TableColumnContent<Fruit, Never> {
        if byName {
            TableColumn("Name", value: \.name)
        } else {
            TableColumn("Color") { (fruit: Fruit) in Text(fruit.color) }
        }
    }

    /// The row builder makes a tuple of its pieces, each piece's rows in order.
    @Test func rowBuilderMakesTuplesOfItsPieces() {
        let pair: TupleTableRowContent<Fruit, (TableRow<Fruit>, TableRow<Fruit>)> = rows {
            TableRow(Self.fruits[2])
            TableRow(Self.fruits[0])
        }
        #expect(pair.value.0.value.id == 3 && pair.value.1.value.id == 1)
        #expect(_tableRows(pair).map(\.value.id) == [3, 1])
        // `if`/`else` and `if` alone: a conditional and an optional.
        #expect(_tableRows(picked(true)).map(\.value.id) == [1, 2, 3, 3])
        #expect(_tableRows(picked(false)).map(\.value.id) == [1])
        // A row for each element with no closure, and the collection of the content.
        let each = ForEach(Self.fruits)
        #expect(each.data.count == 3 && _tableRows(each).map(\.value.id) == [1, 2, 3])
    }

    /// Sections and groups place their rows in order; a section's header view makes no row.
    @Test func sectionsAndGroupsPlaceTheirRows() {
        #expect(_tableRows(sections()).map(\.value.id) == [1, 3, 2, 1])
        #expect(_tableRows(EmptyTableRowContent<Fruit>()).isEmpty)
        #expect(_tableRows(TableHeaderRowContent<Fruit, Text>(content: Text("Header"))).isEmpty)
        let collection = TableForEachContent(data: Self.fruits)
        #expect(collection.data.count == 3 && _tableRows(collection).map(\.value.id) == [1, 2, 3])
    }

    /// A disclosure row nests its content's rows under it; an outline group nests each element's
    /// children under it.
    @Test func disclosureRowsAndOutlineGroupsNest() {
        let row = DisclosureTableRow(Self.fruits[0]) {
            TableRow(Self.fruits[1])
            TableRow(Self.fruits[2])
        }
        let made = _tableRows(row)
        #expect(made.count == 1 && made[0].value.id == 1 && made[0].children?.map(\.value.id) == [2, 3] && made[0].isExpanded == nil)
        let tree = [Tree(id: 1, children: [Tree(id: 2, children: nil), Tree(id: 3, children: [])]), Tree(id: 4, children: nil)]
        let outline = _tableRows(TableOutlineGroupContent(data: tree, children: \.children))
        #expect(outline.map(\.value.id) == [1, 4])
        #expect(outline[0].children?.map(\.value.id) == [2, 3] && outline[0].children?[1].children?.isEmpty == true && outline[1].children == nil)
    }

    /// Row modifiers wrap the rows' cells (a context menu, a drag) or keep them from being
    /// selected; the item provider and insertion are recorded.
    @Test func rowModifiersDecorateTheirRows() {
        let decorated = _tableRows(rows {
            TableRow(Self.fruits[0]).contextMenu { Text("Eat") }.selectionDisabled()
            TableRow(Self.fruits[1]).draggable("Banana")
            TableRow(Self.fruits[2]).itemProvider(nil).dropDestination(for: String.self) { _ in }
        })
        #expect(decorated.map(\.value.id) == [1, 2, 3])
        #expect(decorated[0]._decoration.cells.count == 1 && !decorated[0]._decoration.selectable)
        #expect(decorated[1]._decoration.cells.count == 1 && decorated[1]._decoration.selectable)
        #expect(decorated[2]._decoration.cells.count == 1)
        let insertable = TableForEachContent(data: Self.fruits).onInsert(of: []) { _, _ in }
        #expect(insertable.data.count == 3 && _tableRows(insertable).count == 3)
        #expect(_tableRows(TableRow(Self.fruits[0]).selectionDisabled(false))[0]._decoration.selectable)
    }

    /// A disclosure row in a table: its chevron sets the expansion binding, which shows the
    /// nested row; a row whose selection is disabled ignores a press.
    @Test func disclosureRowsExpandAndDisabledRowsStayUnselected() {
        let box = _DisclosureBox()
        let r = Runtime()
        r.mount(_DisclosureFruits(box: box))
        r.layout(in: CGSize(width: 360, height: 220))
        #expect(r.probeFrames["d1"]?.minY == 37 && r.probeFrames["d2"] == nil && r.probeFrames["d3"]?.minY == 61)
        r.pointerDown(at: CGPoint(x: 19, y: 45)); r.pointerUp(at: CGPoint(x: 19, y: 45))
        #expect(box.isOpen)
        r.layout(in: CGSize(width: 360, height: 220))
        #expect(r.probeFrames["d2"]?.minY == 61 && r.probeFrames["d3"]?.minY == 85)
        r.pointerDown(at: CGPoint(x: 200, y: 93)); r.pointerUp(at: CGPoint(x: 200, y: 93))
        #expect(box.selection == nil)
        r.pointerDown(at: CGPoint(x: 200, y: 69)); r.pointerUp(at: CGPoint(x: 200, y: 69))
        #expect(box.selection == 2)
    }

    /// Keys step over a row whose selection is disabled to the nearest enabled row, in both
    /// directions and for Home and End (#798).
    @Test func keysStepOverSelectionDisabledRows() {
        let box = _DisclosureBox()
        let r = Runtime()
        r.mount(Table(of: TableTests.Fruit.self, selection: Binding(get: { box.selection }, set: { box.selection = $0 })) {
            TableColumn("Name") { Text($0.name) }
        } rows: {
            TableRow(TableTests.fruits[0])
            TableRow(TableTests.fruits[1]).selectionDisabled()
            TableRow(TableTests.fruits[2])
        })
        r.layout(in: CGSize(width: 360, height: 220))
        r.pointerDown(at: CGPoint(x: 200, y: 45)); r.pointerUp(at: CGPoint(x: 200, y: 45))
        #expect(box.selection == 1)
        #expect(r.keyDown(KeyEvent(key: .downArrow)) && box.selection == 3)
        #expect(r.keyDown(KeyEvent(key: .downArrow)) && box.selection == 3)
        #expect(r.keyDown(KeyEvent(key: .upArrow)) && box.selection == 1)
        #expect(r.keyDown(KeyEvent(key: .upArrow)) && box.selection == 1)
        #expect(r.keyDown(KeyEvent(key: .end)) && box.selection == 3)
        #expect(r.keyDown(KeyEvent(key: .home)) && box.selection == 1)
    }

    /// The column builder makes a tuple of its pieces; an unsortable column takes a sorting
    /// table's comparator type, and a key-path column in a table that doesn't sort is unsortable.
    @Test func columnBuilderMakesTuplesOfItsPieces() {
        #expect(_tableColumns(sortedColumns(true)).map(\.title) == ["Name", "Color", "Count", "A", "B"])
        #expect(_tableColumns(sortedColumns(false)).map(\.title) == ["Name", "Color", "A", "B"])
        #expect(_tableColumns(either(true)).map(\.title) == ["Name"] && _tableColumns(either(false)).map(\.title) == ["Color"])
        let unsorted: TableColumn<Fruit, Never, Text, Text> = TableColumnBuilder<Fruit, Never>.buildExpression(TableColumn("Name", value: \.name))
        #expect(unsorted._column.title == "Name")
        let limited = TableColumnBuilder<Fruit, Never>.buildLimitedAvailability(TableColumn("Color") { (fruit: Fruit) in Text(fruit.color) })
        #expect(_tableColumns(limited).map(\.title) == ["Color"])
        let each: TableColumnForEach<[Fruit], Int, Fruit, Never, TableColumn<Fruit, Never, Text, Text>> = TableColumnForEach(Self.fruits) { (fruit: Fruit) in TableColumn(fruit.name) { (_: Fruit) in Text(fruit.color) } }
        #expect(each.data.count == 3 && each.content(Self.fruits[1])._column.title == "Banana")
        #expect(_tableColumns(Optional<TableColumn<Fruit, Never, Text, Text>>.none).isEmpty)
    }
}

@Observable @MainActor final class _DisclosureBox {
    var isOpen = false
    var selection: Int?
}

/// A disclosure row with an expansion binding over a row, then a row that can't be selected.
struct _DisclosureFruits: View {
    let box: _DisclosureBox
    var body: some View {
        Table(of: TableTests.Fruit.self, selection: Binding(get: { box.selection }, set: { box.selection = $0 })) {
            TableColumn("Name") { Text($0.name)._probe("d\($0.id)") }
        } rows: {
            DisclosureTableRow(TableTests.fruits[0], isExpanded: Binding(get: { box.isOpen }, set: { box.isOpen = $0 })) {
                TableRow(TableTests.fruits[1])
            }
            TableRow(TableTests.fruits[2]).selectionDisabled()
        }
    }
}
#endif
