// Table column customization (Docs/elements/Table.md): the alignment of a column's cells and
// title, the visibility and order an app keeps in a TableColumnCustomization (stored with
// Codable, set through `customization[visibility: id]`), the default visibility of a column,
// and the customizations a column turns off (a column without `.resize` has no header divider
// to drag).
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// Describes the alignment of the content of a table column.
public struct TableColumnAlignment: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, leading, center, trailing, numeric }
    package let kind: Kind
    /// The numbering system a numeric column was given (its digits are drawn as the cells draw them).
    package let numberingSystem: String?

    private init(_ kind: Kind, numberingSystem: String? = nil) {
        self.kind = kind
        self.numberingSystem = numberingSystem
    }

    /// The default column alignment: leading.
    public static let automatic = TableColumnAlignment(.automatic)
    /// Leading alignment: the cells and title start at the column's leading edge.
    public static let leading = TableColumnAlignment(.leading)
    /// Center alignment.
    public static let center = TableColumnAlignment(.center)
    /// Trailing alignment.
    public static let trailing = TableColumnAlignment(.trailing)
    /// Alignment for numbers: trailing, so the digits of the cells line up.
    public static let numeric = TableColumnAlignment(.numeric)

    /// Alignment for numbers in the given numbering system.
    public static func numeric(_ numberingSystem: Locale.NumberingSystem) -> TableColumnAlignment {
        TableColumnAlignment(.numeric, numberingSystem: numberingSystem.identifier)
    }

    /// Numbering systems whose digits are written in a right-to-left script (Arabic-Indic,
    /// Extended Arabic-Indic, Adlam, N'Ko, Hanifi Rohingya): their numbers line up at the left.
    package static let rightToLeftNumberingSystems: Set<String> = ["arab", "arabext", "adlm", "nkoo", "rohg"]

    /// Where content sits across the room it is given: 0 at the leading edge, 1 at the trailing.
    /// The table lays out left to right, so a numeric column's physical edge is its numbering
    /// system's: the right for left-to-right digits, the left for right-to-left ones.
    package var fraction: CGFloat {
        switch kind {
        case .automatic, .leading: return 0
        case .center: return 0.5
        case .trailing: return 1
        case .numeric:
            guard let numberingSystem, Self.rightToLeftNumberingSystems.contains(numberingSystem) else { return 1 }
            return 0
        }
    }
}

/// A set of customization behaviors of a column that a table can offer to a user.
public struct TableColumnCustomizationBehavior: SetAlgebra, Sendable {
    public typealias Element = TableColumnCustomizationBehavior
    public typealias ArrayLiteralElement = TableColumnCustomizationBehavior

    private var bits: UInt8
    private init(bits: UInt8) { self.bits = bits }

    /// Creates an empty set of behaviors.
    public init() { bits = 0 }

    /// Moving the column to another place among the columns.
    public static let reorder = TableColumnCustomizationBehavior(bits: 1)
    /// Resizing the column by its header divider.
    public static let resize = TableColumnCustomizationBehavior(bits: 2)
    /// Hiding and showing the column.
    public static let visibility = TableColumnCustomizationBehavior(bits: 4)
    /// All the behaviors: reordering, resizing and visibility.
    public static let all = TableColumnCustomizationBehavior(bits: 7)

