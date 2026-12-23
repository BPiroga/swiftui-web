/// A container that presents rows of data arranged in a single column, optionally providing
/// the ability to select one or more members.
///
/// macOS geometry measured in `Docs/elements/List.md`: rows are their content plus 4 pt above
/// and below (at least 24 pt), 16 pt in from both edges for the inset style (8 for plain, 7 for
/// bordered), separated by 1 pt lines; section headers and footers use the semibold subheadline
/// font in the secondary colour with 6 pt of padding, sections are 20 pt apart, the content
/// starts 10 pt down. The list scrolls vertically and paints an opaque background.
public struct List<SelectionValue: Hashable, Content: View>: View {
    package let content: Content
    package let selection: _ListSelection?

    /// Creates a list with the given content.
    public init(@ViewBuilder content: () -> Content) where SelectionValue == Never {
        self.content = content()
        self.selection = nil
    }

    /// Creates a list with the given content that supports selecting a single row.
    public init(selection: Binding<SelectionValue?>?, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = _ListSelection.single(selection)
    }

    /// Creates a list with the given content that supports selecting multiple rows.
    public init(selection: Binding<Set<SelectionValue>>?, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = _ListSelection.multiple(selection)
    }

    @Environment(\.listStyle) private var style
    @Environment(\._inSidebarColumn) private var inSidebarColumn
    @Environment(\.platformProfile) private var platform
    @Environment(\._underNavigationBar) private var underNavigationBar
    @Environment(\._scrollContentBackground) private var contentBackground
    @Environment(\._alternatingRowBackgrounds) private var alternatingRows
    @Environment(\._listSectionIndexVisibility) private var sectionIndexVisibility
    /// The link the section index scrolls the rows through.
    @State private var sectionIndex = _SectionIndexLink()

    /// In a split view's sidebar column the automatic style is the sidebar style, and a sidebar
    /// list is transparent over the panel. On iOS every style but plain is inset grouped.
    private var profile: _ListProfile {
        if platform.isIOS {
            var profile = _ListProfile.iOS(style._profile.name)
            if underNavigationBar { profile.topInset = 0 }   // the bar's large title carries the gap (ios/nav/basic)
            return profile
        }
        var profile = style is DefaultListStyle && inSidebarColumn ? SidebarListStyle()._profile : style._profile
        if inSidebarColumn, profile.name == "sidebar" { profile.background = .clear }
        // `scrollContentBackground(.hidden)` shows what is behind the list (list/background);
        // `alternatingRowBackgrounds` fills every other row (list/alternating).
        if contentBackground == .hidden { profile.background = .clear }
        if alternatingRows == .enabled { profile.alternatesRowBackgrounds = true }
        return profile
    }

    public var body: some View {
        let profile = profile
        let pinnedHeader = profile.name == "sidebar" || platform.isIOS ? nil : _firstSectionHeader(of: content)
        // Read the selection here, inside the body, so observation tracks the model it comes
        // from; painting reads it again but is not tracked.
        let _: Void = selection?.read() ?? ()
        // An iPhone's plain list paints its rows opaque and nothing below them (ios/dark/list-plain:
        // black behind the rows, the window below); a grouped list and macOS fill the whole frame.
        let rowsOnly = platform.isIOS && !profile.cards
        // iOS 26: sections with a `sectionIndexLabel` list their labels down the trailing edge.
        // The labels come from the content's views, so sections a lazy list hasn't made yet count.
        let indexEntries = platform.isIOS && sectionIndexVisibility != .hidden ? _sectionIndexEntriesOf(content, id: nil) : []
        ScrollView(.vertical) {
            _ListContent(content: content, selection: selection, profile: profile, pinsFirstHeader: pinnedHeader != nil,
                         sectionIndex: indexEntries.isEmpty ? nil : sectionIndex)
                .background(rowsOnly ? profile.background : Color.clear)
        }
        .background(rowsOnly ? Color.clear : profile.background)
        .overlay(alignment: .top) { _ListPinnedHeader(header: pinnedHeader, profile: profile) }
        .overlay {
            if indexEntries.count > 1 { _ListSectionIndex(entries: indexEntries, link: sectionIndex) }
        }
        .border(profile.borderColor ?? Color.clear, width: profile.borderColor == nil ? 0 : PlatformMetrics.listBorderWidth)
    }
}

extension List {
    /// Creates a list that identifies its rows by the given key path.
    public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data, id: KeyPath<Data.Element, ID>, selection: Binding<SelectionValue?>? = nil,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent> {
        self.content = ForEach(data, id: id, content: rowContent)
        self.selection = _ListSelection.single(selection)
    }

    /// Creates a list that computes its rows from identifiable data.
    public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data, selection: Binding<SelectionValue?>? = nil, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable {
        self.content = ForEach(data, content: rowContent)
        self.selection = _ListSelection.single(selection)
    }

    /// Creates a list over a range of integers.
    public init<RowContent: View>(_ data: Range<Int>, selection: Binding<SelectionValue?>? = nil,
                                  @ViewBuilder rowContent: @escaping (Int) -> RowContent) where Content == ForEach<Range<Int>, Int, RowContent> {
        self.content = ForEach(data, content: rowContent)
        self.selection = _ListSelection.single(selection)
    }

    /// Identifiable data with multiple selection.
    public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable {
        self.content = ForEach(data, content: rowContent)
        self.selection = _ListSelection.multiple(selection)
    }

    public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data, id: KeyPath<Data.Element, ID>, selection: Binding<Set<SelectionValue>>?,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent> {
        self.content = ForEach(data, id: id, content: rowContent)
        self.selection = _ListSelection.multiple(selection)
    }
}

extension List where SelectionValue == Never {
    public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent> {
        self.content = ForEach(data, id: id, content: rowContent)
        self.selection = nil
    }

    public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable {
        self.content = ForEach(data, content: rowContent)
        self.selection = nil
    }

