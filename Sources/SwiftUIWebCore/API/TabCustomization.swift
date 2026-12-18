import WebFoundation   // LocalizedStringResource

// Tab view customization (iOS 18): a tab's customization identifier and default visibility,
// the customization a tab view keeps (which tabs show, the order of a section's tabs), and
// the tab modifiers that put a view modifier on a tab and keep it a tab. The page's tab bar
// has no editing sheet, so a customization changes only by code; a tab it hides, or a tab
// hidden by default, leaves the bar.

// MARK: - Behavior and customization

/// Whether a person can reorder or hide a tab of a customizable tab view.
public struct TabCustomizationBehavior: Hashable, Sendable {
    package let tag: UInt8
    /// The tab view decides (the tab can be reordered and hidden).
    public static let automatic = TabCustomizationBehavior(tag: 0)
    /// The tab can be reordered but not hidden.
    public static let reorderable = TabCustomizationBehavior(tag: 1)
    /// The tab can be neither reordered nor hidden.
    public static let disabled = TabCustomizationBehavior(tag: 2)
}

/// What a person has customized in a tab view: each tab's visibility in the tab bar and the
/// sidebar (by the tab's `customizationID`), and the order of each section's tabs. Keep it in
/// `@AppStorage` or `@SceneStorage`: it is `Codable`.
public struct TabViewCustomization: Equatable, Sendable, Codable {
    /// The visibilities of one tab.
    public struct TabCustomization: Equatable, Sendable {
        /// Whether the tab shows in the sidebar (`automatic` leaves it to the tab).
        public var sidebarVisibility: Visibility
        /// Whether the tab shows in the tab bar (`automatic` leaves it to the tab).
        public var tabBarVisibility: Visibility

        package init(sidebarVisibility: Visibility = .automatic, tabBarVisibility: Visibility = .automatic) {
            self.sidebarVisibility = sidebarVisibility
            self.tabBarVisibility = tabBarVisibility
        }

        package var isDefault: Bool { sidebarVisibility == .automatic && tabBarVisibility == .automatic }
    }

    /// The order of one section's tabs, by their customization identifiers.
    public struct SectionCustomization: Equatable, Sendable {
        package var order: [String]

        package init(order: [String] = []) { self.order = order }

        /// The customization identifiers of the section's tabs in the order the person chose
        /// (empty while the section keeps its declared order).
        public var tabOrder: [String] { order }

        /// Returns the section's tabs to their declared order.
        public mutating func resetTabOrder() { order = [] }
    }

    package var tabs: [String: TabCustomization] = [:]
    package var sections: [String: SectionCustomization] = [:]
    package var sectionOrder: [String] = []

    /// A customization that keeps every tab as declared.
    public init() {}

    /// The visibilities of the tab with this customization identifier.
    public subscript(tab id: String) -> TabCustomization {
        get { tabs[id] ?? TabCustomization() }
        set { tabs[id] = newValue.isDefault ? nil : newValue }
    }

    /// The order of the tabs of the section with this customization identifier.
    public subscript(section id: String) -> SectionCustomization {
        get { sections[id] ?? SectionCustomization() }
        set { sections[id] = newValue.order.isEmpty ? nil : newValue }
    }

    /// Returns every tab to its declared visibility.
    public mutating func resetVisibility() { tabs = [:] }

    /// Returns the sections to their declared order.
    public mutating func resetSectionOrder() { sectionOrder = [] }

    /// Whether the tab with this identifier shows in the tab bar, given its default visibility.
    package func showsInTabBar(_ id: String?, byDefault visibility: Visibility) -> Bool {
        let chosen = id.map { self[tab: $0].tabBarVisibility } ?? .automatic
        return (chosen == .automatic ? visibility : chosen) != .hidden
    }

