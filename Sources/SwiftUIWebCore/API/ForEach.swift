/// A type of view that generates views from an underlying collection of identified data.
import WebFoundation   // NSItemProvider off Apple's platforms
#if !os(WASI)
import Foundation
#endif
public protocol DynamicViewContent: View {
    /// The type of the underlying collection of data.
    associatedtype Data: Collection

    /// The collection of underlying data.
    var data: Data { get }

    /// This content with `drop` as the drop between its rows (`ForEach` keeps it; other content
    /// has no rows of its own and returns itself).
    func _droppingBetweenRows(_ drop: _ForEachDrop) -> Self

    /// This content with `action` as its rows' deletion (`ForEach` keeps it; other content
    /// returns itself).
    func _deletingRows(_ action: ((IndexSet) -> Void)?) -> Self

    /// This content with `action` as its rows' move (`ForEach` keeps it; other content returns
    /// itself).
    func _movingRows(_ action: ((IndexSet, Int) -> Void)?) -> Self
}

extension DynamicViewContent {
    public func _droppingBetweenRows(_ drop: _ForEachDrop) -> Self { self }
    public func _deletingRows(_ action: ((IndexSet) -> Void)?) -> Self { self }
    public func _movingRows(_ action: ((IndexSet, Int) -> Void)?) -> Self { self }

    /// Sets the deletion action on any dynamic content (what generic code over
    /// `DynamicViewContent` reaches; `ForEach`'s own form returns the `ForEach`).
    public func onDelete(perform action: ((IndexSet) -> Void)?) -> some DynamicViewContent {
        _deletingRows(action)
    }

    /// Sets the move action on any dynamic content.
    public func onMove(perform action: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent {
        _movingRows(action)
    }

    /// Sets the insertion action on any dynamic content: a drop between the rows carrying one
    /// of the content types calls it with the offset and item providers for the dropped items.
    public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void) -> some DynamicViewContent {
        _droppingBetweenRows(_ForEachDrop(
            accepts: { !$0.itemProviders(for: supportedContentTypes).isEmpty },
            perform: { item, offset, _ in action(offset, item.itemProviders(for: supportedContentTypes)) },
            isTargeted: { _ in }))
    }

    /// Makes the rows a drop destination for `payloadType`: a drop between them calls `action`
    /// with the values and the offset to insert them at (SwiftUI's form on any dynamic content,
    /// which generic code over `DynamicViewContent` reaches).
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T], Int) -> Void) -> some DynamicViewContent {
        _droppingBetweenRows(_ForEachDrop(
            accepts: { $0.canLoad(as: T.self) },
            perform: { item, offset, _ in if let value = item.load(as: T.self) { action([value], offset) } },
            isTargeted: { _ in }))
    }
}

/// A structure that computes views on demand from an underlying collection of identified data.
///
/// Elements are identified by `ID` (an `Identifiable` element's `id`, an explicit `id:` key path,
/// or the value itself for ranges). The runtime reconciles by identity: an element whose id
/// survives an update keeps its subtree and state; an id that disappears loses both.
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    /// The collection of underlying identified data that SwiftUI uses to create views dynamically.
    public var data: Data

    /// A function to create content on demand using the underlying data.
    public var content: (Data.Element) -> Content

    /// Extracts an element's identity.
    package let idPath: KeyPath<Data.Element, ID>

    /// The edit actions a list applies to these rows (`onDelete`, `onMove`, `editActions:`).
    package var _onDelete: ((IndexSet) -> Void)?
    package var _onMove: ((IndexSet, Int) -> Void)?
    /// Drops between the rows (`dropDestination(for:action:)`, `onInsert(of:perform:)`).
    package var _dropInsert: _ForEachDrop?

    package init(data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.idPath = id
        self.content = content
    }

    package func id(of element: Data.Element) -> ID {
        element[keyPath: idPath]
    }
}