    public init<RowContent: View>(_ data: Range<Int>, @ViewBuilder rowContent: @escaping (Int) -> RowContent)
    where Content == ForEach<Range<Int>, Int, RowContent> {
        self.content = ForEach(data, content: rowContent)
        self.selection = nil
    }
}

/// A list's selection binding, type-erased (a class so the runtime's field reflection ignores it).
@MainActor
package final class _ListSelection {
    package let isSelected: (AnyHashable) -> Bool
    package let toggle: (AnyHashable) -> Void
    /// Selects exactly these rows (keyboard navigation; a single selection keeps the last).
    package let select: ([AnyHashable]) -> Void
    /// Reads the binding (for observation tracking in a view body).
    package let read: () -> Void
    /// Whether several rows can be selected (Command and Shift clicks on macOS).
    package let isMultiple: Bool
    /// Whether a value is of the selection's type (a value link's value can be a row's tag).
    package let accepts: (AnyHashable) -> Bool

    package init<V: Hashable>(single binding: Binding<V?>) {
        isMultiple = false
        accepts = { $0.base is V }
        read = { _ = binding.wrappedValue }
        isSelected = { id in (id.base as? V).map { $0 == binding.wrappedValue } ?? false }
        toggle = { id in
            guard let value = id.base as? V else { return }
            binding.wrappedValue = binding.wrappedValue == value ? nil : value
        }
        select = { ids in binding.wrappedValue = ids.last?.base as? V }
    }

    package static func single<V: Hashable>(_ binding: Binding<V?>?) -> _ListSelection? {
        guard let binding else { return nil }
        return _ListSelection(single: binding)
    }

    package static func multiple<V: Hashable>(_ binding: Binding<Set<V>>?) -> _ListSelection? {
        guard let binding else { return nil }
        return _ListSelection(multiple: binding)
    }

    package init<V: Hashable>(multiple binding: Binding<Set<V>>) {
        isMultiple = true
        accepts = { $0.base is V }
        read = { _ = binding.wrappedValue }
        isSelected = { id in (id.base as? V).map { binding.wrappedValue.contains($0) } ?? false }
        toggle = { id in
            guard let value = id.base as? V else { return }
            if binding.wrappedValue.contains(value) { binding.wrappedValue.remove(value) } else { binding.wrappedValue.insert(value) }
        }
        select = { ids in binding.wrappedValue = Set(ids.compactMap { $0.base as? V }) }
    }
}

// MARK: - Styles

/// The geometry and colours of a list style.
public struct _ListProfile: Equatable, Sendable {
    package var name: String
    /// Distance from the list's edges to the row content and separators.
    package var margin: CGFloat
    /// Distance from the top of the list to the first section.
    package var topInset: CGFloat
    package var minimumRowHeight: CGFloat
    package var rowFont: Font?
    package var rowForeground: Color?
    package var background: Color
    package var borderColor: Color?
    package var showsSeparators: Bool
    /// Separators run from the row content's leading edge to `width - separatorTrailing`.
    package var separatorTrailing: CGFloat
    package var rowBackgroundExtendsToEdges: Bool
    // iOS (Docs/elements/iOS.md): rows are their content plus padding above and below, with a
    // leading and trailing content inset; sections sit in cards; headers keep their own gaps.
    package var rowPadding: CGFloat = 0
    package var contentInset: CGFloat = 0
    package var cards = false
    package var cardCornerRadius: CGFloat = 0
    package var headerTop: CGFloat = 0
    package var firstHeaderTop: CGFloat = 0
    package var headerBottom: CGFloat = 0
    package var headerFont: Font? = nil
    /// The footers' font when it differs from the headers' (iOS: footnote).
    package var footerFont: Font? = nil
    /// Every other row filled (`.inset(alternatesRowBackgrounds:)`, `alternatingRowBackgrounds`).
    package var alternatesRowBackgrounds = false
    package var linkChevron = false

    /// The iOS look of a style: inset grouped cards for every style but plain.
    @MainActor package static func iOS(_ name: String) -> _ListProfile {
        let m = PlatformMetricsTable.iOS
        if name == "plain" {
            return _ListProfile(name: "plain", margin: 0, topInset: 0, minimumRowHeight: m.listGroupedRowHeight, rowFont: nil, rowForeground: nil,
                                background: Color(storage: .system(.controlBackground)), borderColor: nil, showsSeparators: true,
                                separatorTrailing: 0, rowBackgroundExtendsToEdges: true, rowPadding: m.listGroupedRowPadding,
                                contentInset: m.listPlainContentInset, cards: false, cardCornerRadius: 0, headerTop: m.listPlainHeaderTop,
                                firstHeaderTop: m.listPlainHeaderTop, headerBottom: m.listGroupedHeaderBottom,
                                headerFont: .body.weight(.medium), footerFont: .footnote, linkChevron: true)
        }
        return _ListProfile(name: "insetGrouped", margin: m.listGroupedMargin, topInset: m.listGroupedTopInset, minimumRowHeight: m.listGroupedRowHeight,
                            rowFont: nil, rowForeground: nil, background: Color(storage: .system(.groupedBackground)), borderColor: nil,
                            showsSeparators: true, separatorTrailing: m.listGroupedMargin + m.listGroupedContentInset, rowBackgroundExtendsToEdges: false,
                            rowPadding: m.listGroupedRowPadding, contentInset: m.listGroupedContentInset, cards: true,
                            cardCornerRadius: m.listGroupedCornerRadius, headerTop: m.listGroupedHeaderTop, firstHeaderTop: m.listGroupedFirstHeaderTop,
                            headerBottom: m.listGroupedHeaderBottom, headerFont: .body.weight(.medium), footerFont: .footnote, linkChevron: true)
    }
}

/// A protocol that describes the behavior and appearance of a list.
public protocol ListStyle: Sendable {
    var _profile: _ListProfile { get }
}

/// The list style that describes a platform's default behavior and appearance (inset on macOS).
public struct DefaultListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile { InsetListStyle()._profile }
}

