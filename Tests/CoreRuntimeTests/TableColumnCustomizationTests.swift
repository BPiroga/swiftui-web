// Table column customization: the behavior set, the customization's visibility, order and
// Codable form, columns hidden by the customization or their default visibility, aligned cells
// and titles, a column whose divider doesn't drag, and columns sorted with a comparator.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TableColumnCustomizationTests {
    typealias Fruit = TableTests.Fruit
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    static let system11 = ResolvedFont(family: "system", size: 11, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("Apple", 35.0), ("Banana", 45.0), ("Cherry", 41.5), ("Red", 23.5), ("Yellow", 38.5), ("3", 8.5), ("12", 14.0), ("40", 16.5),
                              ("Name", 35.5), ("Color", 33.0), ("Count", 36.0)] {
            entries[RecordedTextEngine.key(font: Self.system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
            entries[RecordedTextEngine.key(font: Self.system11, width: nil, string: word)] = .init(width: width - 4, height: 13, firstBaseline: 10.5, lastBaseline: 10.5)
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 360, height: 220))
        return runtime
    }

    private func table(_ r: Runtime) -> TableNode { r.root.descendants(where: { $0 is TableNode }).first as! TableNode }
    private func label(_ r: Runtime) -> String? { r.semanticsTree().first { $0.role == .group }?.label }

    /// The x of the first drawn `title` in the header.
    private func titleX(_ r: Runtime, _ title: String) -> Double? {
        guard let line = r.render(scale: 2).commands.map(\.description).first(where: { $0.hasPrefix("drawText(\"\(title)\"") }),
              let at = line.range(of: " at ") else { return nil }
        return Double(line[at.upperBound...].prefix { $0 != "," })
    }

    @Test func behaviorsFormASet() {
        var behavior: TableColumnCustomizationBehavior = [.resize, .visibility]
        #expect(behavior.contains(.resize) && !behavior.contains(.reorder))
        #expect(behavior.insert(.reorder).inserted && behavior == .all)
        #expect(!behavior.insert(.reorder).inserted)
        #expect(behavior.remove(.resize) == .resize && behavior.remove(.resize) == nil)
        #expect(behavior.update(with: .visibility) == .visibility)
        #expect(behavior.union(.resize) == .all && behavior.intersection(.visibility) == .visibility)
        #expect(behavior.symmetricDifference(.all) == .resize)
        behavior.formIntersection(.reorder)
        #expect(behavior == .reorder)
        behavior.formSymmetricDifference(.all)
        #expect(behavior == [.resize, .visibility])
        behavior.formUnion(.reorder)
        #expect(behavior == .all && TableColumnCustomizationBehavior().isEmpty)
    }

    @Test func customizationKeepsVisibilityAndOrderAsCodable() throws {
        var customization = TableColumnCustomization<Fruit>()
        #expect(customization[visibility: "color"] == .automatic)
        customization[visibility: "color"] = .hidden
        customization[visibility: "count"] = .visible
        #expect(customization[visibility: "color"] == .hidden && customization != TableColumnCustomization<Fruit>())
        customization[visibility: "count"] = .automatic
        #expect(customization[visibility: "count"] == .automatic)
        let data = try JSONEncoder().encode(customization)
        let decoded = try JSONDecoder().decode(TableColumnCustomization<Fruit>.self, from: data)
        #expect(decoded == customization && decoded[visibility: "color"] == .hidden)
        var ordered = try JSONDecoder().decode(TableColumnCustomization<Fruit>.self, from: Data(#"{"visibility":{},"order":["count","name"]}"#.utf8))
        #expect(ordered.order == ["count", "name"])
        ordered.resetOrder()
        #expect(ordered == TableColumnCustomization<Fruit>())
        #expect(TableColumnAlignment.numeric(Locale.NumberingSystem("arab")) != .numeric && TableColumnAlignment.numeric.fraction == 1)
        #expect(TableColumnAlignment.automatic.fraction == 0 && TableColumnAlignment.center.fraction == 0.5)
    }

    @Test func customizationHidesShowsAndOrdersColumns() throws {
        // Count is hidden by default; the customization leaves the rest as declared.
        var customization = TableColumnCustomization<Fruit>()
        #expect(label(runtime(_CustomizedFruits(customization: customization))) == "Name, Color")
        // Showing Count and hiding Color.
        customization[visibility: "count"] = .visible
        customization[visibility: "color"] = .hidden
        let r = runtime(_CustomizedFruits(customization: customization))
        #expect(label(r) == "Name, Count")
        #expect(r.probeFrames["color1"] == nil && r.probeFrames["count1"] != nil)
        // A kept order puts the columns it names first.
        let ordered = try JSONDecoder().decode(TableColumnCustomization<Fruit>.self, from: Data(#"{"visibility":{"count":"visible"},"order":["count","color"]}"#.utf8))
        #expect(label(runtime(_CustomizedFruits(customization: ordered))) == "Count, Color, Name")
        // A table without a customization still leaves a column hidden by default out.
        #expect(label(runtime(Table(TableTests.fruits) {
            TableColumn("Name", value: \.name)
            TableColumn("Count") { Text("\($0.count)") }.defaultVisibility(.hidden)
        })) == "Name")
    }

    @Test func alignedCellsAndTitles() {
        let r = runtime(Table(TableTests.fruits) {
            TableColumn("Name", value: \.name)
            TableColumn("Color") { Text($0.color)._probe("color\($0.id)") }.alignment(.center)
            TableColumn("Count") { Text("\($0.count)")._probe("count\($0.id)") }.alignment(.numeric)
        })
        let frames = table(r).columnFrames
        let inset = PlatformMetrics.tableCellInset, trailing = PlatformMetrics.tableCellTrailingInset
        // The numeric column's cells end at the trailing inset; the centered ones sit mid-room.
        let countRoom = frames[2].maxX - trailing
        #expect(abs((r.probeFrames["count3"]?.maxX ?? 0) - countRoom) <= 0.5)
        #expect(abs((r.probeFrames["count1"]?.maxX ?? 0) - countRoom) <= 0.5)
        let colorMid = (frames[1].minX + inset + frames[1].maxX - trailing) / 2
        #expect(abs((r.probeFrames["color2"]?.midX ?? 0) - colorMid) <= 0.5)
        // Titles follow: the leading column's at 10 pt in, the others moved across.
        #expect(titleX(r, "Name") == 18)
        #expect((titleX(r, "Color") ?? 0) > frames[1].minX + 10)
        #expect((titleX(r, "Count") ?? 0) > (titleX(r, "Color") ?? 0) - frames[1].minX + frames[2].minX)
    }

    @Test func rightToLeftDigitsLineUpOnTheLeft() {
        // A numeric column of Arabic-Indic digits lines its cells up at the left edge; Latin
        // digits at the right, as a plain numeric column does.
        func countFrame(_ system: String) -> (cell: CGRect?, column: CGRect) {
            let r = runtime(Table(TableTests.fruits) {
                TableColumn("Name", value: \.name)
                TableColumn("Count") { Text("\($0.count)")._probe("count\($0.id)") }.alignment(.numeric(Locale.NumberingSystem(system)))
            })
            return (r.probeFrames["count1"], table(r).columnFrames[1])
        }
        let latin = countFrame("latn"), arabic = countFrame("arab")
        #expect(abs((latin.cell?.maxX ?? 0) - (latin.column.maxX - PlatformMetrics.tableCellTrailingInset)) <= 0.5)
        #expect(abs((arabic.cell?.minX ?? 0) - (arabic.column.minX + PlatformMetrics.tableCellInset)) <= 0.5)
        #expect(TableColumnAlignment.numeric(Locale.NumberingSystem("nkoo")).fraction == 0)
        #expect(TableColumnAlignment.numeric(Locale.NumberingSystem("latn")).fraction == 1)
    }

    @Test func aColumnWithoutResizeHasNoDivider() {
        func dragged(_ r: Runtime) -> [CGFloat] {
            let before = table(r).columnFrames.map(\.minX)
            let x = table(r).columnFrames[0].maxX + PlatformMetrics.tableIntercellSpacing - 1
            r.pointerDown(at: CGPoint(x: x, y: 14))
            r.pointerMoved(to: CGPoint(x: x + 30, y: 14))
            r.pointerUp(at: CGPoint(x: x + 30, y: 14))
            r.layout(in: CGSize(width: 360, height: 220))
            #expect(before.count == 2)
            return table(r).columnFrames.map(\.minX)
        }
        let resizable = runtime(Table(TableTests.fruits) {
            TableColumn("Name", value: \.name)
            TableColumn("Color", value: \.color)
        })
        let start = table(resizable).columnFrames[1].minX
        #expect(abs(dragged(resizable)[1] - (start + 30)) <= 0.5, "the pitch widened by 30, rounded")
        let fixed = runtime(Table(TableTests.fruits) {
            TableColumn("Name", value: \.name).disabledCustomizationBehavior(.resize)
            TableColumn("Color", value: \.color)
        })
        #expect(dragged(fixed)[1] == start)
    }

    @Test func columnsSortedWithAComparator() {
        let name: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn("Name", value: \.name, comparator: ComparableComparator<String>())
        #expect(name._column.keyPath == (\Fruit.name as PartialKeyPath<Fruit>))
        #expect(TableTests.fruits.sorted(using: name._column.makeComparator!(.reverse)).map(\.id) == [3, 2, 1])
        let color: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn(Text("Color"), value: \.color, comparator: ComparableComparator<String>()) {
            Text($0.color)
        }
        #expect(color._column.title == "Color")
        #expect(TableTests.fruits.sorted(using: color._column.makeComparator!(.forward)).map(\.id) == [1, 3, 2])
        // The column passes to the table like any sortable one.
        #expect(label(runtime(Table(TableTests.fruits, sortOrder: .constant([])) {
            TableColumn("Name", value: \.name, comparator: ComparableComparator<String>())
            TableColumn("Count", value: \.count) { Text("\($0.count)") }
        })) == "Name, Count")
    }
}

/// A table of fruits whose columns follow the given customization: Count hidden by default.
struct _CustomizedFruits: View {
    let customization: TableColumnCustomization<TableTests.Fruit>
    var body: some View {
        Table(TableTests.fruits, columnCustomization: .constant(customization)) {
            TableColumn("Name", value: \.name).customizationID("name")
            TableColumn("Color") { Text($0.color)._probe("color\($0.id)") }.customizationID("color")
            TableColumn("Count") { Text("\($0.count)")._probe("count\($0.id)") }.customizationID("count").defaultVisibility(.hidden)
        }
    }
}
#endif