extension ForEach: View, DynamicViewContent where Content: View {
    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<ForEach<Data, ID, Content>>) -> TypedNode<ForEach<Data, ID, Content>> {
        ForEachNode(context)
    }
}

extension ForEach where ID == Data.Element.ID, Content: View, Data.Element: Identifiable {
    /// Creates an instance that uniquely identifies and creates views across updates based on
    /// the identity of the underlying data.
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.init(data: data, id: \.id, content: content)
    }
}

extension ForEach where Content: View {
    /// Creates an instance that uniquely identifies and creates views across updates based on
    /// the provided key path to the underlying data's identifier.
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.init(data: data, id: id, content: content)
    }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    /// Creates an instance that computes views on demand over a given constant range.
    ///
    /// The range is read once when the view is created, so it must be constant. Use the
    /// `id:` form for a range that changes.
    public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) {
        self.init(data: data, id: \.self, content: content)
    }
}

// MARK: Bindings to collections

extension ForEach where Content: View {
    /// Creates an instance that uniquely identifies and creates views across updates based on
    /// the identity of the underlying data, giving the content a binding to each element.
    public init<C>(_ data: Binding<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content)
    where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, ID == C.Element.ID,
          C: MutableCollection, C: RandomAccessCollection, C.Element: Identifiable, C.Index: Hashable
    {
        self.init(data, id: \.id, content: content)
    }

    /// Creates an instance that uniquely identifies and creates views across updates based on
    /// the provided key path to the underlying data's identifier, giving the content a binding
    /// to each element.
    public init<C>(_ data: Binding<C>, id: KeyPath<C.Element, ID>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content)
    where Data == LazyMapSequence<C.Indices, (C.Index, ID)>,
          C: MutableCollection, C: RandomAccessCollection, C.Index: Hashable
    {
        let collection = data.wrappedValue
        let pairs = collection.indices.lazy.map { index in (index, collection[index][keyPath: id]) }
        self.init(data: pairs, id: \.1, content: { pair in content(data[pair.0]) })
    }
}

// MARK: - Edit actions (Docs/elements/List.md)

extension ForEach where Content: View {
    /// Sets the deletion action: a list calls it with the offsets of the rows deleted (the Delete
    /// key on selected rows, a swipe or the edit mode on iOS). Returns the `ForEach` itself
    /// (Apple's `some DynamicViewContent`), so `onMove` chains either way.
    public func onDelete(perform action: ((IndexSet) -> Void)?) -> ForEach<Data, ID, Content> {
        var copy = self
        copy._onDelete = action
        return copy
    }

    /// Sets the move action: a list calls it with the offsets of the rows dragged and the
    /// destination offset.
    public func onMove(perform action: ((IndexSet, Int) -> Void)?) -> ForEach<Data, ID, Content> {
        var copy = self
        copy._onMove = action
        return copy
    }

    /// Sets the insertion action: a drop between the rows of a list carrying one of the content
    /// types calls it with the insertion offset and the dropped values (the payloads themselves
    /// here, where Apple hands item providers).
    public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [Any]) -> Void) -> ForEach<Data, ID, Content> {
        var copy = self
        copy._dropInsert = _ForEachDrop(
            accepts: { item in item.exporters.contains { exporter in exporter.contentType.map { type in supportedContentTypes.contains { type.conforms(to: $0) } } ?? false } || (item.value is String && supportedContentTypes.contains { $0.isText }) },
            perform: { item, offset, _ in action(offset, item.isExternal ? item.external.compactMap { $0.text ?? ($0.data.map { $0 as Any }) } : [item.value]) },
            isTargeted: { _ in })
        return copy
    }

    /// Makes the rows a drop destination for `payloadType`: a drop between them calls `action`
    /// with the values and the offset to insert them at; a list draws the insertion line there.
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T], Int) -> Void,
                                                 isTargeted: @escaping (Bool) -> Void = { _ in }) -> ForEach<Data, ID, Content> {
        _droppingBetweenRows(_ForEachDrop(
            accepts: { $0.canLoad(as: T.self) },
            perform: { item, offset, _ in if let value = item.load(as: T.self) { action([value], offset) } },
            isTargeted: isTargeted))
    }

    public func _droppingBetweenRows(_ drop: _ForEachDrop) -> ForEach<Data, ID, Content> {
        var copy = self
        copy._dropInsert = drop
        return copy
    }

    public func _deletingRows(_ action: ((IndexSet) -> Void)?) -> ForEach<Data, ID, Content> { onDelete(perform: action) }
    public func _movingRows(_ action: ((IndexSet, Int) -> Void)?) -> ForEach<Data, ID, Content> { onMove(perform: action) }
}