/// The list style that describes the behavior and appearance of an inset list.
public struct InsetListStyle: ListStyle {
    /// Whether every other row is filled (`.inset(alternatesRowBackgrounds:)`).
    public let alternatesRowBackgrounds: Bool
    public init() { alternatesRowBackgrounds = false }
    public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
    public var _profile: _ListProfile {
        var profile = _ListProfile(name: "inset", margin: PlatformMetrics.listInsetMargin, topInset: PlatformMetrics.listTopInset,
                     minimumRowHeight: PlatformMetrics.listRowMinimumHeight, rowFont: nil, rowForeground: nil,
                     background: Color(storage: .system(.controlBackground)), borderColor: nil, showsSeparators: true,
                     separatorTrailing: PlatformMetrics.listInsetMargin, rowBackgroundExtendsToEdges: true)
        profile.alternatesRowBackgrounds = alternatesRowBackgrounds
        return profile
    }
}

/// The list style that describes the behavior and appearance of a plain list.
public struct PlainListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile {
        _ListProfile(name: "plain", margin: PlatformMetrics.listPlainMargin, topInset: 0,
                     minimumRowHeight: PlatformMetrics.listRowMinimumHeight, rowFont: nil, rowForeground: nil,
                     background: Color(storage: .system(.controlBackground)), borderColor: nil, showsSeparators: true, separatorTrailing: 0, rowBackgroundExtendsToEdges: true)
    }
}

/// The list style that describes the behavior and appearance of a list with standard border.
public struct BorderedListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile {
        _ListProfile(name: "bordered", margin: PlatformMetrics.listBorderedMargin, topInset: PlatformMetrics.listBorderWidth,
                     minimumRowHeight: PlatformMetrics.listRowMinimumHeight, rowFont: nil, rowForeground: nil,
                     background: Color(storage: .system(.controlBackground)), borderColor: PlatformMetrics.listBorderColor, showsSeparators: true,
                     separatorTrailing: PlatformMetrics.listBorderedMargin, rowBackgroundExtendsToEdges: true)
    }
}

/// The list style that describes the behavior and appearance of a sidebar list.
public struct SidebarListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile {
        _ListProfile(name: "sidebar", margin: PlatformMetrics.listInsetMargin, topInset: PlatformMetrics.listTopInset,
                     minimumRowHeight: PlatformMetrics.listSidebarRowHeight, rowFont: .body, rowForeground: PlatformMetrics.listSidebarForeground,
                     background: PlatformMetrics.listSidebarBackground, borderColor: nil, showsSeparators: false,
                     separatorTrailing: PlatformMetrics.listInsetMargin, rowBackgroundExtendsToEdges: true)
    }
}

/// The list style that describes the behavior and appearance of a grouped list (inset on macOS).
public struct GroupedListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile { var p = InsetListStyle()._profile; p.name = "grouped"; return p }
}

/// The list style that describes the behavior and appearance of an inset grouped list: on iOS
/// each section is a card on a grey background (Docs/elements/iOS.md); inset on macOS.
public struct InsetGroupedListStyle: ListStyle {
    public init() {}
    public var _profile: _ListProfile { var p = InsetListStyle()._profile; p.name = "insetGrouped"; return p }
}

extension ListStyle where Self == DefaultListStyle {
    public static var automatic: DefaultListStyle { DefaultListStyle() }
}
extension ListStyle where Self == GroupedListStyle {
    public static var grouped: GroupedListStyle { GroupedListStyle() }
}
extension ListStyle where Self == InsetGroupedListStyle {
    public static var insetGrouped: InsetGroupedListStyle { InsetGroupedListStyle() }
}
extension ListStyle where Self == InsetListStyle {
    public static var inset: InsetListStyle { InsetListStyle() }
    public static func inset(alternatesRowBackgrounds: Bool) -> InsetListStyle { InsetListStyle(alternatesRowBackgrounds: alternatesRowBackgrounds) }
}
extension ListStyle where Self == PlainListStyle {
    public static var plain: PlainListStyle { PlainListStyle() }
}
extension ListStyle where Self == BorderedListStyle {
    public static var bordered: BorderedListStyle { BorderedListStyle() }
}
extension ListStyle where Self == SidebarListStyle {
    public static var sidebar: SidebarListStyle { SidebarListStyle() }
}

package struct ListStyleKey: EnvironmentKey {
    package static let defaultValue: any ListStyle = DefaultListStyle()
}

package struct DefaultMinListRowHeightKey: EnvironmentKey {
    package static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    package var listStyle: any ListStyle {
        get { self[ListStyleKey.self] }
        set { self[ListStyleKey.self] = newValue }
    }

    /// The least height of a list row: the platform's for the list's style until an app sets it.
    public var defaultMinListRowHeight: CGFloat {
        get { self[DefaultMinListRowHeightKey.self] ?? (platformProfile.isIOS ? PlatformMetricsTable.iOS.listGroupedRowHeight : PlatformMetricsTable.macOS.listGroupedRowHeight) }
        set { self[DefaultMinListRowHeightKey.self] = newValue }
    }
    package var _defaultMinListRowHeight: CGFloat? { self[DefaultMinListRowHeightKey.self] }
}

extension View {
    /// Sets the style for lists within this view.
    nonisolated public func listStyle<S: ListStyle>(_ style: S) -> some View {
        environment(\.listStyle, style)
    }
}

// MARK: - Row modifiers

/// The visibility of a UI element, chosen automatically based on the platform, current context,
/// and other factors.
public enum Visibility: Hashable, CaseIterable, Sendable {
    case automatic, visible, hidden
}

/// An enumeration to indicate one edge of a rectangle.
public enum VerticalEdge: Int8, CaseIterable, Hashable, Sendable {
    case top = 1, bottom = 2

    /// An efficient set of vertical edges.
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ edge: VerticalEdge) { rawValue = edge.rawValue }
        public static let top = Set(.top)
        public static let bottom = Set(.bottom)
        public static let all: Set = [.top, .bottom]
    }
}

package struct ListRowInsetsKey: LayoutValueKey {
    package static let defaultValue: EdgeInsets? = nil
}