    public func contains(_ member: TableColumnCustomizationBehavior) -> Bool { bits & member.bits == member.bits }
    public func union(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior { TableColumnCustomizationBehavior(bits: bits | other.bits) }
    public func intersection(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior { TableColumnCustomizationBehavior(bits: bits & other.bits) }
    public func symmetricDifference(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior { TableColumnCustomizationBehavior(bits: bits ^ other.bits) }

    @discardableResult
    public mutating func insert(_ newMember: TableColumnCustomizationBehavior) -> (inserted: Bool, memberAfterInsert: TableColumnCustomizationBehavior) {
        let inserted = !contains(newMember)
        bits |= newMember.bits
        return (inserted, newMember)
    }

    @discardableResult
    public mutating func remove(_ member: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior? {
        let removed = intersection(member)
        bits &= ~member.bits
        return removed.isEmpty ? nil : removed
    }

    @discardableResult
    public mutating func update(with newMember: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior? {
        let existing = intersection(newMember)
        bits |= newMember.bits
        return existing.isEmpty ? nil : existing
    }

    public mutating func formUnion(_ other: TableColumnCustomizationBehavior) { bits |= other.bits }
    public mutating func formIntersection(_ other: TableColumnCustomizationBehavior) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: TableColumnCustomizationBehavior) { bits ^= other.bits }
}

/// The customized visibility and order of a table's columns, by their customization IDs. An app
/// keeps it (it is Codable, for `@SceneStorage` or `@AppStorage`) and passes a binding to the
/// table; setting `customization[visibility: id]` shows or hides that column.
public struct TableColumnCustomization<RowValue: Identifiable>: Equatable, Sendable, Codable {
    package var visibilities: [String: Visibility] = [:]
    /// The customized order of the columns, by their IDs; empty for the declared order.
    package var order: [String] = []

    /// Creates an empty customization: every column shows at its default visibility, in the
    /// declared order.
    public init() {}

    /// The visibility of the column with the given customization ID; `.automatic` until set.
    public subscript(visibility id: String) -> Visibility {
        get { visibilities[id] ?? .automatic }
        set { visibilities[id] = newValue == .automatic ? nil : newValue }
    }

    /// Puts the columns back in their declared order.
    public mutating func resetOrder() { order = [] }

    private enum CodingKeys: String, CodingKey { case visibility, order }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try container.decodeIfPresent([String: String].self, forKey: .visibility) ?? [:]
        for (id, value) in stored {
            switch value {
            case "visible": visibilities[id] = .visible
            case "hidden": visibilities[id] = .hidden
            default: break
            }
        }
        order = try container.decodeIfPresent([String].self, forKey: .order) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        var stored: [String: String] = [:]
        for (id, value) in visibilities {
            switch value {
            case .visible: stored[id] = "visible"
            case .hidden: stored[id] = "hidden"
            case .automatic: break
            }
        }
        try container.encode(stored, forKey: .visibility)
        try container.encode(order, forKey: .order)
    }
}

// MARK: - Column modifiers

/// What a column modifier sets on the columns of its content.
package struct _TableColumnChange: Sendable {
    package var alignment: TableColumnAlignment?
    package var customizationID: String?
    package var defaultVisibility: Visibility?
    package var disabledBehavior: TableColumnCustomizationBehavior?

    package func apply<RowValue: Identifiable>(to column: inout _AnyTableColumn<RowValue>) {
        if let alignment { column.alignment = alignment }
        if let customizationID { column.customizationID = customizationID }
        if let defaultVisibility { column.defaultVisibility = defaultVisibility }
        if let disabledBehavior { column.disabledBehavior.formUnion(disabledBehavior) }
    }
}

/// Column content with a modifier applied: the columns its content makes, changed.
public struct _TableColumnModifiedContent<Content> {
    package let content: Content
    package let change: _TableColumnChange
}

extension _TableColumnModifiedContent: TableColumnContent where Content: TableColumnContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableColumnSortComparator = Content.TableColumnSortComparator
    public typealias TableColumnBody = Never

    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<_TableColumnModifiedContent<Content>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        let change = content[\.change].value()
        var outputs = Content._makeContent(content: content[\.content], inputs: inputs)
        outputs.columns = outputs.columns.map { made -> Any in
            guard var column = made as? _AnyTableColumn<Content.TableRowValue> else { return made }
            change.apply(to: &column)
            return column
        }
        return outputs
    }
}

extension TableColumnContent {
    /// Sets the alignment of the column's cells and title.
    public func alignment(_ alignment: TableColumnAlignment) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> {
        _TableColumnModifiedContent(content: self, change: _TableColumnChange(alignment: alignment))
    }

    /// Sets the identifier the table's column customization keeps this column's visibility and
    /// order under.
    public func customizationID(_ id: String) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> {
        _TableColumnModifiedContent(content: self, change: _TableColumnChange(customizationID: id))
    }

    /// Sets the visibility of the column while the customization has none for it: `.hidden`
    /// leaves it out until the customization shows it.
    public func defaultVisibility(_ visibility: Visibility) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> {
        _TableColumnModifiedContent(content: self, change: _TableColumnChange(defaultVisibility: visibility))
    }

    /// Turns off the given customizations for the column (without `.resize`, its header divider
    /// does not drag).
    public func disabledCustomizationBehavior(_ behavior: TableColumnCustomizationBehavior) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> {
        _TableColumnModifiedContent(content: self, change: _TableColumnChange(disabledBehavior: behavior))
    }
}

// MARK: - Tables with a column customization

extension Table {
    /// Creates a table whose columns' visibility and order follow `columnCustomization`.
    public init<Columns: TableColumnContent>(_ data: Data, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: nil, sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: nil, sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: nil, sortOrder: nil,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: nil,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: nil,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: nil, sortOrder: sortOrder,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: sortOrder,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent>(_ data: Data, children: KeyPath<Value, [Value]?>, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns) where Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value> {
        self.init(_data: data, columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: sortOrder,
                  children: children, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == Never, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: nil,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: nil, sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Value.ID?>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(single: selection), sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }

    public init<Columns: TableColumnContent, Rows: TableRowContent>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[KeyPathComparator<Value>]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, KeyPathComparator<Value>> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Data == [Value], Columns.TableRowValue == Value, Columns.TableColumnSortComparator == KeyPathComparator<Value>, Rows.TableRowValue == Value {
        self.init(_declaredRows: _tableRows(rows()), columns: _tableColumns(columns()), selection: _ListSelection(multiple: selection), sortOrder: sortOrder,
                  children: nil, columnCustomization: columnCustomization)
    }
}