/// A `ForEach`'s drop between its rows: whether an item is accepted, the action with the
/// insertion offset, and the targeting callback.
public struct _ForEachDrop {
    package let accepts: (_TransferItem) -> Bool
    package let perform: (_TransferItem, Int, CGPoint) -> Void
    package let isTargeted: (Bool) -> Void
}

/// The edit operations a binding-backed `ForEach` or `List` performs on its collection.
public struct EditActions<Data>: OptionSet, Sendable {
    public typealias Element = EditActions<Data>
    public typealias ArrayLiteralElement = EditActions<Data>
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static var delete: EditActions<Data> { EditActions(rawValue: 1) }
    public static var move: EditActions<Data> { EditActions(rawValue: 2) }
    public static var all: EditActions<Data> { [.delete, .move] }
}

// The binding-backed `editActions:` forms are in EditableCollections.swift.

// More constrained than Apple's SwiftUI declarations of the same names (`MutableCollection`),
// so these win the overload when the SDK's module is visible beside this one on macOS.
extension RangeReplaceableCollection where Self: MutableCollection, Self: RandomAccessCollection {
    /// Removes the elements at the offsets (the collection's positions counted from the start).
    public mutating func remove(atOffsets offsets: IndexSet) {
        for offset in offsets.sorted(by: >) where offset >= 0 && offset < count {
            remove(at: index(startIndex, offsetBy: offset))
        }
    }
}

extension MutableCollection where Self: RangeReplaceableCollection, Self: RandomAccessCollection {
    /// Moves the elements at the offsets so that they sit before the element at `destination`
    /// (SwiftUI's `onMove` convention: the destination is counted before the removal).
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.sorted()
        guard !moving.isEmpty else { return }
        let elements = moving.map { self[index(startIndex, offsetBy: $0)] }
        let before = moving.filter { $0 < destination }.count
        var remaining = Array(self)
        for offset in moving.reversed() where offset < remaining.count { remaining.remove(at: offset) }
        let insertAt = Swift.max(0, Swift.min(remaining.count, destination - before))
        remaining.insert(contentsOf: elements, at: insertAt)
        replaceSubrange(startIndex..<endIndex, with: remaining)
    }
}

/// `deleteDisabled` / `moveDisabled`: rows a list must not delete or move.
package struct DeleteDisabledKey: LayoutValueKey {
    package static let defaultValue = false
}
package struct MoveDisabledKey: LayoutValueKey {
    package static let defaultValue = false
}

/// `selectionDisabled(_:)`: the row can't be selected.
package struct SelectionDisabledKey: LayoutValueKey {
    package static let defaultValue = false
}

extension View {
    /// Keeps a list from deleting this row.
    nonisolated public func deleteDisabled(_ isDisabled: Bool) -> some View { layoutValue(key: DeleteDisabledKey.self, value: isDisabled) }
    /// Keeps a list from moving this row.
    nonisolated public func moveDisabled(_ isDisabled: Bool) -> some View { layoutValue(key: MoveDisabledKey.self, value: isDisabled) }

    /// Keeps this list row from being selected: presses, the arrow keys and iOS edit mode skip
    /// it, and it never shows as selected.
    nonisolated public func selectionDisabled(_ isDisabled: Bool = true) -> some View {
        layoutValue(key: SelectionDisabledKey.self, value: isDisabled)
    }
}