/// Edges of a row set to lengths (`listRowInsets(.vertical, 0)`), innermost modifier first; a
/// nil length is the list's own inset for those edges. Stacked modifiers keep every edge set,
/// and an outer one wins only on the edges it names.
package struct _ListRowEdgeInsets: Sendable, _StackingLayoutValue {
    package var parts: [(edges: Edge.Set, length: CGFloat?)]

    package init(edges: Edge.Set, length: CGFloat?) { parts = [(edges, length)] }

    package func _stacked(over inner: Any) -> Any {
        guard let inner = inner as? _ListRowEdgeInsets else { return self }
        var stacked = inner
        stacked.parts += parts
        return stacked
    }
}

package struct ListRowEdgeInsetsKey: LayoutValueKey {
    package static let defaultValue: _ListRowEdgeInsets? = nil
}

package struct ListRowBackgroundKey: LayoutValueKey {
    package nonisolated(unsafe) static let defaultValue: _ListRowBackground? = nil
}

/// A section's `sectionIndexLabel`, boxed so the layout value stays reflection-friendly.
package final class _SectionIndexLabel {
    package let text: Text
    package init(_ text: Text) { self.text = text }
}

package struct SectionIndexLabelKey: LayoutValueKey {
    package nonisolated(unsafe) static let defaultValue: _SectionIndexLabel? = nil
}

package struct ListSectionIndexVisibilityKey: EnvironmentKey {
    package static let defaultValue: Visibility = .automatic
}

extension EnvironmentValues {
    /// `listSectionIndexVisibility(_:)`.
    package var _listSectionIndexVisibility: Visibility {
        get { self[ListSectionIndexVisibilityKey.self] }
        set { self[ListSectionIndexVisibilityKey.self] = newValue }
    }
}

package struct ListRowSeparatorKey: LayoutValueKey {
    package static let defaultValue: (visibility: Visibility, edges: VerticalEdge.Set) = (.automatic, .all)
}

package struct ListRowSeparatorTintKey: LayoutValueKey {
    package static let defaultValue: (color: Color?, edges: VerticalEdge.Set) = (nil, .all)
}

/// A row background view, boxed so the layout value stays reflection-friendly.
package final class _ListRowBackground {
    package let view: AnyView
    package init(_ view: AnyView) { self.view = view }
}

extension View {
    /// Applies an inset to the rows in a list.
    nonisolated public func listRowInsets(_ insets: EdgeInsets?) -> some View {
        layoutValue(key: ListRowInsetsKey.self, value: insets)
    }

    /// Sets `edges` of the rows' insets to `length`, or back to the list's own when it is nil;
    /// the other edges keep theirs.
    nonisolated public func listRowInsets(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        layoutValue(key: ListRowEdgeInsetsKey.self, value: _ListRowEdgeInsets(edges: edges, length: length))
    }

    /// Places a custom background view behind a list row item.
    nonisolated public func listRowBackground<V: View>(_ view: V?) -> some View {
        layoutValue(key: ListRowBackgroundKey.self, value: view.map { _ListRowBackground(AnyView($0)) })
    }

    /// Sets the display mode for the separator associated with this specific row.
    nonisolated public func listRowSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: ListRowSeparatorKey.self, value: (visibility, edges))
    }

    /// Sets the tint color associated with a row.
    nonisolated public func listRowSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: ListRowSeparatorTintKey.self, value: (color, edges))
    }

    /// Sets the display mode for the separator associated with this specific section. Stored only.
    nonisolated public func listSectionSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: ListSectionSeparatorKey.self, value: (visibility, edges))
    }

    /// iOS 26: the label a section shows in the list's section index (the letters down the
    /// trailing edge); nil leaves the section out of it.
    nonisolated public func sectionIndexLabel(_ label: Text?) -> some View {
        layoutValue(key: SectionIndexLabelKey.self, value: label.map(_SectionIndexLabel.init))
    }
    nonisolated public func sectionIndexLabel(_ label: LocalizedStringKey?) -> some View {
        sectionIndexLabel(label.map { Text($0) })
    }
    @_disfavoredOverload
    nonisolated public func sectionIndexLabel<S: StringProtocol>(_ label: S?) -> some View {
        sectionIndexLabel(label.map { Text(verbatim: String($0)) })
    }

    /// iOS 26: whether the list shows its section index (hidden: none; otherwise one when a
    /// section has a label).
    nonisolated public func listSectionIndexVisibility(_ visibility: Visibility) -> some View {
        environment(\._listSectionIndexVisibility, visibility)
    }

    /// Sets the tint color associated with a section. Stored only.
    nonisolated public func listSectionSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View {
        layoutValue(key: ListSectionSeparatorTintKey.self, value: (color, edges))
    }

    /// Sets a fixed tint color for content in a list. Stored only.
    nonisolated public func listItemTint(_ tint: Color?) -> some View { environment(\._listItemTint, tint) }
    nonisolated public func listItemTint(_ tint: ListItemTint?) -> some View {
        environment(\._listItemTint, tint.map { switch $0 { case .fixed(let color), .preferred(let color): return color } })
    }
}

// MARK: - Primitives

/// The rows, headers and footers of a list laid out by `ListContentNode`.
public struct _ListContent<Content: View>: View {
    package let content: Content
    package let selection: _ListSelection?
    package let profile: _ListProfile
    /// The first section's header is shown pinned at the top of the list instead of in its slot.
    package let pinsFirstHeader: Bool
    /// iOS: where the section index's presses reach the rows (nil: no index).
    package let sectionIndex: _SectionIndexLink?

    package init(content: Content, selection: _ListSelection?, profile: _ListProfile, pinsFirstHeader: Bool,
                 sectionIndex: _SectionIndexLink? = nil) {
        self.content = content
        self.selection = selection
        self.profile = profile
        self.pinsFirstHeader = pinsFirstHeader
        self.sectionIndex = sectionIndex
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<_ListContent<Content>>) -> TypedNode<_ListContent<Content>> {
        ListContentNode(context)
    }
}