    private enum CodingKeys: String, CodingKey { case tabs, sections, sectionOrder }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let tabs = try container.decodeIfPresent([String: [String: String]].self, forKey: .tabs) ?? [:]
        for (id, fields) in tabs {
            self.tabs[id] = TabCustomization(sidebarVisibility: Self.visibility(fields["sidebar"]), tabBarVisibility: Self.visibility(fields["tabBar"]))
        }
        let sections = try container.decodeIfPresent([String: [String]].self, forKey: .sections) ?? [:]
        for (id, order) in sections { self.sections[id] = SectionCustomization(order: order) }
        sectionOrder = try container.decodeIfPresent([String].self, forKey: .sectionOrder) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        var tabs: [String: [String: String]] = [:]
        for (id, tab) in self.tabs {
            tabs[id] = ["sidebar": Self.name(tab.sidebarVisibility), "tabBar": Self.name(tab.tabBarVisibility)]
        }
        try container.encode(tabs, forKey: .tabs)
        try container.encode(sections.mapValues(\.order), forKey: .sections)
        try container.encode(sectionOrder, forKey: .sectionOrder)
    }

    private static func name(_ visibility: Visibility) -> String {
        switch visibility {
        case .automatic: "automatic"
        case .visible: "visible"
        case .hidden: "hidden"
        }
    }

    private static func visibility(_ name: String?) -> Visibility {
        switch name {
        case "visible": .visible
        case "hidden": .hidden
        default: .automatic
        }
    }
}

package struct _TabViewCustomizationKey: EnvironmentKey {
    package static let defaultValue: Binding<TabViewCustomization>? = nil
}

extension EnvironmentValues {
    package var _tabViewCustomization: Binding<TabViewCustomization>? {
        get { self[_TabViewCustomizationKey.self] }
        set { self[_TabViewCustomizationKey.self] = newValue }
    }

    /// Whether the enclosing tab bar shows its sections (the page's bar joins them).
    public var isTabBarShowingSections: Bool { false }
}

extension View {
    /// Keeps the customization of this tab view in `customization`: tabs it hides leave the bar.
    nonisolated public func tabViewCustomization(_ customization: Binding<TabViewCustomization>?) -> some View {
        environment(\._tabViewCustomization, customization)
    }
}

// MARK: - Tab traits

/// A tab's customization identifier, read by the tab view from the tab's leaf.
package struct _TabCustomizationIDKey: LayoutValueKey {
    package static let defaultValue: String? = nil
}

/// A tab's visibility in the tab bar while the customization leaves it alone.
package struct _TabDefaultVisibilityKey: LayoutValueKey {
    package static let defaultValue: Visibility = .automatic
}

/// A tab as a plain view, so a view modifier on it is the view modifier and not the tab one.
public struct _TabAsView<Base: View>: View {
    package let base: Base
    public var body: some View { base }
}

/// A tab with a view modifier on it: still a tab of the base's value.
public struct _ModifiedTabContent<Base: TabContent, Modified: View>: TabContent {
    public typealias TabValue = Base.TabValue
    package let modified: Modified

    package init(_ base: Base.Type, modified: Modified) { self.modified = modified }

    public var body: some View { modified }
}

extension TabContent {
    /// The tab as a plain view.
    private var _view: _TabAsView<Self> { _TabAsView(base: self) }

