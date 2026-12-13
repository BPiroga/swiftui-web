// TabView (Docs/elements/TabView.md): the macOS tab view, a segmented tab bar over a bordered
// content box; `tabItem`, `TabViewStyle`.
import WebFoundation   // LocalizedStringResource

/// A view that switches between multiple child views using interactive user interface elements.
public struct TabView<SelectionValue: Hashable, Content: View>: View {
    package let selection: Binding<SelectionValue>?
    package let content: Content

    /// Creates a tab view that switches by a selection binding matching the tabs' tags (or the
    /// values of its `Tab`s, which the builder types by the selection).
    public init(selection: Binding<SelectionValue>?, @TabContentBuilder<SelectionValue> content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    public var body: some View {
        if let selection {
            _TabViewHost(selection: _TabSelection(selection), content: AnyView(content))
        } else {
            _StatefulTabView(content: AnyView(content))
        }
    }
}

extension TabView where SelectionValue == Int {
    /// Creates a tab view that keeps its own selection (the first tab at first).
    public init(@TabContentBuilder<Int> content: () -> Content) {
        selection = nil
        self.content = content()
    }
}

// MARK: - The Tab API (iOS 18, macOS 15)

/// A type that provides content for a tab view: `Tab` and the views the builder joins. Its
/// `TabValue` is the selection value its tabs carry, so a tab's modifiers (`badge`) keep it.
@MainActor @preconcurrency
public protocol TabContent<TabValue>: View {
    associatedtype TabValue: Hashable
}

/// The builder of a tab view's tabs. Every tab is a view here, so it joins them as the view
/// builder does; a `Tab` (or a modified one) is typed by the tab view's selection, so
/// `Tab(value: .tasks)` names a case of the selection's type. Other views (`tabItem` content,
/// `ForEach`, sections) pass through as views.
@resultBuilder
public enum TabContentBuilder<SelectionValue: Hashable> {
    public static func buildExpression<C: TabContent>(_ content: C) -> C where C.TabValue == SelectionValue { content }
    @_disfavoredOverload
    public static func buildExpression<C: View>(_ content: C) -> C { content }

    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ content: C) -> C { content }
    public static func buildBlock<C0: View, C1: View>(_ c0: C0, _ c1: C1) -> TupleView<(C0, C1)> { TupleView((c0, c1)) }
    public static func buildBlock<C0: View, C1: View, C2: View>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleView<(C0, C1, C2)> { TupleView((c0, c1, c2)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleView<(C0, C1, C2, C3)> { TupleView((c0, c1, c2, c3)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleView<(C0, C1, C2, C3, C4)> { TupleView((c0, c1, c2, c3, c4)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleView<(C0, C1, C2, C3, C4, C5)> { TupleView((c0, c1, c2, c3, c4, c5)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleView<(C0, C1, C2, C3, C4, C5, C6)> { TupleView((c0, c1, c2, c3, c4, c5, c6)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View, C7: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleView<(C0, C1, C2, C3, C4, C5, C6, C7)> { TupleView((c0, c1, c2, c3, c4, c5, c6, c7)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View, C7: View, C8: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleView<(C0, C1, C2, C3, C4, C5, C6, C7, C8)> { TupleView((c0, c1, c2, c3, c4, c5, c6, c7, c8)) }
    public static func buildBlock<C0: View, C1: View, C2: View, C3: View, C4: View, C5: View, C6: View, C7: View, C8: View, C9: View>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> TupleView<(C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)> { TupleView((c0, c1, c2, c3, c4, c5, c6, c7, c8, c9)) }
    public static func buildOptional<C: View>(_ content: C?) -> C? { content }
    public static func buildIf<C: View>(_ content: C?) -> C? { content }
    public static func buildEither<T: View, F: View>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(storage: .trueContent(first)) }
    public static func buildEither<T: View, F: View>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(storage: .falseContent(second)) }
    public static func buildLimitedAvailability<C: View>(_ content: C) -> AnyView { AnyView(content) }
}

/// The role of a tab: `.search`, the tab iOS sets apart at the end of the bar.
public struct TabRole: Hashable, Sendable {
    package let tag: UInt8
    public static let search = TabRole(tag: 0)
    /// The tab a supported tab bar sets apart with a prominent look (iOS 27). The page's bar
    /// draws every tab alike, so the tab takes its place in the builder's order.
    public static var prominent: TabRole { TabRole(tag: 1) }
}

/// A tab of a tab view: its label (a title with a symbol or image) and its content, selected by
/// its value. A tab without a value is selected by its position.
public struct Tab<Value: Hashable, Content: View, Label: View>: TabContent {
    public typealias TabValue = Value
    nonisolated(unsafe) package let value: Value?
    nonisolated(unsafe) package let content: Content
    nonisolated(unsafe) package let label: Label
    package let role: TabRole?

    /// Creates a tab with a custom label (a role sets it apart: `.search` is the last tab, as
    /// on iOS, where it already is in the builder's order).
    nonisolated public init(value: Value, role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.value = value
        self.content = content()
        self.label = label()
        self.role = role
    }

    public var body: some View {
        if let value {
            leaf.tabItem { shownLabel }.tag(value)
        } else {
            leaf.tabItem { shownLabel }
        }
    }

    /// The label, or Search with a magnifying glass for a search tab without one.
    @ViewBuilder private var shownLabel: some View {
        if Label.self == EmptyView.self, role == .search {
            SwiftUIWebCore.Label("Search", systemImage: "magnifyingglass")
        } else {
            label
        }
    }

    /// The content, or a clear view when it is empty: an empty tab (a `.search` tab often is)
    /// still has its place in the bar, and the tab view finds tabs by their views.
    @ViewBuilder private var leaf: some View {
        if Content.self == EmptyView.self { Color.clear } else { content }
    }
}

/// The label of a tab made from a title and a system or catalog image.
public typealias DefaultTabLabel = SwiftUIWebCore.Label<Text, Image>

extension Tab where Label == DefaultTabLabel {
    /// Creates a tab with a title and a system image, selected by `value`.
    nonisolated public init(_ title: LocalizedStringKey, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    /// Creates a tab with a title and a catalog image, selected by `value`.
    nonisolated public init(_ title: LocalizedStringKey, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    /// Creates a tab selected by a value of an optional selection (`TabView(selection:)` over
    /// `T?`).
    nonisolated public init<T: Hashable>(_ title: LocalizedStringKey, systemImage: String, value: T, role: TabRole?,
                             @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, role: TabRole?,
                                                @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    nonisolated public init<T: Hashable>(_ title: LocalizedStringKey, image: String, value: T, role: TabRole?,
                             @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, role: TabRole?,
                                                @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }
}

// A title given as a localized string resource (as SFSafeSymbols' `Tab(_:systemSymbol:…)` passes
// one on): the label's text is the resource's string, as `Text(_:)` gives it.
extension Tab where Label == DefaultTabLabel {
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { Self.resourceLabel(titleResource, Image(systemName: systemImage)) }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { Self.resourceLabel(titleResource, Image(image)) }
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, role: TabRole?,
                                         @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { Self.resourceLabel(titleResource, Image(systemName: systemImage)) }
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, role: TabRole?,
                                         @ViewBuilder content: () -> Content) where Value == T? {
        self.init(value: .some(value), role: role, content: content) { Self.resourceLabel(titleResource, Image(image)) }
    }

    nonisolated static func resourceLabel(_ title: LocalizedStringResource, _ icon: Image) -> DefaultTabLabel {
        SwiftUIWebCore.Label { Text(title) } icon: { icon }
    }
}

extension Tab where Value == Never {
    /// Creates a tab with a custom label, selected by its position.
    nonisolated public init(role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        value = nil
        self.content = content()
        self.label = label()
        self.role = role
    }
}

extension Tab where Value == Never, Label == DefaultTabLabel {
    /// Creates a tab with a title and a system image, selected by its position.
    nonisolated public init(_ title: LocalizedStringKey, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    nonisolated public init(_ title: LocalizedStringKey, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { Self.resourceLabel(titleResource, Image(systemName: systemImage)) }
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { Self.resourceLabel(titleResource, Image(image)) }
    }
}

// MARK: - Sections and placement

/// A titled group of tabs. A sidebar shows the title over its tabs; the page's tab bar has no
/// sidebar, so the section's tabs join the bar in the builder's order and the title is kept.
/// The section is a view, so its tabs name their values in full (`Tab(value: Place.one)`), as
/// tabs inside a `ForEach` do.
public struct TabSection<Header: View, Content: View, Footer: View>: View {
    nonisolated(unsafe) package let header: Header
    nonisolated(unsafe) package let content: Content
    nonisolated(unsafe) package let footer: Footer

    /// Creates a section of tabs under a header view, with a footer.
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.content = content()
        self.header = header()
        self.footer = footer()
    }

    public var body: some View { content }
}

extension TabSection where Footer == EmptyView {
    /// Creates a section of tabs under a header view.
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header) { EmptyView() }
    }
}

extension TabSection where Header == EmptyView, Footer == EmptyView {
    /// Creates a section of tabs with no header.
    nonisolated public init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() }) { EmptyView() }
    }
}

extension TabSection where Header == Text, Footer == EmptyView {
    /// Creates a section of tabs titled by a localized string key.
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(titleKey) }) { EmptyView() }
    }

    /// Creates a section of tabs titled by a string.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(title) }) { EmptyView() }
    }
}

/// Where a tab shows when the tab view adapts to a sidebar: in the bar and the sidebar
/// (`pinned`), or in the sidebar only.
public struct TabPlacement: Hashable, Sendable {
    package let tag: UInt8
    public static let automatic = TabPlacement(tag: 0)
    public static let pinned = TabPlacement(tag: 1)
    public static let sidebarOnly = TabPlacement(tag: 2)
}

/// A tab with a placement: the tab itself, keeping its value for the builder. The page's bar
/// has no sidebar to keep a tab for, so every tab stays in the bar.
public struct _PlacedTab<Base: TabContent>: TabContent {
    public typealias TabValue = Base.TabValue
    package let base: Base
    package let placement: TabPlacement
    public var body: some View { base }
}

extension TabContent {
    /// Sets where the tab shows when the tab view adapts to a sidebar.
    public func tabPlacement(_ placement: TabPlacement) -> some TabContent<TabValue> {
        _PlacedTab(base: self, placement: placement)
    }
}

/// Whether an adaptable tab view starts as a tab bar or a sidebar.
public struct AdaptableTabBarPlacement: Hashable, Sendable {
    package let tag: UInt8
    public static let automatic = AdaptableTabBarPlacement(tag: 0)
    public static let tabBar = AdaptableTabBarPlacement(tag: 1)
    public static let sidebar = AdaptableTabBarPlacement(tag: 2)
}

extension View {
    /// Sets whether an adaptable tab view starts as a tab bar or a sidebar. The page draws a tab
    /// bar, so the placement is accepted and the bar stays.
    nonisolated public func defaultAdaptableTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement = .automatic) -> some View { self }

    /// Sets where an adaptable tab view's bar sits (iOS 27): accepted, as above.
    nonisolated public func defaultTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement) -> some View { self }
}

// MARK: - Badges

/// `badge`: a count or a text shown on the tab's item (iOS: a red capsule on the symbol).
public struct _BadgeModifier {
    package let text: String?
    package init(text: String?) { self.text = text }
}

extension _BadgeModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        BadgeNode(context)
    }
}