/// The link between a list's section index and its rows: the rows' node registers itself, and a
/// press on a label scrolls it to that section.
package final class _SectionIndexLink {
    package weak var rows: (any _SectionIndexScrolling)?
    package init() {}
}

/// The rows of a list with a section index (ListContentNode).
@MainActor
package protocol _SectionIndexScrolling: AnyObject {
    /// Scrolls the list so the entry's section starts at the top of its viewport.
    func scrollToIndexedSection(_ entry: _SectionIndexEntry)
}

/// One label of a section index and the `ForEach` identity of its section, when it has one
/// (a lazy list scrolls to a section it hasn't made yet by that identity).
package struct _SectionIndexEntry {
    package let label: String
    package let id: AnyHashable?
}

/// The `sectionIndexLabel`s in a list's content, in order, read from the views themselves:
/// a labelled section, the sections a `ForEach` makes (each with its element's identity), and
/// the parts of a builder's tuple.
package func _sectionIndexEntriesOf(_ content: Any, id: AnyHashable?) -> [_SectionIndexEntry] {
    (content as? any _SectionIndexEntriesProviding)?._sectionIndexEntries(id: id) ?? []
}

package protocol _SectionIndexEntriesProviding {
    func _sectionIndexEntries(id: AnyHashable?) -> [_SectionIndexEntry]
}

extension ModifiedContent: _SectionIndexEntriesProviding {
    package func _sectionIndexEntries(id: AnyHashable?) -> [_SectionIndexEntry] {
        if let label = modifier as? _LayoutValueModifier<SectionIndexLabelKey> {
            return label.value.map { [_SectionIndexEntry(label: $0.text.resolvedString, id: id)] } ?? []
        }
        return _sectionIndexEntriesOf(content, id: id)
    }
}

extension ForEach: _SectionIndexEntriesProviding {
    package func _sectionIndexEntries(id: AnyHashable?) -> [_SectionIndexEntry] {
        data.flatMap { element in _sectionIndexEntriesOf(content(element), id: AnyHashable(element[keyPath: idPath])) }
    }
}

extension TupleView: _SectionIndexEntriesProviding {
    package func _sectionIndexEntries(id: AnyHashable?) -> [_SectionIndexEntry] {
        Mirror(reflecting: value).children.flatMap { _sectionIndexEntriesOf($0.value, id: id) }
    }
}

extension Group: _SectionIndexEntriesProviding {
    package func _sectionIndexEntries(id: AnyHashable?) -> [_SectionIndexEntry] { _sectionIndexEntriesOf(content, id: id) }
}

/// One slot of a section index: a section's label, or the bullet that stands for the labels
/// left out between two of them.
package enum _SectionIndexSlot: Equatable {
    case title(Int)
    case bullet
}

/// The slots iOS shows for `count` labels down a list `height` tall, measured on the iOS 27
/// simulator (`ios/list/section-index*`, Docs/elements/List.md "Section index"). A list holds
/// ⌊height / 13.8⌋ entries; with fewer than two entries or labels there is no index. When the
/// labels fit, all show. Otherwise an odd number of slots alternates labels and bullets: the
/// label after each bullet is one past the whole part of a running sum of (count − 2) /
/// (slots − 2), added once per slot in double precision (so 26 labels in 9 slots read
/// A • E • L • S • Y), and the last label is added when the slots did not end on it.
package func _sectionIndexSlots(count: Int, height: CGFloat) -> [_SectionIndexSlot] {
    let capacity = Int((height / _ListSectionIndex.entryCapacity).rounded(.down))
    guard count >= 2, capacity >= 2 else { return [] }
    if count <= capacity { return (0..<count).map { .title($0) } }
    let slots = capacity % 2 == 1 ? capacity : capacity - 1
    var result: [_SectionIndexSlot] = [.title(0)]
    var last = 0
    let step = slots > 2 ? Double(count - 2) / Double(slots - 2) : 0
    var sum = 0.0
    for slot in 1..<max(1, slots) {
        if slot % 2 == 1 {
            result.append(.bullet)
        } else {
            last = min(count - 1, Int(sum.rounded(.down)) + 1)
            result.append(.title(last))
        }
        sum += step
    }
    if last != count - 1 { result.append(.title(count - 1)) }
    return result
}

/// iOS 26's section index: the sections' labels down the list's trailing edge in the tint, each
/// a target that scrolls the list to its section, and a drag along the column scrolls to the
/// section under the finger as it moves. Measured on the iOS 27 simulator
/// (`ios/list/section-index*`): 11 pt semibold labels in 14 pt entries, centred in a 15 pt
/// column at the trailing edge and clipped to it; the entries centred down the list, running
/// past its ends when it is short; a list too short for every label thins them out with 6 pt
/// bullets in 12 pt entries (`_sectionIndexSlots`). One label alone shows no index.
struct _ListSectionIndex: View {
    let entries: [_SectionIndexEntry]
    let link: _SectionIndexLink
    nonisolated static let entryHeight: CGFloat = 14
    nonisolated static let bulletHeight: CGFloat = 12
    nonisolated static let bulletDiameter: CGFloat = 6
    nonisolated static let columnWidth: CGFloat = 15
    /// A list holds ⌊height / 13.8⌋ entries: 26 labels all show from 359 pt, 4 from 56, 3
    /// from 42 and 2 from 28 (the measured bound is 13.77 to 13.81).
    nonisolated static let entryCapacity: CGFloat = 13.8