    /// Names the tab for a customization: the tab view looks the tab up by this identifier.
    public func customizationID(_ id: String) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.layoutValue(key: _TabCustomizationIDKey.self, value: id))
    }

    /// Sets whether a person can reorder or hide the tab (kept: the page's bar has no editor).
    public func customizationBehavior(_ behavior: TabCustomizationBehavior, for placements: AdaptableTabBarPlacement...) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view)
    }

    /// Sets the tab's visibility while the customization leaves it alone: hidden in the tab bar
    /// (`.tabBar`, or no placement or `.automatic`) takes the tab out of the bar.
    public func defaultVisibility(_ visibility: Visibility, for placements: AdaptableTabBarPlacement...) -> some TabContent<TabValue> {
        let tabBar = placements.isEmpty || placements.contains(.automatic) || placements.contains(.tabBar)
        return _ModifiedTabContent(Self.self, modified: _view.layoutValue(key: _TabDefaultVisibilityKey.self, value: tabBar ? visibility : .automatic))
    }

    /// Hides the tab: it leaves the tab bar.
    public func hidden(_ hidden: Bool = true) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _TabHiddenView(base: self, isHidden: hidden))
    }

    /// Disables the tab: its segment cannot be selected and its content is disabled.
    public func disabled(_ disabled: Bool) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.disabled(disabled))
    }

    /// Adds a context menu to the tab's content.
    public func contextMenu<MenuItems: View>(@ViewBuilder menuItems: () -> MenuItems) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.contextMenu(menuItems: menuItems))
    }

    /// Presents a popover from the tab's content while `isPresented` is true.
    public func popover<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                       arrowEdge: Edge? = nil, @ViewBuilder content: @escaping () -> Content) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content))
    }

    /// Presents a popover from the tab's content for the item while it is not nil.
    public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                                           arrowEdge: Edge? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.popover(item: item, attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge, content: content))
    }

    /// Adds swipe actions to the tab's row in a sidebar (kept: the page's bar has no sidebar).
    public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.swipeActions(edge: edge, allowsFullSwipe: allowsFullSwipe, content: content))
    }

    /// Makes the tab's content a drag source for `payload`.
    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.draggable(payload()))
    }

    /// Makes the tab's content a drop destination for dragged values of `type`.
    public func dropDestination<T: Transferable>(for type: T.Type = T.self, action: @escaping ([T]) -> Void) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.dropDestination(for: type, action: { values, _ in action(values); return true }))
    }

    /// Sets whether the tab activates when a drag hovers over it.
    public func springLoadingBehavior(_ behavior: SpringLoadingBehavior) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view.springLoadingBehavior(behavior))
    }

    /// Adds actions to a section's header in a sidebar (kept: the page's bar has no sidebar).
    public func sectionActions<Content: View>(@ViewBuilder content: () -> Content) -> some TabContent<TabValue> {
        _ModifiedTabContent(Self.self, modified: _view)
    }
}

/// A tab that leaves the bar while hidden.
public struct _TabHiddenView<Base: View>: View {
    package let base: Base
    package let isHidden: Bool
    public var body: some View {
        if !isHidden { base }
    }
}

// MARK: - Containers of tabs

extension TabSection: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue
}

extension ForEach: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue
}

extension Group: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue
}

extension Optional: TabContent where Wrapped: TabContent {
    public typealias TabValue = Wrapped.TabValue
}

/// An `if`/`else` of tabs (or of loops of them) is tab content when both branches carry the
/// same value, so a section of conditional tabs takes tab modifiers such as `tabPlacement`.
extension _ConditionalContent: TabContent where TrueContent: TabContent, FalseContent: TabContent,
                                                 TrueContent.TabValue == FalseContent.TabValue {
    public typealias TabValue = TrueContent.TabValue
}

extension TabSection {
    // A section that lists several tabs side by side is a view of a tuple, not tab content;
    // its tab modifiers still apply, as on Apple's `TabSection`, and return the section so they
    // chain. A section of tab content takes the tab versions above these.

    /// Sets where the section's tabs show when the tab view adapts to a sidebar.
    @_disfavoredOverload
    public func tabPlacement(_ placement: TabPlacement) -> TabSection { self }

    /// Names the section for a customization (kept: the page's bar customizes its tabs).
    @_disfavoredOverload
    public func customizationID(_ id: String) -> TabSection { self }

    /// Sets the section's visibility: hidden in the tab bar (`.tabBar`, or no placement or
    /// `.automatic`) takes its tabs out of the bar.
    @_disfavoredOverload
    public func defaultVisibility(_ visibility: Visibility, for placements: AdaptableTabBarPlacement...) -> some View {
        let tabBar = placements.isEmpty || placements.contains(.automatic) || placements.contains(.tabBar)
        return _TabHiddenView(base: self, isHidden: tabBar && visibility == .hidden)
    }

    /// Sets whether a person can reorder or hide the section (kept: the page's bar has no editor).
    @_disfavoredOverload
    public func customizationBehavior(_ behavior: TabCustomizationBehavior, for placements: AdaptableTabBarPlacement...) -> TabSection { self }