extension View {
    /// Generates a badge for the view from an integer value (0 shows none).
    nonisolated public func badge(_ count: Int) -> some View {
        modifier(_BadgeModifier(text: count == 0 ? nil : "\(count)"))
    }

    /// Generates a badge for the view from a text view.
    nonisolated public func badge(_ label: Text?) -> some View {
        modifier(_BadgeModifier(text: label?.resolvedString))
    }

    /// Generates a badge for the view from a localized string key.
    nonisolated public func badge(_ key: LocalizedStringKey?) -> some View {
        modifier(_BadgeModifier(text: key?.key))
    }

    /// Generates a badge for the view from a string.
    @_disfavoredOverload
    nonisolated public func badge<S: StringProtocol>(_ label: S?) -> some View {
        modifier(_BadgeModifier(text: label.map { String($0) }))
    }
}

/// A tab with a badge: the view badge on the tab, keeping the tab's value for the builder.
public struct _BadgedTab<Base: TabContent>: TabContent {
    public typealias TabValue = Base.TabValue
    package let base: Base
    package let text: String?
    public var body: some View { base.modifier(_BadgeModifier(text: text)) }
}

extension TabContent {
    /// Generates a badge for the tab from an integer value (0 shows none).
    public func badge(_ count: Int) -> some TabContent<TabValue> {
        _BadgedTab(base: self, text: count == 0 ? nil : "\(count)")
    }

