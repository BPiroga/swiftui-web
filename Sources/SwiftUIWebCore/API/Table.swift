// Table (Docs/elements/Table.md): the macOS table with a header row, columns (key-path, custom
// content, fixed and flexible widths, sortable), alternating row bands, a selection binding and
// a sort order binding.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A container that presents rows of data arranged in one or more columns.
public struct Table<Value: Identifiable, Data: RandomAccessCollection>: View where Data.Element == Value, Value.ID: Hashable {
    package let data: Data
    package let columns: [_AnyTableColumn<Value>]
    package let selection: _ListSelection?
    package let sortOrder: Binding<[KeyPathComparator<Value>]>?
    /// An outline table's children key path (`Table(_:children:columns:)`).
    package var children: KeyPath<Value, [Value]?>?
    /// The visibility and order the app keeps for the columns (`columnCustomization:`).
    package var columnCustomization: Binding<TableColumnCustomization<Value>>?
    /// The rows a table of declared rows makes (`Table(of:columns:rows:)`): with their nested
    /// rows, expansion bindings and what their modifiers did.
    package var declaredRows: [_DeclaredTableRow<Value>]?
    /// The outline rows the user expanded.
    @State private var expanded: Set<AnyHashable> = []
    @Environment(\._tableStyle) private var tableStyle
    @Environment(\._tableHeadersVisibility) private var headers
    @Environment(\._alternatingRowBackgrounds) private var rowBackgrounds

    /// Creates a table that computes its rows from a collection.
    public init<Columns: TableColumnContent>(_ data: Data, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        selection = nil
        sortOrder = nil
    }