    /// Adds actions to the section's header in a sidebar (kept: the page's bar has no sidebar).
    @_disfavoredOverload
    public func sectionActions<Actions: View>(@ViewBuilder content: () -> Actions) -> TabSection { self }
}

// MARK: - Search activation, sidebar and bottom accessory

/// How a search tab starts its search when selected.
public struct TabSearchActivation: Hashable, Sendable {
    package let tag: UInt8
    /// The platform decides.
    public static let automatic = TabSearchActivation(tag: 0)
    /// Selecting the search tab focuses its search field.
    public static let searchTabSelection = TabSearchActivation(tag: 1)
}

/// Where a tab view's bottom accessory shows: over the tab bar (`expanded`) or in it (`inline`).
public struct TabViewBottomAccessoryPlacement: Hashable, Sendable {
    package let tag: UInt8
    public static let expanded = TabViewBottomAccessoryPlacement(tag: 0)
    public static let inline = TabViewBottomAccessoryPlacement(tag: 1)
}

package struct _TabViewBottomAccessoryPlacementKey: EnvironmentKey {
    package static let defaultValue: TabViewBottomAccessoryPlacement? = nil
}

extension EnvironmentValues {
    /// Where the bottom accessory around this view shows: `expanded` inside the accessory the
    /// page draws over its tab bar, nil elsewhere.
    public var tabViewBottomAccessoryPlacement: TabViewBottomAccessoryPlacement? {
        get { self[_TabViewBottomAccessoryPlacementKey.self] }
        set { self[_TabViewBottomAccessoryPlacementKey.self] = newValue }
    }
}

/// A tab view with an accessory over its bar: a capsule of the accessory's content above the
/// bottom tab bar (at the bottom edge where the bar is at the top).
public struct _TabBottomAccessoryView<Base: View, Accessory: View>: View {
    nonisolated(unsafe) package let base: Base
    nonisolated(unsafe) package let accessory: Accessory
    package let isEnabled: Bool

    nonisolated package init(base: Base, accessory: Accessory, isEnabled: Bool) {
        self.base = base
        self.accessory = accessory
        self.isEnabled = isEnabled
    }

    public var body: some View {
        base.overlay(alignment: .bottom) {
            if isEnabled {
                accessory
                    .environment(\.tabViewBottomAccessoryPlacement, .expanded)
                    .frame(maxWidth: .infinity, minHeight: PlatformMetrics.tabBarCapsuleHeight - 14)
                    .padding(.horizontal, 16)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.horizontal, PlatformMetrics.tabBarCapsuleSideInset)
                    .padding(.bottom, Self.offset)
            }
        }
    }

    /// The accessory's distance from the bottom: above the bar where it is at the bottom.
    private static var offset: CGFloat {
        PlatformMetrics.tabBarAtBottom
            ? PlatformMetrics.tabBarCapsuleBottomInset + PlatformMetrics.tabBarCapsuleHeight + 8
            : PlatformMetrics.tabBarCapsuleBottomInset
    }
}

extension View {
    /// Sets how a search tab starts its search when selected (kept: the page's search tab shows
    /// its content).
    nonisolated public func tabViewSearchActivation(_ activation: TabSearchActivation) -> some View { self }

    /// Adds a view over the tab bar, as iOS 26 shows a now-playing bar.
    nonisolated public func tabViewBottomAccessory<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        _TabBottomAccessoryView(base: self, accessory: content(), isEnabled: true)
    }

    /// Adds a view over the tab bar while `isEnabled` is true.
    nonisolated public func tabViewBottomAccessory<Content: View>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View {
        _TabBottomAccessoryView(base: self, accessory: content(), isEnabled: isEnabled)
    }

    /// Adds a header to the tab view's sidebar (kept: the page's tab view has no sidebar).
    nonisolated public func tabViewSidebarHeader<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// Adds a footer to the tab view's sidebar (kept: the page's tab view has no sidebar).
    nonisolated public func tabViewSidebarFooter<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// Adds a bottom bar to the tab view's sidebar (kept: the page's tab view has no sidebar).
    nonisolated public func tabViewSidebarBottomBar<Content: View>(@ViewBuilder content: () -> Content) -> some View { self }

    /// Puts views in the toolbar of a region of this container's own, like a tab view's sidebar
    /// (kept: the page's tab view has no sidebar).
    nonisolated public func contentToolbar<Content: View>(for placement: ContentToolbarPlacement, @ViewBuilder content: () -> Content) -> some View { self }
}