    /// Generates a badge for the tab from a text view (nil shows none).
    public func badge(_ label: Text?) -> some TabContent<TabValue> {
        _BadgedTab(base: self, text: label?.resolvedString)
    }

    /// Generates a badge for the tab from a localized string key (nil shows none).
    public func badge(_ key: LocalizedStringKey?) -> some TabContent<TabValue> {
        _BadgedTab(base: self, text: key?.key)
    }
}

/// A tab view without a binding keeps its own selection by tab index.
package struct _StatefulTabView: View {
    package let content: AnyView
    @State private var selection = 0

    package init(content: AnyView) { self.content = content }

    package var body: some View {
        _TabViewHost(selection: _TabSelection($selection), content: content)
    }
}

/// A tab view's selection, type-erased (a class so field reflection ignores it): the selected
/// tag, and selecting a tag.
@MainActor
package final class _TabSelection {
    package let isSelected: (AnyHashable) -> Bool
    package let select: (AnyHashable) -> Void
    /// Reads the binding (observation tracking in a view body).
    package let read: () -> Void

    package init<V: Hashable>(_ binding: Binding<V>) {
        read = { _ = binding.wrappedValue }
        isSelected = { tag in (tag.base as? V).map { $0 == binding.wrappedValue } ?? false }
        select = { tag in if let value = tag.base as? V { binding.wrappedValue = value } }
    }
}