    /// Creates a table with a single selection.
    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(single: selection)
        sortOrder = nil
    }

    /// Creates a table with a multiple selection.
    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(multiple: selection)
        sortOrder = nil
    }

    /// Creates a sortable table.
    public init<Columns: TableColumnContent>(_ data: Data, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.data = data
        self.columns = _tableColumns(columns())
        selection = nil
        self.sortOrder = sortOrder
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>,
                @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(single: selection)
        self.sortOrder = sortOrder
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>,
                @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(multiple: selection)
        self.sortOrder = sortOrder
    }

    /// Creates a table from rows declared one by one (`TableRow`).
    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: nil)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: nil)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: nil)
    }

    /// A sortable table of declared rows. As with a collection, the rows show in the order given:
    /// sorting them by the binding's comparators is the caller's.
    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: sortOrder)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: sortOrder)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: sortOrder)
    }

    /// Creates a table from declared rows, the row type taken from the columns and rows.
    public init<Columns: TableColumnContent, Rows: TableRowContent>(@TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: nil)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: nil)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: nil)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: sortOrder)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: sortOrder)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(rows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: sortOrder)
    }

    private init(rows: [_DeclaredTableRow<Value>], columns: [_AnyTableColumn<Value>], selection: _ListSelection?, sortOrder: Binding<[KeyPathComparator<Value>]>?) where Data == [Value] {
        data = rows.map(\.value)
        declaredRows = rows
        self.columns = columns
        self.selection = selection
        self.sortOrder = sortOrder
    }

    /// A table of declared rows with every other part: what the column customization
    /// initializers with rows make.
    package init(_declaredRows rows: [_DeclaredTableRow<Value>], columns: [_AnyTableColumn<Value>], selection: _ListSelection?, sortOrder: Binding<[KeyPathComparator<Value>]>?,
                 children: KeyPath<Value, [Value]?>? = nil, columnCustomization: Binding<TableColumnCustomization<Value>>?) where Data == [Value] {
        self.init(_data: rows.map(\.value), columns: columns, selection: selection, sortOrder: sortOrder, children: children, columnCustomization: columnCustomization)
        declaredRows = rows
    }

    /// A table of every part: what the column customization initializers make.
    package init(_data data: Data, columns: [_AnyTableColumn<Value>], selection: _ListSelection?, sortOrder: Binding<[KeyPathComparator<Value>]>?,
                 children: KeyPath<Value, [Value]?>? = nil, columnCustomization: Binding<TableColumnCustomization<Value>>?) {
        self.data = data
        self.columns = columns
        self.selection = selection
        self.sortOrder = sortOrder
        self.children = children
        self.columnCustomization = columnCustomization
    }

    /// Creates an outline table: rows with children show a disclosure triangle, their children
    /// indented when expanded.
    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        selection = nil
        sortOrder = nil
        self.children = children
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(single: selection)
        sortOrder = nil
        self.children = children
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.data = data
        self.columns = _tableColumns(columns())
        self.selection = _ListSelection(multiple: selection)
        sortOrder = nil
        self.children = children
    }

    /// The visible rows: every top-level row and, under the expanded ones, their children.
    private func rows(_ columns: [_AnyTableColumn<Value>], expansions: inout [AnyHashable: Binding<Bool>]) -> [_TableRow] {
        var result: [_TableRow] = []
        if let declaredRows {
            var bindings: [AnyHashable: Binding<Bool>] = [:]
            func addDeclared(_ row: _DeclaredTableRow<Value>, level: Int) {
                let id = AnyHashable(row.value.id)
                var cells: [AnyView] = []
                for column in columns { cells.append(column.content(row.value)) }
                for decorate in row._decoration.cells { cells = cells.map(decorate) }
                // No `??` here: its autoclosure would capture `id`, which the release wasm
                // build's region isolation counts as sending it.
                let isExpanded: Bool
                if let binding = row.isExpanded {
                    bindings[id] = binding
                    isExpanded = binding.wrappedValue
                } else {
                    isExpanded = expanded.contains(id)
                }
                result.append(_TableRow(id: id, cells: cells, level: level, hasChildren: row.children != nil, isExpanded: isExpanded,
                                        selectable: row._decoration.selectable))
                if let children = row.children, isExpanded { for child in children { addDeclared(child, level: level + 1) } }
            }
            for row in declaredRows { addDeclared(row, level: 0) }
            expansions = bindings
            return result
        }
        // No closures over `row`: the release wasm build's region isolation would count the
        // main-actor-isolated closures as sending the (non-Sendable) row.
        func add(_ row: Value, level: Int) {
            var kids: [Value]?
            if let children { kids = row[keyPath: children] }
            let id = AnyHashable(row.id)
            var cells: [AnyView] = []
            for column in columns { cells.append(column.content(row)) }
            result.append(_TableRow(id: id, cells: cells, level: level, hasChildren: kids != nil, isExpanded: expanded.contains(id)))
            if let kids, expanded.contains(id) { for kid in kids { add(kid, level: level + 1) } }
        }
        for row in data { add(row, level: 0) }
        return result
    }

    /// The columns shown: those the customization (or, where it has none, the column's default)
    /// doesn't hide, in the customization's order.
    private func shownColumns() -> [_AnyTableColumn<Value>] {
        let customization = columnCustomization?.wrappedValue
        var shown: [_AnyTableColumn<Value>] = []
        for column in columns {
            var visibility = Visibility.automatic
            if let customization, let id = column.customizationID { visibility = customization[visibility: id] }
            if visibility == .automatic { visibility = column.defaultVisibility }
            if visibility != .hidden { shown.append(column) }
        }
        guard let order = customization?.order, !order.isEmpty else { return shown }
        // Columns the order names come in its order; the others keep their places after them.
        let ranked = shown.enumerated().map { index, column -> (Int, Int, _AnyTableColumn<Value>) in
            let rank = column.customizationID.flatMap { order.firstIndex(of: $0) } ?? order.count
            return (rank, index, column)
        }
        return ranked.sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }.map(\.2)
    }

    @Environment(\._customTableStyle) private var customStyle
    /// Set on the copy a custom style's configuration carries, so it draws the table itself
    /// instead of asking the style again.
    nonisolated(unsafe) package var _fromStyleConfiguration = false

    public var body: some View {
        if !_fromStyleConfiguration, let customStyle {
            _styledBody(customStyle)
        } else {
            _tableBody
        }
    }

    /// The table drawn through an app's style, which gets the standard table as its content.
    private func _styledBody(_ style: some TableStyle) -> AnyView {
        var table = self
        table._fromStyleConfiguration = true
        return AnyView(style.makeBody(configuration: TableStyleConfiguration(content: AnyView(table))))
    }

    private var _tableBody: some View {
        // Read the bindings here so observation tracks the models they come from.
        let _: Void = selection?.read() ?? ()
        let order = sortOrder?.wrappedValue ?? []
        let columns = shownColumns()
        var expansions: [AnyHashable: Binding<Bool>] = [:]
        let rows = rows(columns, expansions: &expansions)
        let outline = children != nil || (declaredRows?.contains { $0.children != nil } ?? false)
        let options = _TableOptions(bordered: tableStyle.bordered, hidesHeaders: headers == .hidden,
                                    bands: rowBackgrounds == .enabled || ((rowBackgrounds ?? .automatic) == .automatic && tableStyle.alternatesRowBackgrounds),
                                    outline: outline)
        // A disclosure row with an expansion binding toggles it; other rows the table keeps.
        let toggle: _TableToggle? = !outline ? nil : _TableToggle { [self, expansions] id in
            if let binding = expansions[id] { binding.wrappedValue.toggle() } else if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
        }
        let descriptors = columns.enumerated().map { index, column -> _TableColumnDescriptor in
            let sorted = column.keyPath.flatMap { keyPath in order.first.flatMap { $0.keyPath == keyPath ? $0.order : nil } }
            return _TableColumnDescriptor(title: column.title, width: column.width, sortable: column.keyPath != nil, sortOrder: sorted, index: index,
                                          alignment: column.alignment, resizable: !column.disabledBehavior.contains(.resize))
        }
        let sort = sortOrder.map { binding in
            _TableSort { index in
                guard let keyPath = columns[index].keyPath, let make = columns[index].makeComparator else { return }
                let current = binding.wrappedValue.first
                let order: SortOrder = current?.keyPath == keyPath && current?.order == .forward ? .reverse : .forward
                binding.wrappedValue = [make(order)]
            }
        }
        return _TableHost(rows: rows, columns: descriptors, selection: selection, sort: sort, options: options, toggle: toggle)
    }
}