    var body: some View {
        GeometryReader { geometry in
            let slots = _sectionIndexSlots(count: entries.count, height: geometry.size.height)
            let heights = slots.map { $0 == .bullet ? Self.bulletHeight : Self.entryHeight }
            let total = heights.reduce(0, +)
            VStack(spacing: 0) {
                ForEach(Array(slots.enumerated()), id: \.offset) { slot in
                    switch slot.element {
                    case .title(let index):
                        Text(verbatim: entries[index].label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(width: Self.columnWidth, height: Self.entryHeight)
                            .clipped()
                            .contentShape(Rectangle())
                            .onTapGesture { link.rows?.scrollToIndexedSection(entries[index]) }
                    case .bullet:
                        Circle().fill(Color.accentColor)
                            .frame(width: Self.bulletDiameter, height: Self.bulletDiameter)
                            .frame(width: Self.columnWidth, height: Self.bulletHeight)
                            .accessibilityHidden(true)
                    }
                }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 4).onChanged { drag in
                guard !slots.isEmpty else { return }
                // The finger's place down the column picks among every label, shown or not
                // (unmeasured: the harness cannot touch the index).
                let fraction = total > 0 ? drag.location.y / total : 0
                let index = Int((fraction * CGFloat(entries.count)).rounded(.down))
                link.rows?.scrollToIndexedSection(entries[min(max(0, index), entries.count - 1)])
            })
            .frame(width: Self.columnWidth, height: total)
            .position(x: geometry.size.width - Self.columnWidth / 2, y: geometry.size.height / 2)
        }
    }
}

/// The first section's header, pinned at the top of the list (macOS floats it above the rows;
/// its in-flow slot stays blank).
struct _ListPinnedHeader: View {
    let header: AnyView?
    let profile: _ListProfile

    var body: some View {
        if let header {
            ZStack(alignment: .bottom) {
                profile.background
                header
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, profile.margin)
                    .padding(.top, PlatformMetrics.listPinnedHeaderTextTop)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                VStack(spacing: 0) {
                    Color.black.opacity(PlatformMetrics.listPinnedHeaderShadowAlpha).frame(height: PlatformMetrics.listPinnedHeaderLine)
                    Color.black.opacity(PlatformMetrics.listPinnedHeaderLineAlpha).frame(height: PlatformMetrics.listPinnedHeaderLine)
                }
            }
            .frame(height: PlatformMetrics.listPinnedHeaderHeight + PlatformMetrics.listPinnedHeaderLine)
        }
    }
}

/// The title of the first section when its header is a `Text` (the pinned header case).
@MainActor
func _firstSectionTitle<Content: View>(of content: Content) -> String? {
    (content as? any _SectionHeaderProviding)?._headerTitle
    ?? (content as? any _TupleHeadProviding)?._headTitle
}

/// The first section's header view, pinned at the top of a macOS list (any header view, not
/// only a titled one: list/prominence).
func _firstSectionHeader<Content: View>(of content: Content) -> AnyView? {
    (content as? any _SectionHeaderProviding)?._headerView
    ?? (content as? any _TupleHeadProviding)?._headView
}

package protocol _SectionHeaderProviding {
    var _headerTitle: String? { get }
    var _headerView: AnyView? { get }
}

extension Section: _SectionHeaderProviding {
    package var _headerTitle: String? { (header as? Text)?.resolvedString }
    package var _headerView: AnyView? {
        guard !(header is EmptyView), let view = header as? any View else { return nil }
        return _eraseView(view)
    }
}

package protocol _TupleHeadProviding {
    var _headTitle: String? { get }
    var _headView: AnyView? { get }
}

/// A modified section (`headerProminence`, `listSectionSeparator`) still heads a list.
extension ModifiedContent: _SectionHeaderProviding where Content: _SectionHeaderProviding {
    package var _headerTitle: String? { content._headerTitle }
    package var _headerView: AnyView? { content._headerView }
}

extension TupleView: _TupleHeadProviding {
    package var _headTitle: String? {
        let mirror = Mirror(reflecting: value)
        guard let first = mirror.children.first?.value else { return nil }
        return (first as? any _SectionHeaderProviding)?._headerTitle
    }
    package var _headView: AnyView? {
        let mirror = Mirror(reflecting: value)
        guard let first = mirror.children.first?.value else { return nil }
        return (first as? any _SectionHeaderProviding)?._headerView
    }
}

/// Type-erases an existential view.
func _eraseView(_ view: any View) -> AnyView {
    func open<V: View>(_ view: V) -> AnyView { AnyView(view) }
    return open(view)
}

// The binding-backed `editActions:` lists are in EditableCollections.swift.

// MARK: - Swipe actions (Docs/elements/List.md)

/// The buttons a horizontal swipe on a row reveals at one edge (`swipeActions`).
public struct _SwipeActionSet {
    package let edge: HorizontalEdge
    package let allowsFullSwipe: Bool
    package let content: AnyView
}

package struct SwipeActionsKey: LayoutValueKey {
    package nonisolated(unsafe) static let defaultValue: [_SwipeActionSet] = []
}

/// Adds a set of swipe actions to the row's; the sets of both edges accumulate.
public struct _SwipeActionsModifier {
    package let set: _SwipeActionSet
}

extension _SwipeActionsModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        SwipeActionsNode(context)
    }
}

extension View {
    /// Adds custom swipe actions to a row in a list: a swipe from the edge reveals the buttons;
    /// with `allowsFullSwipe` a long swipe performs the first one. The buttons of one edge are
    /// declared outermost first.
    nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
        modifier(_SwipeActionsModifier(set: _SwipeActionSet(edge: edge, allowsFullSwipe: allowsFullSwipe, content: AnyView(content()))))
    }
}

/// A swipe action's cell: a full-height fill (red for the destructive role, else the tint or
/// grey) under a white label.
package struct _SwipeActionButtonStyle: ButtonStyle {
    package func makeBody(configuration: Configuration) -> some View {
        _SwipeActionCell(label: configuration.label, role: configuration.role)
    }
}

private struct _SwipeActionCell: View {
    let label: ButtonStyleConfiguration.Label
    let role: ButtonRole?
    @Environment(\._tint) private var tint

    var body: some View {
        let fill: Color = role == .destructive ? Color(red: 1, green: 59.0 / 255, blue: 48.0 / 255) : tint ?? Color(red: 142.0 / 255, green: 142.0 / 255, blue: 147.0 / 255)
        label
            .foregroundStyle(.white)
            .padding(.horizontal, PlatformMetrics.swipeActionPadding)
            .frame(minWidth: PlatformMetrics.swipeActionMinimumWidth, maxHeight: .infinity)
            .background(fill)
    }
}