/// The primitive: the tab bar and the selected tab's content (`TabViewNode`).
public struct _TabViewHost {
    package let selection: _TabSelection
    package let content: AnyView
    @Environment(\._tabViewStyle) private var style
    @Environment(\._tabViewCustomization) private var customization
    @Environment(\.platformProfile) private var profile

    package init(selection: _TabSelection, content: AnyView) {
        self.selection = selection
        self.content = content
    }
}

extension _TabViewHost: View {
    public var body: some View {
        // Read the selection here so a change re-renders the tab view.
        selection.read()
        // And the customization, so a tab it hides or shows changes the bar.
        _ = customization?.wrappedValue
        if style._isPaged {
            return AnyView(_PagedTabViewPrimitive(selection: selection, content: content, showsIndex: style._indexDisplayMode.shows))
        }
        // The tabs' content reads where the bar is, as the layout node draws it.
        let placement: TabBarPlacement = profile.metrics.tabBarAtBottom ? .bottomBar : .topBar
        return AnyView(_TabViewPrimitive(selection: selection, content: content).environment(\._tabBarPlacement, placement))
    }
}

/// The page style's primitive: the tabs side by side, one in view (`PagedTabViewNode`).
public struct _PagedTabViewPrimitive {
    package let selection: _TabSelection
    package let content: AnyView
    package let showsIndex: Bool
    package init(selection: _TabSelection, content: AnyView, showsIndex: Bool) {
        self.selection = selection
        self.content = content
        self.showsIndex = showsIndex
    }
}

extension _PagedTabViewPrimitive: View {
    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_PagedTabViewPrimitive>) -> TypedNode<_PagedTabViewPrimitive> {
        PagedTabViewNode(context)
    }
}

public struct _TabViewPrimitive {
    package let selection: _TabSelection
    package let content: AnyView
    package init(selection: _TabSelection, content: AnyView) {
        self.selection = selection
        self.content = content
    }
}

extension _TabViewPrimitive: View {
    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_TabViewPrimitive>) -> TypedNode<_TabViewPrimitive> {
        TabViewNode(context)
    }
}

// MARK: - tabItem

/// `tabItem`: the label of a tab (its text titles the tab bar's segment).
public struct _TabItemModifier {
    package let label: AnyView
}

extension _TabItemModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        TabItemNode(context)
    }
}

extension View {
    /// Sets the tab bar item associated with this view.
    nonisolated public func tabItem<V: View>(@ViewBuilder _ label: () -> V) -> some View {
        modifier(_TabItemModifier(label: AnyView(label())))
    }
}

// MARK: - Styles