// MARK: - Column and row content

/// Content of a table's columns, typed by the row value and the sort comparator its columns
/// use. Primitive content (`Never`, a wrapper that forwards to its content) makes its columns
/// in `_makeContent`; other content describes them in `tableColumnBody`. `Table` itself still
/// takes the builder's `TableColumn` list.
@MainActor @preconcurrency
public protocol TableColumnContent<TableRowValue, TableColumnSortComparator> {
    associatedtype TableRowValue: Identifiable
    associatedtype TableColumnSortComparator
    associatedtype TableColumnBody: TableColumnContent
    // No builder on the requirement, as Apple's has none: a conformance's `fatalError()` body
    // (swift-perception's `WithPerceptionTracking`) stays a plain expression.
    var tableColumnBody: TableColumnBody { get }
    nonisolated static func _makeContent(content: _GraphValue<Self>, inputs: _TableColumnInputs) -> _TableColumnOutputs
}

extension TableColumnContent {
    nonisolated public static func _makeContent(content: _GraphValue<Self>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        TableColumnBody._makeContent(content: content._map { value in
            // The body is main-actor isolated, like Apple's; content is made from a view body.
            nonisolated(unsafe) let value = value
            return _readOnMainActor { value.tableColumnBody }
        }, inputs: inputs)
    }
}

/// Content of a table's rows, typed by the row value.
@MainActor @preconcurrency
public protocol TableRowContent<TableRowValue> {
    associatedtype TableRowValue: Identifiable
    associatedtype TableRowBody: TableRowContent
    var tableRowBody: TableRowBody { get }
    nonisolated static func _makeRows(content: _GraphValue<Self>, inputs: _TableRowInputs) -> _TableRowOutputs
}

extension TableRowContent {
    /// The rows of the content's body (none for content whose body is `Never`, which makes its
    /// rows itself or makes none).
    nonisolated public static func _makeRows(content: _GraphValue<Self>, inputs: _TableRowInputs) -> _TableRowOutputs {
        if TableRowBody.self == Never.self { return _TableRowOutputs() }
        return TableRowBody._makeRows(content: content._map { value in
            // The body is main-actor isolated, like Apple's; rows are made from a view body.
            nonisolated(unsafe) let value = value
            return _readOnMainActor { value.tableRowBody }
        }, inputs: inputs)
    }
}