// MARK: - Refreshable

/// An action that initiates a refresh operation (`refreshable`), read from the environment.
public struct RefreshAction: Sendable {
    package let action: @Sendable () async -> Void
    package init(_ action: @escaping @Sendable () async -> Void) { self.action = action }
    public func callAsFunction() async { await action() }
}

package struct RefreshKey: EnvironmentKey {
    package static let defaultValue: RefreshAction? = nil
}

extension EnvironmentValues {
    /// The refresh action the nearest `refreshable` modifier set, if any.
    public var refresh: RefreshAction? {
        get { self[RefreshKey.self] }
        set { self[RefreshKey.self] = newValue }
    }
}

extension View {
    /// Marks this view as refreshable: a pull past the threshold on a scroll view (touch, iOS)
    /// runs the action and shows a spinner until it returns.
    nonisolated public func refreshable(action: @escaping @MainActor @Sendable () async -> Void) -> some View {
        environment(\.refresh, RefreshAction(action))
    }
}

// MARK: - Looks (sw-list-looks, 2026-09-19): spacing, alternating rows, prominence, tints, outlines

/// The spacing between a list's sections (`listSectionSpacing`).
public enum ListSectionSpacing: Sendable, Equatable {
    case `default`
    case compact
    case custom(CGFloat)
}

/// Whether a list fills every other row (`alternatingRowBackgrounds`).
public enum AlternatingRowBackgroundBehavior: Sendable, Equatable {
    case automatic, enabled, disabled
}

/// The prominence of a section header (`headerProminence`).
public enum Prominence: Sendable, Equatable {
    case standard, increased
}

/// The tint a list applies to a row's items (`listItemTint`).
public enum ListItemTint: Sendable, Equatable {
    case fixed(Color)
    case preferred(Color)
    public static var monochrome: ListItemTint { .fixed(.gray) }
}

package struct ListRowSpacingKey: EnvironmentKey { package static let defaultValue: CGFloat? = nil }
package struct ListSectionSpacingKey: EnvironmentKey { package static let defaultValue: ListSectionSpacing? = nil }
package struct AlternatingRowBackgroundsKey: EnvironmentKey { package static let defaultValue: AlternatingRowBackgroundBehavior? = nil }
package struct HeaderProminenceKey: EnvironmentKey { package static let defaultValue: Prominence = .standard }
package struct ListItemTintKey: EnvironmentKey { package static let defaultValue: Color? = nil }
package struct ListSectionSeparatorKey: LayoutValueKey { package static let defaultValue: (Visibility, VerticalEdge.Set) = (.automatic, .all) }
package struct ListSectionSeparatorTintKey: LayoutValueKey { package static let defaultValue: (Color?, VerticalEdge.Set) = (nil, .all) }

/// The margins `listSectionMargins` set around a section.
package struct ListSectionMargins: Sendable {
    package var edges: Edge.Set
    package var length: CGFloat?
    /// The gap above the section, when the top edge is set to a length.
    package var top: CGFloat? { edges.contains(.top) ? length : nil }
}
private struct ListSectionMarginsKey: EnvironmentKey { static let defaultValue: ListSectionMargins? = nil }

extension EnvironmentValues {
    package var _listRowSpacing: CGFloat? {
        get { self[ListRowSpacingKey.self] }
        set { self[ListRowSpacingKey.self] = newValue }
    }
    package var _listSectionSpacing: ListSectionSpacing? {
        get { self[ListSectionSpacingKey.self] }
        set { self[ListSectionSpacingKey.self] = newValue }
    }
    package var _alternatingRowBackgrounds: AlternatingRowBackgroundBehavior? {
        get { self[AlternatingRowBackgroundsKey.self] }
        set { self[AlternatingRowBackgroundsKey.self] = newValue }
    }
    package var _headerProminence: Prominence {
        get { self[HeaderProminenceKey.self] }
        set { self[HeaderProminenceKey.self] = newValue }
    }
    /// `listSectionMargins`: the edges set and their length (`nil` keeps the default).
    package var _listSectionMargins: ListSectionMargins? {
        get { self[ListSectionMarginsKey.self] }
        set { self[ListSectionMarginsKey.self] = newValue }
    }
    package var _listItemTint: Color? {
        get { self[ListItemTintKey.self] }
        set { self[ListItemTintKey.self] = newValue }
    }
}

extension View {
    /// Sets the spacing between a list's rows.
    nonisolated public func listRowSpacing(_ spacing: CGFloat?) -> some View { environment(\._listRowSpacing, spacing) }
    /// Sets the spacing between a list's sections.
    nonisolated public func listSectionSpacing(_ spacing: ListSectionSpacing) -> some View { environment(\._listSectionSpacing, spacing) }
    /// iPadOS pointer effects on list rows: accepted without effect (macOS and the browser show none).
    nonisolated public func listRowHoverEffect(_ effect: HoverEffect?) -> some View { self }
    nonisolated public func listRowHoverEffectDisabled(_ disabled: Bool = true) -> some View { self }
    nonisolated public func listSectionSpacing(_ spacing: CGFloat) -> some View { environment(\._listSectionSpacing, .custom(spacing)) }
    /// Sets the margins around the sections in this view (iOS 26). A grouped list on iOS honors
    /// the top edge: the gap above the section, its header's if it has one, becomes `length`.
    /// Other edges are accepted without effect; a `nil` length keeps the default.
    nonisolated public func listSectionMargins(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        environment(\._listSectionMargins, ListSectionMargins(edges: edges, length: length))
    }
    /// Fills every other row of the lists in this view.
    nonisolated public func alternatingRowBackgrounds(_ behavior: AlternatingRowBackgroundBehavior = .enabled) -> some View {
        environment(\._alternatingRowBackgrounds, behavior)
    }
    /// Sets the prominence of section headers in this view.
    nonisolated public func headerProminence(_ prominence: Prominence) -> some View { environment(\._headerProminence, prominence) }
}