/// A specification for the appearance and interaction of a tab view.
@MainActor @preconcurrency
public protocol TabViewStyle {
    /// Whether the tabs are pages scrolled side by side (`page`) rather than a bar's choices.
    var _isPaged: Bool { get }
    /// The page style's index display mode (`always` for the other styles, which show no dots).
    var _indexDisplayMode: PageTabViewStyle.IndexDisplayMode { get }
}

extension TabViewStyle {
    public var _isPaged: Bool { false }
    public var _indexDisplayMode: PageTabViewStyle.IndexDisplayMode { .never }
}

/// The default tab view style: the macOS tab view, the iOS tab bar.
public struct DefaultTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that displays a tab bar when possible (the default look here).
public struct TabBarOnlyTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that adapts to a sidebar (the default look here).
public struct SidebarAdaptableTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that groups its sections (the default look here).
public struct GroupedTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that shows the tabs as pages scrolled side by side, with a page indicator.
public struct PageTabViewStyle: TabViewStyle {
    /// Whether the page indicator shows.
    public struct IndexDisplayMode: Hashable, Sendable {
        package let shows: Bool
        /// Shows the indicator when there is more than one page.
        public static let automatic = IndexDisplayMode(shows: true)
        public static let always = IndexDisplayMode(shows: true)
        public static let never = IndexDisplayMode(shows: false)
    }

    public var indexDisplayMode: IndexDisplayMode

    public init(indexDisplayMode: IndexDisplayMode = .automatic) {
        self.indexDisplayMode = indexDisplayMode
    }

    public var _isPaged: Bool { true }
    public var _indexDisplayMode: IndexDisplayMode { indexDisplayMode }
}

extension TabViewStyle where Self == DefaultTabViewStyle {
    public static var automatic: DefaultTabViewStyle { DefaultTabViewStyle() }
}
extension TabViewStyle where Self == TabBarOnlyTabViewStyle {
    public static var tabBarOnly: TabBarOnlyTabViewStyle { TabBarOnlyTabViewStyle() }
}
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle {
    public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { SidebarAdaptableTabViewStyle() }
}
extension TabViewStyle where Self == GroupedTabViewStyle {
    public static var grouped: GroupedTabViewStyle { GroupedTabViewStyle() }
}
extension TabViewStyle where Self == PageTabViewStyle {
    public static var page: PageTabViewStyle { PageTabViewStyle() }
    public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle { PageTabViewStyle(indexDisplayMode: indexDisplayMode) }
}

package struct TabViewStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: any TabViewStyle = MainActor.assumeIsolated { DefaultTabViewStyle() }
}

extension EnvironmentValues {
    package var _tabViewStyle: any TabViewStyle {
        get { self[TabViewStyleKey.self] }
        set { self[TabViewStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for the tab view within the current environment: the page style scrolls
    /// the tabs side by side; the others take the platform's bar.
    nonisolated public func tabViewStyle<S: TabViewStyle>(_ style: S) -> some View {
        environment(\._tabViewStyle, style)
    }
}

/// Where a tab view shows its tabs.
public struct TabBarPlacement: Hashable, Sendable {
    package let value: Int

    /// A bar along the bottom of the screen.
    public static let bottomBar = TabBarPlacement(value: 0)
    /// A bar along the top of the screen.
    public static let topBar = TabBarPlacement(value: 1)
    /// A sidebar.
    public static let sidebar = TabBarPlacement(value: 2)
    /// An ornament beside the window (visionOS).
    public static let ornament = TabBarPlacement(value: 3)
    /// A page indicator (watchOS).
    public static let pageIndicator = TabBarPlacement(value: 4)
}

package struct _TabBarPlacementKey: EnvironmentKey {
    package static let defaultValue: TabBarPlacement? = nil
}

extension EnvironmentValues {
    /// Where the enclosing tab view shows its tabs: the iOS profile's bar along the bottom, the
    /// macOS profile's segmented bar along the top. Nil outside a tab view, and in a paged one,
    /// whose dots are no bar.
    public var tabBarPlacement: TabBarPlacement? { self[_TabBarPlacementKey.self] }

    package var _tabBarPlacement: TabBarPlacement? {
        get { self[_TabBarPlacementKey.self] }
        set { self[_TabBarPlacementKey.self] = newValue }
    }
}