extension Never: TableColumnContent, TableRowContent {
    public typealias TableRowValue = Never
    public typealias TableRowBody = Never
    public typealias TableColumnBody = Never
    public typealias TableColumnSortComparator = Never
    public var tableColumnBody: Never { return fatalError() }
    public var tableRowBody: Never { return fatalError() }
    nonisolated public static func _makeContent(content: _GraphValue<Never>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        _TableColumnOutputs()
    }
    nonisolated public static func _makeRows(content: _GraphValue<Never>, inputs: _TableRowInputs) -> _TableRowOutputs {
        _TableRowOutputs()
    }
}

/// A value of content being made, read when its parts are: `content[\.member]` reaches a part.
public struct _GraphValue<Value> {
    package let value: () -> Value
    package init(_ value: @escaping () -> Value) { self.value = value }
    public subscript<Member>(keyPath: KeyPath<Value, Member>) -> _GraphValue<Member> {
        _GraphValue<Member> { value()[keyPath: keyPath] }
    }
    package func _map<Member>(_ transform: @escaping (Value) -> Member) -> _GraphValue<Member> {
        _GraphValue<Member> { transform(value()) }
    }
}

/// What column content is made with (nothing yet: the table's row type is in the content's).
public struct _TableColumnInputs {
    package init() {}
}

/// The columns column content made, as `TableColumn` values of the row type.
public struct _TableColumnOutputs {
    package var columns: [Any] = []
    package init(columns: [Any] = []) { self.columns = columns }
}

/// A row of a table declared by hand (`Table(of:columns:rows:)`).
public struct TableRow<Value: Identifiable> {
    package let value: Value
    public init(_ value: Value) { self.value = value }
}

// TableRowBuilder, the row content types and their containers: TableRowContent.swift.
// TableColumnBuilder, TableColumnForEach and the column containers: TableColumnContent.swift.

// MARK: - Styles and modifiers

/// The look a system table style gives: the inset style with its bands, or the bordered one.
public struct _TableAppearance: Hashable, Sendable {
    package let bordered: Bool
    package let alternatesRowBackgrounds: Bool
    package init(bordered: Bool, alternatesRowBackgrounds: Bool) {
        self.bordered = bordered
        self.alternatesRowBackgrounds = alternatesRowBackgrounds
    }
    package static let automatic = _TableAppearance(bordered: false, alternatesRowBackgrounds: true)
    package static let inset = _TableAppearance(bordered: false, alternatesRowBackgrounds: true)
    package static func inset(alternatesRowBackgrounds: Bool) -> _TableAppearance { _TableAppearance(bordered: false, alternatesRowBackgrounds: alternatesRowBackgrounds) }
    package static func bordered(alternatesRowBackgrounds: Bool) -> _TableAppearance { _TableAppearance(bordered: true, alternatesRowBackgrounds: alternatesRowBackgrounds) }
}

/// A type that applies a custom appearance to all tables within a view.
@MainActor @preconcurrency
public protocol TableStyle {
    /// A view that represents the body of a table.
    associatedtype Body: View
    /// The properties of a table.
    typealias Configuration = TableStyleConfiguration
    /// Creates a view that represents the body of a table.
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
    /// The look a system style gives the table it draws itself; nil for an app's style.
    var _appearance: _TableAppearance? { get }
}

extension TableStyle {
    public var _appearance: _TableAppearance? { nil }
}

/// The properties of a table: the standard table, which a style places in its body.
public struct TableStyleConfiguration {
    package let content: AnyView
    package init(content: AnyView) { self.content = content }
}

/// The standard table a system style draws, with that style's look.
public struct _SystemTableStyleBody: View {
    let configuration: TableStyleConfiguration
    let appearance: _TableAppearance
    public var body: some View {
        configuration.content.environment(\._tableStyle, appearance).environment(\._customTableStyle, nil)
    }
}

/// The default table style in the current context (the inset style, banded).
public struct AutomaticTableStyle: Hashable, Sendable {
    nonisolated public init() {}
}