/// A region of a container's interface with its own toolbar, for `contentToolbar(for:content:)`.
public struct ContentToolbarPlacement: Hashable, Sendable {
    package let name: String
    package init(name: String) { self.name = name }

    /// The sidebar of a tab view in the sidebar-adaptable style.
    public static let tabViewSidebar = ContentToolbarPlacement(name: "tabViewSidebar")
}

// MARK: - Tabs without a role or label

extension Tab {
    /// Creates a tab with a custom label, selected by `value`.
    nonisolated public init(value: Value, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(value: value, role: nil, content: content, label: label)
    }
}

extension Tab where Value == Never {
    /// Creates a tab with a custom label, selected by its position.
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(role: nil, content: content, label: label)
    }
}

extension Tab where Label == EmptyView {
    /// Creates a tab with no label, selected by `value` (a search tab takes the search label).
    nonisolated public init(value: Value, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: nil, content: content) { EmptyView() }
    }

    /// Creates a tab with a role and no label, selected by `value`: a `.search` tab is the
    /// search tab, titled Search with a magnifying glass.
    nonisolated public init(value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(value: value, role: role, content: content) { EmptyView() }
    }
}

extension Tab where Value == Never, Label == EmptyView {
    /// Creates a tab with no label, selected by its position.
    nonisolated public init(@ViewBuilder content: () -> Content) {
        self.init(role: nil, content: content) { EmptyView() }
    }

    /// Creates a tab with a role and no label, selected by its position.
    nonisolated public init(role: TabRole?, @ViewBuilder content: () -> Content) {
        self.init(role: role, content: content) { EmptyView() }
    }
}

extension Tab where Label == DefaultTabLabel {
    /// Creates a tab with a title and a system image, selected by `value`.
    nonisolated public init(_ title: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(title, systemImage: systemImage, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(title, systemImage: systemImage, value: value, role: nil, content: content)
    }

    /// Creates a tab with a title and a catalog image, selected by `value`.
    nonisolated public init(_ title: LocalizedStringKey, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(title, image: image, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(title, image: image, value: value, role: nil, content: content)
    }

    nonisolated public init<T: Hashable>(_ title: LocalizedStringKey, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(title, systemImage: systemImage, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(title, systemImage: systemImage, value: value, role: nil, content: content)
    }

    nonisolated public init<T: Hashable>(_ title: LocalizedStringKey, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(title, image: image, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, T: Hashable>(_ title: S, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(title, image: image, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(titleResource, systemImage: systemImage, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, value: Value, @ViewBuilder content: () -> Content) {
        self.init(titleResource, image: image, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, systemImage: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(titleResource, systemImage: systemImage, value: value, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<T: Hashable>(_ titleResource: LocalizedStringResource, image: String, value: T, @ViewBuilder content: () -> Content) where Value == T? {
        self.init(titleResource, image: image, value: value, role: nil, content: content)
    }
}

extension Tab where Value == Never, Label == DefaultTabLabel {
    /// Creates a tab with a title and a system image, selected by its position.
    nonisolated public init(_ title: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(title, systemImage: systemImage, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(title, systemImage: systemImage, role: nil, content: content)
    }

    /// Creates a tab with a title and a catalog image, selected by its position.
    nonisolated public init(_ title: LocalizedStringKey, image: String, @ViewBuilder content: () -> Content) {
        self.init(title, image: image, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, @ViewBuilder content: () -> Content) {
        self.init(title, image: image, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(titleResource, systemImage: systemImage, role: nil, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, @ViewBuilder content: () -> Content) {
        self.init(titleResource, image: image, role: nil, content: content)
    }
}