// MARK: - Outline groups (`List(_:children:)`, `OutlineGroup`)

/// A row of an outline: its depth, whether it discloses children and how to toggle them.
package struct _OutlineRow {
    package let depth: Int
    package let hasChildren: Bool
    package let isExpanded: Bool
    package let toggle: _ActionBox
}

package struct OutlineRowKey: LayoutValueKey {
    package static let defaultValue: _OutlineRow? = nil
}

/// How deep a row sits in an outline (children of an expanded row are one deeper).
package struct OutlineDepthKey: EnvironmentKey {
    package static let defaultValue = 0
}

extension EnvironmentValues {
    package var _outlineDepth: Int {
        get { self[OutlineDepthKey.self] }
        set { self[OutlineDepthKey.self] = newValue }
    }
}

/// A structure that computes views and disclosure groups on demand from an underlying
/// collection of tree-structured, identified data.
/// Its content is views (a list's rows) or table rows (a table's, from `init(_:children:)`).
public struct OutlineGroup<Data: RandomAccessCollection, ID: Hashable, Content> {
    package let data: Data
    package let idPath: KeyPath<Data.Element, ID>
    package let children: KeyPath<Data.Element, Data?>
    package let content: (Data.Element) -> Content

    package init(data: Data, idPath: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.idPath = idPath
        self.children = children
        self.content = content
    }

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, @ViewBuilder content: @escaping (Data.Element) -> Content) where Content: View {
        self.init(data: data, idPath: id, children: children, content: content)
    }
}

extension OutlineGroup: View where Content: View {
    public var body: some View {
        ForEach(data, id: idPath) { element in
            _OutlineItem(element: element, idPath: idPath, children: children, content: content, depth: 0)
        }
    }
}

extension OutlineGroup where Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ data: Data, children: KeyPath<Data.Element, Data?>, @ViewBuilder content: @escaping (Data.Element) -> Content) where Content: View {
        self.init(data, id: \.id, children: children, content: content)
    }

    /// A table's rows from a tree: a `TableRow` for each element, its children's rows nested
    /// under it (collapsed at first).
    public init(_ data: Data, children: KeyPath<Data.Element, Data?>) where Content == TableRow<Data.Element> {
        self.init(data: data, idPath: \.id, children: children, content: { TableRow($0) })
    }
}

extension OutlineGroup: TableRowContent where Content: TableRowContent, Data.Element: Identifiable, Content.TableRowValue == Data.Element {
    public typealias TableRowValue = Data.Element
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<OutlineGroup<Data, ID, Content>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        let group = content.value()
        return _TableRowOutputs(rows: group._outlineRows(group.data))
    }
}

extension OutlineGroup where Content: TableRowContent, Data.Element: Identifiable, Content.TableRowValue == Data.Element {
    /// Each element's rows, its children's nested under the last of them.
    nonisolated package func _outlineRows(_ data: Data) -> [_DeclaredTableRow<Data.Element>] {
        var result: [_DeclaredTableRow<Data.Element>] = []
        for element in data {
            var rows = _tableRows(content(element))
            if !rows.isEmpty, let kids = element[keyPath: children] {
                rows[rows.count - 1].children = _outlineRows(kids)
            }
            result += rows
        }
        return result
    }
}

/// One element of an outline: its row, then its children while expanded, a level deeper.
struct _OutlineItem<Data: RandomAccessCollection, ID: Hashable, Content: View>: View {
    let element: Data.Element
    let idPath: KeyPath<Data.Element, ID>
    let children: KeyPath<Data.Element, Data?>
    let content: (Data.Element) -> Content
    let depth: Int
    @State private var isExpanded = false

    var body: some View {
        let kids = element[keyPath: children]
        content(element)
            .environment(\._outlineDepth, depth)
            .layoutValue(key: OutlineRowKey.self, value: _OutlineRow(depth: depth, hasChildren: kids != nil, isExpanded: isExpanded, toggle: _ActionBox { isExpanded.toggle() }))
        if isExpanded, let kids {
            ForEach(kids, id: idPath) { child in
                _OutlineItem(element: child, idPath: idPath, children: children, content: content, depth: depth + 1)
            }
        }
    }
}

extension List {
    /// A list of tree-structured data: each row discloses its children (`OutlineGroup`).
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, Data.Element.ID, RowContent>, SelectionValue == Never,
          Data: RandomAccessCollection, Data.Element: Identifiable, RowContent: View
    {
        self.init { OutlineGroup(data, children: children, content: rowContent) }
    }

    public init<Data, ID, RowContent>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, ID, RowContent>, SelectionValue == Never, Data: RandomAccessCollection, ID: Hashable, RowContent: View
    {
        self.init { OutlineGroup(data, id: id, children: children, content: rowContent) }
    }

    /// A list of tree-structured data that selects a single row, any row at any depth.
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<SelectionValue?>?,
                                  @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection, Data.Element: Identifiable, RowContent: View
    {
        self.content = OutlineGroup(data, children: children, content: rowContent)
        self.selection = _ListSelection.single(selection)
    }

    /// A list of tree-structured data that selects several rows.
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<SelectionValue>>?,
                                  @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection, Data.Element: Identifiable, RowContent: View
    {
        self.content = OutlineGroup(data, children: children, content: rowContent)
        self.selection = _ListSelection.multiple(selection)
    }

    public init<Data, ID, RowContent>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, selection: Binding<SelectionValue?>?,
                                      @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, ID, RowContent>, Data: RandomAccessCollection, ID: Hashable, RowContent: View
    {
        self.content = OutlineGroup(data, id: id, children: children, content: rowContent)
        self.selection = _ListSelection.single(selection)
    }

    public init<Data, ID, RowContent>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<SelectionValue>>?,
                                      @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, ID, RowContent>, Data: RandomAccessCollection, ID: Hashable, RowContent: View
    {
        self.content = OutlineGroup(data, id: id, children: children, content: rowContent)
        self.selection = _ListSelection.multiple(selection)
    }
}