/// The table style that describes the behavior and appearance of a table with its content and
/// selection inset from the table edges, banded by default.
public struct InsetTableStyle: Hashable, Sendable {
    package let alternatesRowBackgrounds: Bool
    nonisolated public init() { alternatesRowBackgrounds = true }
    nonisolated public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
}

/// The table style that describes the behavior and appearance of a table with a standard
/// border, banded by default.
public struct BorderedTableStyle: Hashable, Sendable {
    package let alternatesRowBackgrounds: Bool
    nonisolated public init() { alternatesRowBackgrounds = true }
    nonisolated public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
}

extension AutomaticTableStyle: TableStyle {
    public var _appearance: _TableAppearance? { .automatic }
    public typealias Body = _SystemTableStyleBody
    public func makeBody(configuration: TableStyleConfiguration) -> Body { Body(configuration: configuration, appearance: .automatic) }
}

extension InsetTableStyle: TableStyle {
    public var _appearance: _TableAppearance? { .inset(alternatesRowBackgrounds: alternatesRowBackgrounds) }
    public typealias Body = _SystemTableStyleBody
    public func makeBody(configuration: TableStyleConfiguration) -> Body {
        Body(configuration: configuration, appearance: .inset(alternatesRowBackgrounds: alternatesRowBackgrounds))
    }
}

extension BorderedTableStyle: TableStyle {
    public var _appearance: _TableAppearance? { .bordered(alternatesRowBackgrounds: alternatesRowBackgrounds) }
    public typealias Body = _SystemTableStyleBody
    public func makeBody(configuration: TableStyleConfiguration) -> Body {
        Body(configuration: configuration, appearance: .bordered(alternatesRowBackgrounds: alternatesRowBackgrounds))
    }
}

extension TableStyle where Self == AutomaticTableStyle {
    /// The default table style in the current context.
    public static var automatic: AutomaticTableStyle { AutomaticTableStyle() }
}

extension TableStyle where Self == InsetTableStyle {
    /// The table style with its content and selection inset from the table edges.
    public static var inset: InsetTableStyle { InsetTableStyle() }
    /// The inset table style, with or without alternating row backgrounds.
    public static func inset(alternatesRowBackgrounds: Bool) -> InsetTableStyle { InsetTableStyle(alternatesRowBackgrounds: alternatesRowBackgrounds) }
}

extension TableStyle where Self == BorderedTableStyle {
    /// The table style with a standard border.
    public static var bordered: BorderedTableStyle { BorderedTableStyle() }
    /// The bordered table style, with or without alternating row backgrounds.
    public static func bordered(alternatesRowBackgrounds: Bool) -> BorderedTableStyle { BorderedTableStyle(alternatesRowBackgrounds: alternatesRowBackgrounds) }
}

/// Puts a table style in the environment: a system style's look, or an app's style to draw
/// tables through.
public struct _TableStyleModifier<S: TableStyle> {
    let style: S
}

extension _TableStyleModifier: ViewModifier {
    public func body(content: Content) -> some View {
        let appearance = style._appearance
        let custom: (any TableStyle)? = appearance == nil ? style : nil
        return content
            .environment(\._tableStyle, appearance ?? .automatic)
            .environment(\._customTableStyle, custom)
    }
}

package struct TableStyleKey: EnvironmentKey { package static let defaultValue = _TableAppearance.automatic }
package struct CustomTableStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: (any TableStyle)? = nil
}
package struct TableHeadersKey: EnvironmentKey { package static let defaultValue = Visibility.automatic }

extension EnvironmentValues {
    package var _tableStyle: _TableAppearance {
        get { self[TableStyleKey.self] }
        set { self[TableStyleKey.self] = newValue }
    }
    /// The app's table style `tableStyle(_:)` set, which tables draw through; nil for a system
    /// style.
    package var _customTableStyle: (any TableStyle)? {
        get { self[CustomTableStyleKey.self] }
        set { self[CustomTableStyleKey.self] = newValue }
    }
    package var _tableHeadersVisibility: Visibility {
        get { self[TableHeadersKey.self] }
        set { self[TableHeadersKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for tables within this view: a system style (`.inset`, `.bordered`, with
    /// or without bands) or an app's style, which draws its body around the standard table.
    nonisolated public func tableStyle<S: TableStyle>(_ style: S) -> some View { modifier(_TableStyleModifier(style: style)) }
    /// Shows or hides the column headers of tables within this view.
    nonisolated public func tableColumnHeaders(_ visibility: Visibility) -> some View { environment(\._tableHeadersVisibility, visibility) }
}

/// A table column without its sort, content and label types: what `Table` lays out.
public struct _AnyTableColumn<RowValue: Identifiable> {
    package var title: String
    package var content: (RowValue) -> AnyView
    package var width: _TableColumnWidth = .automatic
    /// The compared key path of a sortable column, and how to build its comparator.
    package var keyPath: PartialKeyPath<RowValue>?
    package var makeComparator: ((SortOrder) -> KeyPathComparator<RowValue>)?
    /// The column's customization ID, default visibility, alignment and turned-off customizations.
    package var customizationID: String?
    package var defaultVisibility: Visibility = .automatic
    package var alignment: TableColumnAlignment = .automatic
    package var disabledBehavior: TableColumnCustomizationBehavior = []

    package init(title: String, content: @escaping (RowValue) -> AnyView,
                 keyPath: PartialKeyPath<RowValue>? = nil, makeComparator: ((SortOrder) -> KeyPathComparator<RowValue>)? = nil) {
        self.title = title
        self.content = content
        self.keyPath = keyPath
        self.makeComparator = makeComparator
    }
}

/// A column that displays a view for each row in a table, typed like SwiftUI's by its row
/// value, the comparator that sorts by it (`Never` when it doesn't sort), its cell content and
/// its label.
public struct TableColumn<RowValue: Identifiable, Sort, Content: View, Label: View> {
    package var _column: _AnyTableColumn<RowValue>

    package init(_column: _AnyTableColumn<RowValue>) { self._column = _column }

    /// Creates a fixed-width column.
    public func width(_ width: CGFloat? = nil) -> TableColumn {
        var copy = self
        copy._column.width = width.map { .fixed($0) } ?? .automatic
        return copy
    }

    /// Creates a resizable column with the provided constraints.
    public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn {
        var copy = self
        copy._column.width = .flexible(min: min, ideal: ideal, max: max)
        return copy
    }
}

extension TableColumn where Sort == KeyPathComparator<RowValue>, Label == Text {
    /// Creates a sortable column with the given content.
    public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: Text(titleKey).resolvedString, content: { AnyView(content($0)) },
                                           keyPath: value, makeComparator: { KeyPathComparator(value, order: $0) }))
    }

    public init<V: Comparable>(_ text: Text, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: text.resolvedString, content: { AnyView(content($0)) },
                                           keyPath: value, makeComparator: { KeyPathComparator(value, order: $0) }))
    }

    @_disfavoredOverload
    public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: String(title), content: { AnyView(content($0)) },
                                           keyPath: value, makeComparator: { KeyPathComparator(value, order: $0) }))
    }
}

extension TableColumn where Sort == KeyPathComparator<RowValue>, Label == Text {
    /// Creates a column sorted by the given comparator: clicking its header sorts the rows by the
    /// comparator's key path, flipping its order on each click.
    public init(_ titleKey: LocalizedStringKey, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: Self._sortedColumn(title: Text(titleKey).resolvedString, comparator: comparator, content: content))
    }

    public init(_ text: Text, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: Self._sortedColumn(title: text.resolvedString, comparator: comparator, content: content))
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: Self._sortedColumn(title: String(title), comparator: comparator, content: content))
    }

    private static func _sortedColumn(title: String, comparator: KeyPathComparator<RowValue>,
                                      content: @escaping (RowValue) -> Content) -> _AnyTableColumn<RowValue> {
        _AnyTableColumn(title: title, content: { AnyView(content($0)) }, keyPath: comparator.keyPath,
                        makeComparator: { order in
                            var sorted = comparator
                            sorted.order = order
                            return sorted
                        })
    }
}

extension TableColumn where Sort == KeyPathComparator<RowValue>, Label == Text {
    /// Creates a column sorted by a key path's value with the given comparator (a value that
    /// isn't `Comparable`, or one compared another way): clicking its header sorts by it.
    public init<V, C: SortComparator>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V> & Sendable, comparator: C,
                                      @ViewBuilder content: @escaping (RowValue) -> Content) where C.Compared == V, C: Sendable {
        self.init(_column: Self._comparedColumn(title: Text(titleKey).resolvedString, value: value, comparator: comparator, content: content))
    }

    public init<V, C: SortComparator>(_ text: Text, value: KeyPath<RowValue, V> & Sendable, comparator: C,
                                      @ViewBuilder content: @escaping (RowValue) -> Content) where C.Compared == V, C: Sendable {
        self.init(_column: Self._comparedColumn(title: text.resolvedString, value: value, comparator: comparator, content: content))
    }

    @_disfavoredOverload
    public init<S: StringProtocol, V, C: SortComparator>(_ title: S, value: KeyPath<RowValue, V> & Sendable, comparator: C,
                                                         @ViewBuilder content: @escaping (RowValue) -> Content) where C.Compared == V, C: Sendable {
        self.init(_column: Self._comparedColumn(title: String(title), value: value, comparator: comparator, content: content))
    }

    private static func _comparedColumn<V, C: SortComparator>(title: String, value: KeyPath<RowValue, V> & Sendable, comparator: C,
                                                              content: @escaping (RowValue) -> Content) -> _AnyTableColumn<RowValue>
    where C.Compared == V, C: Sendable {
        _AnyTableColumn(title: title, content: { AnyView(content($0)) }, keyPath: value,
                        makeComparator: { KeyPathComparator(value, comparator: comparator, order: $0) })
    }
}

extension TableColumn where Sort == KeyPathComparator<RowValue>, Content == Text, Label == Text {
    /// Creates a column that shows a string key path's value, sorted with the given comparator.
    public init<C: SortComparator>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String> & Sendable, comparator: C) where C.Compared == String, C: Sendable {
        self.init(titleKey, value: value, comparator: comparator) { Text($0[keyPath: value]) }
    }

    public init<C: SortComparator>(_ text: Text, value: KeyPath<RowValue, String> & Sendable, comparator: C) where C.Compared == String, C: Sendable {
        self.init(text, value: value, comparator: comparator) { Text($0[keyPath: value]) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol, C: SortComparator>(_ title: S, value: KeyPath<RowValue, String> & Sendable, comparator: C) where C.Compared == String, C: Sendable {
        self.init(title, value: value, comparator: comparator) { Text($0[keyPath: value]) }
    }
}

extension TableColumn where Sort == KeyPathComparator<RowValue>, Content == Text, Label == Text {
    /// Creates a sortable column that shows a string key path's value.
    public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String> & Sendable) {
        self.init(titleKey, value: value) { Text($0[keyPath: value]) }
    }

    public init(_ text: Text, value: KeyPath<RowValue, String> & Sendable) {
        self.init(text, value: value) { Text($0[keyPath: value]) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String> & Sendable) {
        self.init(title, value: value) { Text($0[keyPath: value]) }
    }
}

extension TableColumn where Sort == Never, Label == Text {
    /// Creates an unsortable column for a key path's value with the given content (in a table
    /// that doesn't sort, or a group of its columns).
    public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: Text(titleKey).resolvedString, content: { AnyView(content($0)) }))
    }

    public init<V: Comparable>(_ text: Text, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: text.resolvedString, content: { AnyView(content($0)) }))
    }

    @_disfavoredOverload
    public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V> & Sendable, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: String(title), content: { AnyView(content($0)) }))
    }
}

extension TableColumn where Sort == Never, Content == Text, Label == Text {
    /// Creates an unsortable column that shows a string key path's value (in a table that
    /// doesn't sort, or a group of its columns).
    public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String> & Sendable) {
        self.init(titleKey) { Text($0[keyPath: value]) }
    }

    public init(_ text: Text, value: KeyPath<RowValue, String> & Sendable) {
        self.init(text) { Text($0[keyPath: value]) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String> & Sendable) {
        self.init(title) { Text($0[keyPath: value]) }
    }
}

extension TableColumn where Sort == Never, Label == Text {
    /// Creates an unsortable column with the given content.
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: Text(titleKey).resolvedString, content: { AnyView(content($0)) }))
    }

    public init(_ text: Text, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: text.resolvedString, content: { AnyView(content($0)) }))
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(_column: _AnyTableColumn(title: String(title), content: { AnyView(content($0)) }))
    }
}

/// A column is column content of its row value and comparator, as SwiftUI's is, so a column
/// can be passed where `TableColumnContent` is asked for, or kept in a property of
/// `some TableColumnContent<Row, Sort>` and used in a table. It makes itself as its one column.
extension TableColumn: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    public var tableColumnBody: Never { return fatalError() }
    nonisolated public static func _makeContent(content: _GraphValue<TableColumn>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        _TableColumnOutputs(columns: [content.value()._column])
    }
}

/// A column's width: fixed (plus the cell padding), flexible within a range, or automatic.
public enum _TableColumnWidth: Equatable, Sendable {
    case automatic
    case fixed(CGFloat)
    case flexible(min: CGFloat?, ideal: CGFloat?, max: CGFloat?)
}

// MARK: - Primitives

/// One row: its identity and a cell view per column; an outline row's level, whether it has
/// children and whether it is expanded.
public struct _TableRow {
    package let id: AnyHashable
    package let cells: [AnyView]
    package var level = 0
    package var hasChildren = false
    package var isExpanded = false
    /// Whether a press or the arrow keys can select the row (`selectionDisabled(_:)` on rows).
    package var selectable = true
    package init(id: AnyHashable, cells: [AnyView], level: Int = 0, hasChildren: Bool = false, isExpanded: Bool = false, selectable: Bool = true) {
        self.id = id
        self.cells = cells
        self.level = level
        self.hasChildren = hasChildren
        self.isExpanded = isExpanded
        self.selectable = selectable
    }
}

/// A table's looks: the bordered style, hidden headers, bands, outline rows.
public struct _TableOptions: Equatable, Sendable {
    package var bordered = false
    package var hidesHeaders = false
    package var bands = true
    package var outline = false
    package init(bordered: Bool = false, hidesHeaders: Bool = false, bands: Bool = true, outline: Bool = false) {
        self.bordered = bordered
        self.hidesHeaders = hidesHeaders
        self.bands = bands
        self.outline = outline
    }
}

/// Expanding or collapsing an outline row (a class so field reflection ignores it).
@MainActor
package final class _TableToggle {
    package let toggle: (AnyHashable) -> Void
    package init(toggle: @escaping (AnyHashable) -> Void) { self.toggle = toggle }
}

/// A column without its row type: the title, width, and whether and how it is sorted.
public struct _TableColumnDescriptor: Equatable {
    package let title: String
    package let width: _TableColumnWidth
    package let sortable: Bool
    package let sortOrder: SortOrder?
    package let index: Int
    /// Where the cells and title sit across the column, and whether its header divider drags.
    package var alignment: TableColumnAlignment = .automatic
    package var resizable = true
    package init(title: String, width: _TableColumnWidth, sortable: Bool, sortOrder: SortOrder?, index: Int,
                 alignment: TableColumnAlignment = .automatic, resizable: Bool = true) {
        self.title = title
        self.width = width
        self.sortable = sortable
        self.sortOrder = sortOrder
        self.index = index
        self.alignment = alignment
        self.resizable = resizable
    }
}

/// Sorting by a column (a class so field reflection ignores it): toggles the column's order.
@MainActor
package final class _TableSort {
    package let sort: (Int) -> Void
    package init(sort: @escaping (Int) -> Void) { self.sort = sort }
}

/// The primitive (`TableNode`).
public struct _TableHost: View {
    package let rows: [_TableRow]
    package let columns: [_TableColumnDescriptor]
    package let selection: _ListSelection?
    package let sort: _TableSort?
    package var options = _TableOptions()
    package var toggle: _TableToggle?

    package init(rows: [_TableRow], columns: [_TableColumnDescriptor], selection: _ListSelection?, sort: _TableSort?, options: _TableOptions = _TableOptions(), toggle: _TableToggle? = nil) {
        self.rows = rows
        self.columns = columns
        self.selection = selection
        self.sort = sort
        self.options = options
        self.toggle = toggle
    }

    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_TableHost>) -> TypedNode<_TableHost> {
        TableNode(context)
    }
}
