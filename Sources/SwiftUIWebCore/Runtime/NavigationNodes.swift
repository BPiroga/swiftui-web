// Navigation stack runtime: the stack keeps its root and one node per pushed entry, all laid out
// under their own bars, paints the top one, and takes its size from it (Docs/elements/Navigation.md).
// On iOS a push or pop slides between the two screens and a pushed screen's bar carries a back
// button (Docs/elements/iOS.md).

@MainActor
package final class NavigationStackNode: LayoutNode<_NavigationStackHost>, _FrameSubscriber {
    package private(set) var root: TypedNode<AnyView>!
    package private(set) var context: _NavigationContext!

    /// One pushed view.
    package final class Entry {
        package enum Kind { case value(AnyHashable), view, presented(Binding<Bool>, owner: ObjectIdentifier) }
        package let kind: Kind
        package var view: AnyView?
        package var node: ViewNode?
        /// Whether the screen sits under a large-title bar; assumed until its content is read.
        var largeBar = true
        /// Whether its content has scrolled the large title away (the bar is the inline one).
        var collapsed = false
        init(kind: Kind, view: AnyView?) { self.kind = kind; self.view = view }
    }

    package private(set) var entries: [Entry] = []
    private var lastValues: [AnyHashable] = []
    /// Destination builders registered by `navigationDestination(for:)` in the subtree, by type.
    package var destinations: [ObjectIdentifier: _NavigationDestinationBuilder] = [:]
    /// The back button in the bar over a pushed screen (iOS): hit-tested as a child, painted with the bar.
    private var backButton: NavigationBackButtonNode!
    /// A push or pop sliding between two screens (iOS), and its progress: a paint-only
    /// animation driven by the frame subscribers, so the page is not laid out again each frame.
    private var slide: Slide?
    /// How far the upper screen of the slide covers the lower one, in thousandths: a spring
    /// (or a finger, `isSwiping`) moves it, so a movement can turn back on its way.
    private var slideSpring: MotionSpring?
    private var slideClock: Double?
    private var isSwiping = false
    private var slideIsSubscribed = false
    /// The bars' hosted items per screen, kept while a slide shows two screens.
    private var chromes: [ObjectIdentifier: ScreenChrome] = [:]
    /// The bars of the last layout, for painting and scrolling without searching the screens.
    private var laidOutBars: [Bar?] = []
    /// iOS (ios/search): the `searchable` field at the bottom of the top screen, and the scope
    /// bar under the hidden bar while the search is presented; laid out with the screens.
    private var searchBar: TypedNode<AnyView>?
    private var scopeBar: TypedNode<AnyView>?
    /// iOS (ios/sheet/nav): the `toolbar` items in the screens' subtrees, shown as pills in the
    /// top screen's bar; a hosted subtree like the search chrome, hit tested as a child.
    private var toolbarSources: [ToolbarSource] = []
    /// The top screen's bottom toolbar (`.bottomBar` items), and whether it shows this pass.
    private var bottomItemsBar: TypedNode<AnyView>?
    /// The top bar's title as a control (iOS): a menu when the title is a binding or has a
    /// `toolbarTitleMenu`, and the field that renames the binding.
    private var titleBar: TypedNode<AnyView>?
    /// Whether the top bar's title is the rename field (its menu's Rename was chosen).
    private var renamingTitle = false
    private var bottomBarShown = false

    package func registerToolbar(_ node: ViewNode, items: [_ToolbarItemData]) {
        let items = usesDeviceBars ? items : items.filter { !$0.isSpacer }
        if let index = toolbarSources.firstIndex(where: { $0.node === node }) {
            toolbarSources[index].items = items
        } else {
            toolbarSources.append(ToolbarSource(node: node, items: items))
        }
        runtime.requestLayout(invalidatingSizes: true)
    }

    package func unregisterToolbar(_ node: ViewNode) {
        toolbarSources.removeAll { $0.node === node || $0.node == nil }
        runtime.requestLayout(invalidatingSizes: true)
    }

    /// The items whose `toolbar` sits in one of `nodes`' subtrees (a screen's).
    private func toolbarItems(over nodes: [ViewNode]) -> [_ToolbarItemData] {
        // An iPhone's bar shows an outer `toolbar`'s items before those of the views inside it.
        (usesDeviceBars ? toolbarSources.reversed() : toolbarSources).filter { source in
            guard let node = source.node, node.isMounted else { return false }
            var current: ViewNode? = node
            while let candidate = current {
                if nodes.contains(where: { $0 === candidate }) { return true }
                if candidate === self { return false }
                current = candidate.parent
            }
            return false
        }.flatMap(\.items)
    }

    /// The items over one screen: its toolbar's and, on iOS 26, the views standing for its large
    /// title and subtitle.
    @MainActor private final class ScreenChrome {
        var items: TypedNode<AnyView>?
        var largeTitle: TypedNode<AnyView>?
        func unmount() {
            items?.unmount()
            items = nil
            largeTitle?.unmount()
            largeTitle = nil
        }
    }

    private func key(of screen: Screen) -> ObjectIdentifier { screen.entry.map { ObjectIdentifier($0) } ?? ObjectIdentifier(self) }

    /// An iPhone whose bars sit in the device's safe area: the stack reaches the window's edges,
    /// a screen that scrolls runs under its bar and only its content is inset.
    private var usesDeviceBars: Bool { environment.platformProfile.metrics.barsUseDeviceSafeArea }
    override package var extendsIntoSafeArea: Bool { usesDeviceBars }

    /// Inside a sheet (ios/sheet/nav) the bar sits `sheetNavigationBarTopInset` lower; an iPhone
    /// without a Home button has its safe area above it.
    private var barTopInset: CGFloat { sheetInset + (usesDeviceBars ? safeAreaOverlap.top : 0) }

    private var sheetInset: CGFloat {
        guard environment.platformProfile.isIOS else { return 0 }
        var current = parent
        while let node = current {
            if let presentation = node as? PresentationNode {
                return presentation.kind == .sheet && !presentation.options.fullScreen ? environment.platformProfile.metrics.sheetNavigationBarTopInset : 0
            }
            if node is NavigationStackNode { return 0 }
            current = node.parent
        }
        return 0
    }

    package init(_ context: _NodeContext<_NavigationStackHost>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        self.context = _NavigationContext(stack: self)
        backButton = NavigationBackButtonNode(_NodeContext(view: _NavigationBackButton(), parent: self, environment: context.environment))
        root = AnyView._makeNode(_NodeContext(view: context.view.root, parent: self, environment: contentEnvironment(large: rootLarge)))
        lastValues = context.view.values
        _ = reconcile(with: context.view.values)
        settleBarModes(force: false)
    }

    /// The environment of the root (`pushed` false) or of a pushed destination.
    private func contentEnvironment(large: Bool, pushed: Bool = false) -> EnvironmentValues {
        var environment = environment
        environment._navigationContext = context
        environment.dismiss = DismissAction { [weak self] in self?.pop() }
        if pushed { environment.isPresented = true }
        environment._underNavigationBar = environment.platformProfile.isIOS && large
        environment._navigationBarOverhang = environment.platformProfile.isIOS
            ? (large ? environment.platformProfile.metrics.navigationBarLargeHeight : environment.platformProfile.metrics.navigationBarInlineHeight)
                + sheetInset + (usesDeviceBars ? runtime.safeAreaInsets.top : 0) : 0
        return environment
    }

    /// Whether the root sits under a large-title bar (iOS lists drop their top inset there).
    /// Assumed until the content is mounted and its display mode read; corrected in a second pass.
    private var rootLarge = true
    private var rootCollapsed = false

    private func settleBarModes(force: Bool) {
        guard environment.platformProfile.isIOS else { return }
        var previousLarge = false
        for (index, screen) in screens.enumerated() {
            let bar = bar(over: screen.nodes, index: index, previousLarge: previousLarge, hiddenBySearch: false)
            previousLarge = bar?.large ?? false
            let actual = bar?.large ?? false
            if let entry = screen.entry {
                if entry.largeBar != actual {
                    entry.largeBar = actual
                    refresh(entry, force: force)
                }
            } else if rootLarge != actual {
                rootLarge = actual
                root.update(view: view.root, environment: contentEnvironment(large: actual), force: force)
            }
        }
    }

    // MARK: Screens and their iOS bars

    /// The root and each pushed entry that has a node, bottom to top.
    private struct Screen {
        let nodes: [ViewNode]
        let entry: Entry?
    }

    private var screens: [Screen] {
        [Screen(nodes: root.layoutChildren, entry: nil)] + entries.compactMap { entry in entry.node.map { Screen(nodes: $0.layoutChildren, entry: entry) } }
    }

    /// The layout nodes of the root and of each pushed view, bottom to top.
    private var groups: [[ViewNode]] { screens.map(\.nodes) }

    /// The bar over a screen: its title and display mode come from the modifiers in the
    /// screen's subtree (ios/nav/basic: a 117 pt bar with the large title; ios/nav/inline: 64),
    /// and a pushed screen gets a back button unless it hides it (ios/nav/push*).
    private struct Bar {
        /// The title drawn (nil for an untitled bar: `navigationTitle("")` with items, ios/sheet/nav).
        var title: String?
        /// A large-title bar (the screen's content lays out under it without its own top inset).
        var large: Bool
        /// Whether the large title is scrolled away, leaving the inline bar (ios/nav/scroll).
        var collapsed: Bool
        var back: Bool
        var height: CGFloat
        var items: [_ToolbarItemData]
        /// The binding behind the title (`navigationTitle(_: Binding<String>)`), which the title
        /// menu's Rename edits.
        var rename: Binding<String>? = nil
        /// The screen's `toolbarTitleMenu`.
        var menu: AnyView? = nil
        /// The screen's `navigationSubtitle`, drawn under the inline title.
        var subtitle: String? = nil
        /// The items standing for the large title and subtitle (`ToolbarItemPlacement.largeTitle`).
        var largeItems: [_ToolbarItemData] = []
        /// The large title's own height, which the scroll takes away.
        var collapse: CGFloat = 0
        /// What the search field's drawer adds under the title (`navigationBarDrawer`), which the
        /// scroll takes away first.
        var drawer: CGFloat = 0
        var showsLargeTitle: Bool { large && !collapsed }
        /// Whether the inline title is a control (a chevron that opens the title menu), mounted
        /// as `titleBar` rather than drawn (#649). A large title stays text.
        var titleIsControl: Bool { title != nil && !showsLargeTitle && (rename != nil || menu != nil) }
    }

    /// The bar over screen `index` whose nodes are `nodes`, or nil when nothing shows one: an
    /// untitled root, or a pushed screen with neither a title nor a back button (ios/nav/push-noback
    /// fills the whole stack). `.automatic` inherits the previous screen's large title.
    /// A back at the root (a compact split view's detail, shown by a sidebar selection): its
    /// bar carries a back button, and popping the root runs this.
    package var rootBack: (@MainActor () -> Void)? {
        didSet { if (oldValue == nil) != (rootBack == nil) { runtime.requestLayout() } }
    }

    /// The back at the root: this stack's own or, for a stack that is the content of an
    /// enclosing stack's root with nothing pushed (an app's `NavigationStack` in a split view's
    /// detail), the enclosing stack's.
    private var effectiveRootBack: (@MainActor () -> Void)? {
        if let rootBack { return rootBack }
        var node = parent
        while let current = node, !(current is PresentationNode) {
            if let stack = current as? NavigationStackNode { return stack.entries.isEmpty ? stack.rootBack : nil }
            node = current.parent
        }
        return nil
    }

    /// Whether a navigation stack sits in `node`'s subtree outside any presentation: that stack
    /// draws the screen's bar (a split view's detail wrapping its own `NavigationStack`).
    private static func holdsStack(_ node: ViewNode) -> Bool {
        node.structuralChildren.contains { child in
            !(child is PresentationNode) && (child is NavigationStackNode || holdsStack(child))
        }
    }

    private func bar(over nodes: [ViewNode], index: Int, previousLarge: Bool, collapsed: Bool = false, hiddenBySearch: Bool = true) -> Bar? {
        guard environment.platformProfile.isIOS, let top = nodes.first else { return nil }
        if nodes.contains(where: Self.holdsStack) { return nil }
        // A presented search hides the bar (ios/search/active) unless the search keeps it; the
        // content still lays out as under its bar (`settleBarModes`: the list keeps no top inset).
        let search = search(over: nodes)
        let inDrawer = search.map(usesDrawer) ?? false
        if hiddenBySearch, let search, search.isPresented, !search.searchSource.keepsBar {
            // The drawer's field takes the place of the bar's title and buttons.
            guard inDrawer else { return nil }
            return Bar(title: nil, large: false, collapsed: false, back: false, height: barTopInset + environment.platformProfile.metrics.navigationBarInlineHeight, items: [])
        }
        let titleProvider = top.descendants(where: { $0.declares && $0 is any _NavigationTitleProviding }).first as? any _NavigationTitleProviding
        let title = titleProvider?._navigationTitle
        let menu = (top.descendants(where: { $0.declares && $0 is any _ToolbarTitleMenuProviding }).first as? any _ToolbarTitleMenuProviding)?._titleMenu
        let mode = (top.descendants(where: { $0.declares && $0 is any _NavigationTitleDisplayModeProviding }).first as? any _NavigationTitleDisplayModeProviding)?._titleDisplayMode ?? .automatic
        let hidesBack = (top.descendants(where: { $0.declares && $0 is any _NavigationBackButtonHiddenProviding }).first as? any _NavigationBackButtonHiddenProviding)?._hidesBackButton ?? false
        let back = (index > 0 || effectiveRootBack != nil) && !hidesBack
        let all = toolbarItems(over: nodes)
        let items = all.filter(\.placement.isInIOSNavigationBar)
        let largeItems = all.filter { $0.placement.iOSGroup == .largeTitle }
        guard title != nil || back || !items.isEmpty else { return nil }
        var large: Bool
        switch mode {
        case .inline: large = false
        case .large: large = true
        default: large = index == 0 || previousLarge
        }
        // An empty title (ios/sheet/nav) is an inline bar with nothing to draw; a principal item
        // takes the title's place in the inline bar (UIKit's titleView: the title is not drawn).
        if title == nil || title == "" { large = false }
        let principal = items.contains { $0.placement.iOSGroup == .principal }
        if principal { large = false }
        // `toolbar(removing: .title)`: the bar keeps its buttons and draws no title.
        let withoutTitle = usesDeviceBars && !top.descendants(where: { $0.declares && ($0 as? any _ToolbarRemovingProviding)?._removedToolbarItem == .title }).isEmpty
        if withoutTitle { large = false }
        let showsLarge = large && !collapsed
        let subtitle = (top.descendants(where: { $0.declares && $0 is any _NavigationSubtitleProviding }).first as? any _NavigationSubtitleProviding)?._navigationSubtitle
        let m = environment.platformProfile.metrics
        var largeHeight = m.navigationBarLargeHeight
        let hasSubtitle = (subtitle ?? "") != "" || largeItems.contains { $0.placement.name == "largeSubtitle" }
        if large, usesDeviceBars, hasSubtitle {
            // The subtitle's line goes under the title's, the block a little higher.
            largeHeight = m.navigationLargeTitleTopWithSubtitle + lineHeight(.largeTitle) + m.navigationLargeTitleSubtitleGap + lineHeight(.subheadline) + m.navigationLargeTitleBottom
        }
        // On a device bar the large title scrolls with the content, which keeps its inset.
        let drawer = inDrawer && search.map(showsDrawer) == true ? m.searchDrawerHeight : 0
        let height = (showsLarge || (large && usesDeviceBars) ? largeHeight : m.navigationBarInlineHeight) + barTopInset + drawer
        return Bar(title: title == "" || principal || withoutTitle ? nil : title, large: large, collapsed: large && collapsed, back: back, height: height, items: items,
                   rename: titleProvider?._navigationTitleBinding, menu: menu, subtitle: subtitle == "" ? nil : subtitle, largeItems: large ? largeItems : [],
                   collapse: usesDeviceBars ? largeHeight - m.navigationBarInlineHeight : m.navigationLargeTitleCollapse, drawer: drawer)
    }

    private func lineHeight(_ style: Font.TextStyle) -> CGFloat {
        let profile = environment.platformProfile
        return profile.systemFontMetrics(for: Font.system(style).resolve(profile: profile)).lineHeight
    }

    /// The bars over `screens`, bottom to top.
    private var bars: [Bar?] {
        var result: [Bar?] = []
        var previousLarge = false
        for (index, screen) in screens.enumerated() {
            let bar = bar(over: screen.nodes, index: index, previousLarge: previousLarge, collapsed: screen.entry?.collapsed ?? rootCollapsed)
            previousLarge = bar?.large ?? false
            result.append(bar)
        }
        return result
    }

    // MARK: The search field (iOS)

    /// The `searchable` in a screen's subtree: iOS 26 puts its field at the bottom of the screen.
    /// A `searchable` on the stack itself (outside it, above this node) is the root screen's.
    private func search(over nodes: [ViewNode]) -> (any _SearchProviding)? {
        guard environment.platformProfile.isIOS, let top = nodes.first else { return nil }
        if let provider = Self.nearestSearch(in: top) { return provider }
        guard root.layoutChildren.first === top else { return nil }
        var current = parent
        while let candidate = current {
            if candidate is NavigationStackNode || candidate is PresentationNode { return nil }
            if let provider = candidate as? any _SearchProviding { return provider }
            current = candidate.parent
        }
        return nil
    }

    /// The first `searchable` in `node`'s subtree outside any nested stack: a stack inside a
    /// screen (a split view's detail that is a `NavigationStack` of its own) shows its own field.
    private static func nearestSearch(in node: ViewNode) -> (any _SearchProviding)? {
        if node.declares, let provider = node as? any _SearchProviding { return provider }
        if node is NavigationStackNode { return nil }
        for child in node.structuralChildren {
            if let provider = nearestSearch(in: child) { return provider }
        }
        return nil
    }

    // MARK: The search drawer (iPhone)

    /// The searches whose drawer shows its field at rest: after a search, or pulled down.
    private var drawersShown: Set<ObjectIdentifier> = []
    /// The search whose field the last layout placed in the drawer, and whether it was presented.
    private var drawerSearch: (key: ObjectIdentifier, presented: Bool)?
    /// The field on its way between the drawer and the bar's place: how far it is presented, in
    /// thousandths, and what that changes of the bar.
    private var drawerSpring: MotionSpring?
    private var drawerMove: (rest: Bar, distance: CGFloat, fieldDistance: CGFloat)?
    private var drawerClock: Double?

    /// Whether the field goes in the bar's drawer: asked for, or left to the system in a tab view,
    /// whose bar holds the bottom of the screen.
    private func usesDrawer(_ search: any _SearchProviding) -> Bool {
        guard usesDeviceBars else { return false }
        let name = search.searchSource.placement.name
        if name.hasPrefix("navigationBarDrawer") { return true }
        guard name == "automatic" else { return false }
        var node = parent
        while let current = node, !(current is PresentationNode) {
            if current is TabViewNode { return true }
            node = current.parent
        }
        return false
    }

    private func isAlwaysShown(_ search: any _SearchProviding) -> Bool { search.searchSource.placement.name == "navigationBarDrawerAlways" }
    private func showsDrawer(_ search: any _SearchProviding) -> Bool { isAlwaysShown(search) || drawersShown.contains(ObjectIdentifier(search)) }

    /// Starts the field's movement when the search was presented or dismissed since the last
    /// layout of the same screen; a dismissed one leaves its field in the drawer.
    private func followDrawer() {
        guard let search = search(over: groups.last ?? []), usesDrawer(search) else {
            drawerSearch = nil
            endDrawerMove()
            return
        }
        let key = ObjectIdentifier(search), presented = search.isPresented
        defer { drawerSearch = (key, presented) }
        guard let previous = drawerSearch, previous.key == key, previous.presented != presented else { return }
        let screens = self.screens
        let index = screens.count - 1
        func restBar() -> Bar? {
            bar(over: screens[index].nodes, index: index, previousLarge: index > 0 && laidOutBars.count > index - 1 ? laidOutBars[index - 1]?.large ?? false : false, hiddenBySearch: false)
        }
        let before = restBar()
        if !presented { drawersShown.insert(key) }
        guard let after = restBar(), let before, runtime.animatesMotion, !search.searchSource.keepsBar else { return }
        let rest = presented ? before : after
        let m = environment.platformProfile.metrics
        let inline = barTopInset + m.navigationBarInlineHeight
        let scroll = presented ? min(max(0, largeTitleScroll), rest.height - inline) : 0
        drawerMove = (rest, rest.height - inline - scroll, rest.height - inline - scroll - (presented && rest.drawer == 0 ? 0 : rest.drawer))
        drawerSpring = MotionSpring(value: drawerSpring?.value ?? (presented ? 0 : 1000), velocity: drawerSpring?.velocity ?? 0, target: presented ? 1000 : 0,
                                    response: presented ? m.searchOpenResponse : m.searchCloseResponse)
        drawerClock = nil
        if !drawerSubscribed {
            drawerSubscribed = true
            runtime.paintAnimations += 1
            if !slideIsSubscribed { runtime.subscribeFrames(self) }
        }
    }
    private var drawerSubscribed = false

    private func endDrawerMove() {
        drawerSpring = nil
        drawerMove = nil
        guard drawerSubscribed else { return }
        drawerSubscribed = false
        runtime.paintAnimations -= 1
        if !slideIsSubscribed { runtime.unsubscribeFrames(self) }
        runtime.requestLayout(invalidatingSizes: false)
    }

    private func advanceDrawer(now: Double) {
        guard var spring = drawerSpring else { return }
        spring.advance(by: drawerClock.map { now - $0 } ?? 1.0 / 60)
        drawerClock = now
        drawerSpring = spring
        if abs(spring.value - spring.target) < 2, abs(spring.velocity) < 40 { endDrawerMove() }
        runtime.requestRepaint()
    }

    /// How far the field is presented, 0 to 1, while it moves.
    private var drawerProgress: Double? { drawerSpring.map { min(1, max(0, Double($0.value) / 1000)) } }

    /// The content let go `distance` below its place: the drawer opens in what it uncovered.
    /// Returns the height the bar took of it.
    package func revealDrawer(for node: ViewNode, pulled distance: CGFloat) -> CGFloat {
        guard node === topScrollView, let bar = laidOutBars.last ?? nil, bar.drawer == 0, let search = search(over: groups.last ?? []), usesDrawer(search), !search.isPresented,
              distance >= environment.platformProfile.metrics.searchDrawerHeight else { return 0 }
        drawersShown.insert(ObjectIdentifier(search))
        runtime.requestFullLayout()
        return environment.platformProfile.metrics.searchDrawerHeight
    }

    /// The scroll left to the large title once the drawer has closed under it.
    private func titleScroll(_ scroll: CGFloat, under bar: Bar?) -> CGFloat {
        guard let drawer = bar?.drawer, drawer > 0, scroll > 0 else { return scroll }
        return max(0, scroll - drawer)
    }

    /// The field over the screen: in its drawer, closing as the content scrolls, or in the bar's
    /// place while the search is presented.
    private func paintDrawer(bar: Bar?, into list: inout DisplayList, context: PaintContext) {
        guard let drawerSearch, let nodes = searchBar?.layoutChildren, !nodes.isEmpty else { return }
        let bounds = absoluteBounds(context)
        let start = list.commands.count
        var shift: CGFloat = 0, opacity = 1.0
        if let progress = drawerProgress, let move = drawerMove {
            shift = move.fieldDistance * (drawerSearch.presented ? 1 - progress : -progress)
            if drawerSearch.presented, move.rest.drawer == 0 { opacity = min(1, progress * 2) }
        } else if !drawerSearch.presented {
            guard let bar, bar.drawer > 0 else { return }
            let scroll = largeTitleScroll
            shift = scroll < 0 ? -scroll : 0
            let left = PlatformMetrics.searchDrawerFieldHeight - max(0, scroll)
            guard left > 0 else { return }
            if scroll > 0 {
                opacity = Double(max(0, 1 - scroll / (PlatformMetrics.searchDrawerFieldHeight * 0.6)))
                list.append(.save)
                list.append(.clipRect(CGRect(x: bounds.minX, y: bounds.minY + (nodes[0].frame.minY), width: bounds.width, height: left)))
            }
        }
        for node in nodes { node.paint(into: &list, context: context.child(at: node.presentedFrame.offsetBy(dx: 0, dy: shift))) }
        if opacity < 1 { list.fade(from: start, by: opacity) }
        if drawerSearch.presented == false, drawerProgress == nil, largeTitleScroll > 0 { list.append(.restore) }
    }

    /// What the search takes from a screen (ios/search): a 76 pt band at the bottom for the
    /// field at rest, 60 while presented; presented, the hidden bar leaves a 10 pt inset at the
    /// top and an active scope bar a 44 pt band under it.
    private struct SearchChrome {
        var source: SearchSource
        var presented: Bool
        var scopes: SearchScopeSource?
        var top: CGFloat
        var bottom: CGFloat
        /// The field is in the bar's drawer (or, presented, in the bar's place).
        var inDrawer = false
    }

    private func searchChrome(over nodes: [ViewNode]) -> SearchChrome? {
        guard let provider = search(over: nodes) else { return nil }
        let source = provider.searchSource
        let presented = provider.isPresented
        let scopes = presented ? runtime.activeSearchScopes : nil
        if usesDrawer(provider) {
            guard presented || showsDrawer(provider) else { return nil }
            return SearchChrome(source: source, presented: presented, scopes: scopes, top: scopes == nil ? 0 : PlatformMetrics.searchScopeBandHeight, bottom: 0, inDrawer: true)
        }
        var top: CGFloat = presented && !source.keepsBar ? PlatformMetrics.searchPresentedTopInset : 0
        if scopes != nil { top += PlatformMetrics.searchScopeBandHeight }
        return SearchChrome(source: source, presented: presented, scopes: scopes, top: top,
                            bottom: presented ? PlatformMetrics.searchPresentedBandHeight : PlatformMetrics.searchBandHeight)
    }

    /// Mounts, updates or drops the field and the scope bar for this layout pass, and places them.
    private func layoutSearchChrome(_ chrome: SearchChrome?, barHeight: CGFloat) {
        guard let chrome else {
            searchBar?.unmount()
            searchBar = nil
            scopeBar?.unmount()
            scopeBar = nil
            return
        }
        let barView = chrome.inDrawer ? AnyView(_IOSSearchDrawerView(source: chrome.source, presented: chrome.presented))
            : AnyView(_IOSSearchBarView(source: chrome.source, presented: chrome.presented))
        if let searchBar {
            searchBar.update(view: barView, environment: environment, force: false)
        } else {
            searchBar = AnyView._makeNode(_NodeContext(view: barView, parent: self, environment: environment))
        }
        var band = CGRect(x: 0, y: frame.height - chrome.bottom, width: frame.width, height: chrome.bottom)
        if chrome.inDrawer {
            band.size.height = PlatformMetrics.searchDrawerFieldHeight
            band.origin.y = chrome.presented ? barTopInset : barHeight - PlatformMetrics.searchDrawerHeight
        }
        for node in searchBar?.layoutChildren ?? [] {
            node.place(at: band.origin, anchor: .topLeading, proposal: ProposedViewSize(band.size), by: self)
        }
        if let scopes = chrome.scopes {
            let scopeView = AnyView(_IOSSearchScopeBarView(scopes: scopes))
            if let scopeBar {
                scopeBar.update(view: scopeView, environment: environment, force: false)
            } else {
                scopeBar = AnyView._makeNode(_NodeContext(view: scopeView, parent: self, environment: environment))
            }
            let bandRect = CGRect(x: 0, y: barHeight + chrome.top - PlatformMetrics.searchScopeBandHeight, width: frame.width,
                                  height: PlatformMetrics.searchScopeBandHeight)
            for node in scopeBar?.layoutChildren ?? [] {
                node.place(at: bandRect.origin, anchor: .topLeading, proposal: ProposedViewSize(bandRect.size), by: self)
            }
        } else {
            scopeBar?.unmount()
            scopeBar = nil
        }
    }

    private var searchChromeNodes: [ViewNode] {
        var nodes = scopeBar?.layoutChildren ?? []
        // A field the scroll has closed the drawer on cannot be touched.
        if drawerSearch?.presented != false || largeTitleScroll < PlatformMetrics.searchDrawerFieldHeight / 2 { nodes += searchBar?.layoutChildren ?? [] }
        return nodes
    }

    /// Mounts, updates or drops a screen's bar items (iOS) and places them across the bar, its
    /// large title's items under them.
    private func layoutChrome(_ bar: Bar?, for key: ObjectIdentifier) {
        guard let bar, !bar.items.isEmpty || !bar.largeItems.isEmpty else {
            chromes[key]?.unmount()
            chromes[key] = nil
            return
        }
        let chrome = chromes[key] ?? ScreenChrome()
        chromes[key] = chrome
        var environment = environment
        environment._automaticLabelContext = .toolbar
        func mount(_ view: AnyView, in node: inout TypedNode<AnyView>?, shown: Bool) {
            guard shown else {
                node?.unmount()
                node = nil
                return
            }
            if let node {
                node.update(view: view, environment: environment, force: false)
            } else {
                node = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: environment))
            }
        }
        mount(AnyView(_IOSBarItemsView(items: bar.items)), in: &chrome.items, shown: !bar.items.isEmpty)
        mount(AnyView(_IOSLargeTitleView(items: bar.largeItems)), in: &chrome.largeTitle, shown: !bar.largeItems.isEmpty)
        let band = CGRect(x: 0, y: barTopInset, width: frame.width, height: PlatformMetrics.navigationBarInlineHeight)
        for node in chrome.items?.layoutChildren ?? [] {
            node.place(at: band.origin, anchor: .topLeading, proposal: ProposedViewSize(band.size), by: self)
        }
        let inset = PlatformMetrics.navigationTitleInset
        let top = bar.largeItems.contains { $0.placement.name == "largeSubtitle" } ? PlatformMetrics.navigationLargeTitleTopWithSubtitle : PlatformMetrics.navigationLargeTitleTop
        for node in chrome.largeTitle?.layoutChildren ?? [] {
            node.place(at: CGPoint(x: inset, y: barTopInset + top), anchor: .topLeading, proposal: ProposedViewSize(width: max(0, frame.width - 2 * inset), height: nil), by: self)
        }
    }

    private var topChrome: ScreenChrome? { screens.last.flatMap { chromes[key(of: $0)] } }
    private var itemsBarNodes: [ViewNode] { drawerSearch?.presented == true ? [] : topChrome?.items?.layoutChildren ?? [] }
    /// The top screen's large title items, while they show.
    private var largeTitleNodes: [ViewNode] {
        guard let bar = laidOutBars.last ?? nil, bar.large, titleScroll(largeTitleScroll, under: bar) < bar.collapse else { return [] }
        return topChrome?.largeTitle?.layoutChildren ?? []
    }

    /// Mounts, updates or drops the top bar's title control (iOS) and centres it in the inline
    /// band: the title with a chevron that opens the title menu, or the rename field.
    private func layoutTitleBar(_ bar: Bar?) {
        guard let bar, bar.titleIsControl, let title = bar.title else {
            renamingTitle = false
            titleBar?.unmount()
            titleBar = nil
            return
        }
        if bar.rename == nil { renamingTitle = false }
        let view = AnyView(_IOSBarTitleView(title: title, binding: bar.rename, menu: bar.menu, renaming: renamingTitle,
                                            setRenaming: { [weak self] renaming in
            guard let self, self.renamingTitle != renaming else { return }
            self.renamingTitle = renaming
            self.runtime.setNeedsDisplay()
        }))
        if let titleBar {
            titleBar.update(view: view, environment: environment, force: false)
        } else {
            titleBar = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: environment))
        }
        // Clear of the leading and trailing pills (the back button's 44 pt circle and its inset).
        let reserved = 2 * (PlatformMetrics.navigationBackButtonInset + 44 + PlatformMetrics.navigationBarItemSpacing)
        let available = max(0, frame.width - reserved)
        for node in titleBar?.layoutChildren ?? [] {
            let proposal = ProposedViewSize(width: renamingTitle ? available : nil, height: nil)
            var size = node.sizeThatFits(proposal)
            size.width = min(size.width, available)
            let origin = CGPoint(x: (frame.width - size.width) / 2,
                                 y: barTopInset + (PlatformMetrics.navigationBarInlineHeight - size.height) / 2)
            node.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
        }
    }

    /// The title control's nodes, while no push or pop is sliding (the slide draws the titles).
    private var titleBarNodes: [ViewNode] { slide == nil ? titleBar?.layoutChildren ?? [] : [] }

    /// Mounts, updates or drops the top screen's bottom toolbar (iOS) and returns the band it
    /// takes at the bottom of the screen: none while its items show nothing (an item whose
    /// content is an `if` that is false), as UIKit hides an empty toolbar.
    private func mountBottomBar(over nodes: [ViewNode]) -> CGFloat {
        let items = environment.platformProfile.isIOS ? toolbarItems(over: nodes).filter { $0.placement.iOSGroup == .bottom } : []
        guard !items.isEmpty else {
            bottomItemsBar?.unmount()
            bottomItemsBar = nil
            bottomBarShown = false
            return 0
        }
        let view = AnyView(_IOSBottomBarItemsView(items: items))
        var environment = environment
        environment._automaticLabelContext = .toolbar
        if let bottomItemsBar {
            bottomItemsBar.update(view: view, environment: environment, force: false)
        } else {
            bottomItemsBar = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: environment))
        }
        let row = ProposedViewSize(width: bottomBarRowWidth, height: PlatformMetrics.navigationBarItemHeight)
        bottomBarShown = bottomBarNodes.contains { node in
            let size = node.sizeThatFits(row)
            return size.width > 0 && size.height > 0
        }
        return bottomBarShown ? PlatformMetrics.searchBandHeight : 0
    }

    private var bottomBarRowWidth: CGFloat { max(0, frame.width - 2 * PlatformMetrics.navigationBarItemInset) }

    /// Places the bottom toolbar's row in its band, above the search field's band if any (the
    /// row's pills centred where the field at rest is).
    private func placeBottomBar(band: CGFloat, below: CGFloat) {
        guard bottomBarShown, band > 0 else { return }
        let y = frame.height - below - band + PlatformMetrics.searchFieldTop + (PlatformMetrics.searchFieldHeight - PlatformMetrics.navigationBarItemHeight) / 2
        for node in bottomBarNodes {
            node.place(at: CGPoint(x: PlatformMetrics.navigationBarItemInset, y: y), anchor: .topLeading,
                       proposal: ProposedViewSize(width: bottomBarRowWidth, height: PlatformMetrics.navigationBarItemHeight), by: self)
        }
    }

    private var bottomBarNodes: [ViewNode] { bottomItemsBar?.layoutChildren ?? [] }
    private var shownBottomBarNodes: [ViewNode] { bottomBarShown ? bottomBarNodes : [] }

    /// The bars' hosted items over the screens: the top bar's, the bottom bar's, the search's.
    private var chromeNodes: [ViewNode] {
        var nodes = titleBarNodes
        nodes += shownBottomBarNodes
        nodes += searchChromeNodes
        return nodes
    }

    // MARK: The large title collapsing as the screen scrolls (iOS)

    /// The top screen's scroll view, whose offset drives its bar (found at layout).
    private weak var topScrollView: ViewNode?
    /// Set when a collapse state flipped during a layout pass: the screen is placed again.
    private var collapseChanged = false

    /// A scroll view inside the stack moved. Scrolled past the large title (ios/nav/scroll:
    /// `row8`, the bar is 64 and the content frame grows, its offset reduced by the difference so
    /// what is on screen stays put); back at the top it expands again. A little scrolling leaves
    /// the bar large with the content sliding under it (`row1`).
    package func scrollDidChange(_ node: ViewNode & _Scrollable) {
        guard environment.platformProfile.isIOS, node === topScrollView else { return }
        if usesDeviceBars {
            // The bar draws from the offset; only a title that is a control has to be placed again.
            guard let screen = screens.last, let bar = laidOutBars.last ?? nil else { return }
            if bar.drawer > 0, node.contentOffset.y >= bar.drawer, !runtime.isLayingOut, let search = search(over: screen.nodes), !isAlwaysShown(search) {
                // The drawer is closed: the bar gives its height back and the content stays put.
                drawersShown.remove(ObjectIdentifier(search))
                laidOutBars[laidOutBars.count - 1]?.drawer = 0
                laidOutBars[laidOutBars.count - 1]?.height -= bar.drawer
                _ = node.scroll(by: CGSize(width: 0, height: -bar.drawer))
                runtime.requestFullLayout()
                return
            }
            guard bar.large else { return }
            let collapsed = screen.entry?.collapsed ?? rootCollapsed
            let now = node.contentOffset.y >= bar.collapse + bar.drawer - 0.5
            guard now != collapsed else { return }
            setCollapsed(now, on: screen)
            if !runtime.isLayingOut, bar.rename != nil || bar.menu != nil { runtime.requestFullLayout() }
            return
        }
        guard let screen = screens.last, let bar = bars.last ?? nil, bar.large else { return }
        let collapsed = screen.entry?.collapsed ?? rootCollapsed
        let offset = node.contentOffset.y
        let collapse = PlatformMetrics.navigationLargeTitleCollapse
        if !collapsed, offset >= collapse {
            setCollapsed(true, on: screen)
            // The frame of a scroll view below the bar grows by the collapse, so its offset
            // shrinks to keep the content put; one extending under the bar (`ignoresSafeArea`)
            // keeps its frame and its offset (ios/nav/ignores: row 8 stays at the window's top).
            let extendsUnderBar = node.frameInRoot.minY - frameInRoot.minY < bar.height - 0.5
            if !extendsUnderBar { _ = node.scroll(by: CGSize(width: 0, height: -collapse)) }
        } else if collapsed, offset <= 0 {
            setCollapsed(false, on: screen)
        } else {
            return
        }
        if runtime.isLayingOut { collapseChanged = true } else { runtime.requestFullLayout() }
    }

    private func setCollapsed(_ collapsed: Bool, on screen: Screen) {
        if let entry = screen.entry { entry.collapsed = collapsed } else { rootCollapsed = collapsed }
    }

    /// How far the top screen's content has scrolled the large title up, 0 to its height.
    private var largeTitleScroll: CGFloat {
        guard let scroll = topScrollView as? (ViewNode & _Scrollable) else { return 0 }
        if usesDeviceBars { return scroll.contentOffset.y - scroll.stretched.height }
        return min(max(0, scroll.contentOffset.y), PlatformMetrics.navigationLargeTitleCollapse)
    }

    /// Where a scroll of the top screen that would rest at `projected` rests instead: at either
    /// end of the large title, never with half of it gone. Nil when it may rest there.
    package func restingOffset(for node: ViewNode, projected: CGFloat, maximum: CGFloat) -> CGFloat? {
        guard usesDeviceBars, node === topScrollView, let bar = laidOutBars.last ?? nil, bar.large || bar.drawer > 0 else { return nil }
        if bar.drawer > 0 {
            // The drawer rests open or closed as well.
            guard projected > 0, projected < bar.drawer + bar.collapse / 2, maximum >= bar.drawer else { return nil }
            return projected < bar.drawer / 2 ? 0 : bar.drawer
        }
        guard projected > 0, projected < bar.collapse else { return nil }
        return maximum < bar.collapse || projected < bar.collapse / 2 ? 0 : bar.collapse
    }

    /// The first scroll view of the top screen that scrolls up and down from under its bar.
    private func findTopScrollView() -> ViewNode? {
        guard let top = groups.last?.first else { return nil }
        let scrolls = top.descendants(where: { $0.declares && $0 is any _Scrollable })
        guard usesDeviceBars else { return scrolls.first }
        // A screen replaced under a transition has two for a while: the newer one counts.
        return scrolls.last { ($0 as? any _Scrollable)?.scrolls(.vertical) == true && $0.hasBeenPlaced && $0.safeAreaOverlap.top > 0 }
            ?? scrolls.first { ($0 as? any _Scrollable)?.scrolls(.vertical) == true }
    }

    override package func update(view: _NavigationStackHost, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        changingScreens {
            root.update(view: view.root, environment: contentEnvironment(large: rootLarge), force: force)
            var retired: [Entry] = []
            if view.values != lastValues {
                lastValues = view.values
                retired = reconcile(with: view.values)
            }
            for entry in entries { refresh(entry, force: force) }
            return retired
        }
        settleBarModes(force: force)
    }

    /// Makes the value entries match the path (reusing nodes for the unchanged prefix); views
    /// pushed by destination links or `isPresented` bindings stay, after the values. Returns the
    /// entries the path dropped, still mounted (`changingScreens` retires them).
    private func reconcile(with values: [AnyHashable]) -> [Entry] {
        let valueEntries = entries.filter { if case .value = $0.kind { return true } else { return false } }
        let others = entries.filter { if case .value = $0.kind { return false } else { return true } }
        var kept: [Entry] = []
        for (index, value) in values.enumerated() {
            if index < valueEntries.count, case .value(let existing) = valueEntries[index].kind, existing == value {
                kept.append(valueEntries[index])
            } else {
                kept.append(Entry(kind: .value(value), view: nil))
            }
        }
        let retired = valueEntries.filter { entry in !kept.contains(where: { $0 === entry }) }
        // The views pushed above the path (destination links, presented destinations) stay on
        // top of whatever the path becomes: nav/path-change clears the path under a presented
        // screen and SwiftUI keeps that screen (its binding stays on).
        entries = kept + others
        return retired
    }

    /// Builds or updates an entry's node from its view (values resolve through the registry).
    private func refresh(_ entry: Entry, force: Bool) {
        if case .value(let value) = entry.kind {
            entry.view = destinations[ObjectIdentifier(type(of: value.base))]?.make(value)
        }
        guard let view = entry.view else {
            entry.node?.unmount()
            entry.node = nil
            return
        }
        if let node = entry.node as? TypedNode<AnyView> {
            node.update(view: view, environment: contentEnvironment(large: entry.largeBar, pushed: true), force: force)
        } else {
            entry.node?.unmount()
            entry.node = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: contentEnvironment(large: entry.largeBar, pushed: true)))
        }
    }

    // MARK: Pushing and popping

    /// Runs a change to the entries, then slides between the screens it swapped on iOS: the old
    /// top under a pushed one, or the popped one over the new top. The entries `body` retires
    /// stay mounted as the leaving screen until the slide ends (unmounted at once elsewhere).
    /// Told when the stack's depth changes (a compact split view shows its detail on a push and
    /// returns to its column on the pop to the root).
    package var onDepthChanged: ((_ before: Int, _ after: Int) -> Void)?

    private func changingScreens(_ body: () -> [Entry]) {
        let before = groups.last ?? []
        let count = groups.count
        let beforeKey = screens.last.map { key(of: $0) } ?? ObjectIdentifier(self)
        let retired = body()
        let after = groups.last ?? []
        let afterKey = screens.last.map { key(of: $0) } ?? ObjectIdentifier(self)
        if groups.count > count {
            beginSlide(push: true, lower: before, upper: after, keys: (beforeKey, afterKey), leaving: retired)
        } else if groups.count < count {
            beginSlide(push: false, lower: after, upper: before, keys: (afterKey, beforeKey), leaving: retired)
        } else {
            for entry in retired { entry.node?.unmount() }
        }
        if groups.count != count { onDepthChanged?(count, groups.count) }
    }

    /// Pushes a value: appends it to the path (the binding's owner re-renders the stack).
    package func push(value: AnyHashable) {
        view.path.set(view.values + [value])
        syncWithBinding()
    }

    /// Re-reads the path after this node changed it, so a binding nobody observes still
    /// navigates (an observed one re-renders the stack as well, finding nothing to do).
    private func syncWithBinding() {
        let values = view.path.get()
        view = _NavigationStackHost(root: view.root, path: view.path, values: values)
        if values != lastValues {
            lastValues = values
            changingScreens {
                let retired = reconcile(with: values)
                for entry in entries { refresh(entry, force: false) }
                return retired
            }
        }
        runtime.requestLayout()
    }

    /// Pushes a destination view (not part of the path binding).
    package func push(view: AnyView) {
        let entry = Entry(kind: .view, view: view)
        changingScreens {
            entries.append(entry)
            refresh(entry, force: false)
            return []
        }
        runtime.requestLayout()
    }

    /// `navigationDestination(isPresented:)` turned on: pushes its view once; while it is up,
    /// a new view (an `item` destination's next item) replaces the pushed one in place.
    package func present(_ view: AnyView, isPresented: Binding<Bool>, owner: ObjectIdentifier) {
        if let existing = entries.first(where: { if case .presented(_, let o) = $0.kind { return o == owner } else { return false } }) {
            existing.view = view
            refresh(existing, force: false)
            runtime.requestLayout()
            return
        }
        let entry = Entry(kind: .presented(isPresented, owner: owner), view: view)
        changingScreens {
            entries.append(entry)
            refresh(entry, force: false)
            return []
        }
        runtime.requestLayout()
    }

    /// `navigationDestination(isPresented:)` turned off: removes its view.
    package func dismiss(owner: ObjectIdentifier) {
        guard let index = entries.firstIndex(where: { if case .presented(_, let o) = $0.kind { return o == owner } else { return false } }) else { return }
        changingScreens {
            let removed = Array(entries[index...])
            entries.removeSubrange(index...)
            return removed
        }
        runtime.requestLayout()
    }

    /// Pops the top entry. Returns false when the stack shows its root.
    @discardableResult
    package func pop() -> Bool {
        guard let top = entries.last else {
            guard let rootBack = effectiveRootBack else { return false }
            rootBack()
            return true
        }
        switch top.kind {
        case .value:
            view.path.set(Array(view.values.dropLast()))
            syncWithBinding()
        case .view:
            changingScreens { entries.removeLast(); return [top] }
            runtime.requestLayout()
        case .presented(let binding, _):
            changingScreens { entries.removeLast(); return [top] }
            binding.wrappedValue = false
            runtime.requestLayout()
        }
        return true
    }

    // MARK: The slide of a push or pop (iOS)

    /// The two screens a push or pop swaps: the pushed one slides in from the trailing edge
    /// over the old top, which travels a little the other way; a pop, or a finger from the
    /// leading edge, reverses it.
    private struct Slide {
        /// Whether the upper screen stays at the end.
        var push: Bool
        /// The screen beneath: the old top of a push, the new top of a pop.
        let lower: [ViewNode]
        /// The screen on top: the pushed one, or the popped one on its way out.
        let upper: [ViewNode]
        /// The bar over the popped screen, read while its nodes were still the top.
        var upperBar: Bar?
        let upperKey: ObjectIdentifier
        let lowerKey: ObjectIdentifier
        /// Entries a pop retired, unmounted when the slide ends.
        var leaving: [Entry]
        /// How far the lower screen's content had scrolled its bar's title.
        var otherScroll: CGFloat
    }

    private func beginSlide(push: Bool, lower: [ViewNode], upper: [ViewNode], keys: (lower: ObjectIdentifier, upper: ObjectIdentifier), leaving: [Entry]) {
        // The same two screens turning back (a pop during the push, a swipe let go): the
        // movement goes on from where it is.
        let continues = slide.map { $0.upperKey == keys.upper && $0.lowerKey == keys.lower } ?? false
        let previous = slideSpring
        let oldTopScroll = largeTitleScroll
        if !continues { finishSlide() }
        guard environment.platformProfile.isIOS, hasBeenPlaced, !lower.isEmpty, !upper.isEmpty else {
            for entry in leaving { entry.node?.unmount() }
            return
        }
        let upperBar = push ? nil : (continues ? slide?.upperBar : nil) ?? bar(over: upper, index: groups.count, previousLarge: laidOutBars.first??.large ?? false)
        slide = Slide(push: push, lower: lower, upper: upper, upperBar: upperBar, upperKey: keys.upper, lowerKey: keys.lower, leaving: (continues ? slide?.leaving ?? [] : []) + leaving,
                      otherScroll: continues ? slide?.otherScroll ?? 0 : oldTopScroll)
        isSwiping = false
        let response = PlatformMetrics.navigationPushDuration
        if continues, let previous {
            slideSpring = MotionSpring(value: previous.value, velocity: previous.velocity, target: push ? 1000 : 0, response: response)
        } else {
            slideSpring = MotionSpring(value: push ? 0 : 1000, target: push ? 1000 : 0, response: response)
        }
        startSlideFrames()
    }

    private func startSlideFrames() {
        // The time the new screen took to build does not count (nor does it matter to a runtime
        // stepped by hand).
        slideClock = runtime.animatesMotion ? nil : runtime.animationClock
        guard !slideIsSubscribed else { return }
        slideIsSubscribed = true
        runtime.paintAnimations += 1
        if !drawerSubscribed { runtime.subscribeFrames(self) }
    }

    private func finishSlide() {
        guard let slide else { return }
        self.slide = nil
        slideSpring = nil
        isSwiping = false
        if slideIsSubscribed {
            slideIsSubscribed = false
            runtime.paintAnimations -= 1
            if !drawerSubscribed { runtime.unsubscribeFrames(self) }
        }
        for entry in slide.leaving { entry.node?.unmount() }
        // The other screen's items go with it.
        let kept = screens.last.map { key(of: $0) }
        for (key, chrome) in chromes where key != kept {
            chrome.unmount()
            chromes[key] = nil
        }
        runtime.requestRepaint()
    }

    /// Each frame of a slide repaints (without laying the page out again); the last one
    /// settles the screens.
    package func frameDidAdvance() {
        advanceDrawer(now: runtime.animationClock)
        guard var spring = slideSpring, !isSwiping else { return }
        let now = runtime.animationClock
        spring.advance(by: slideClock.map { now - $0 } ?? 1.0 / 60)
        slideClock = now
        slideSpring = spring
        if abs(spring.value - spring.target) < 1, abs(spring.velocity) < 30 { finishSlide() }
        runtime.requestRepaint()
    }

    // MARK: Swiping back (iOS)

    /// Whether a finger from the leading edge can take the top screen away.
    package var canSwipeBack: Bool {
        environment.platformProfile.isIOS && runtime.animatesMotion && !entries.isEmpty && hasBeenPlaced && (laidOutBars.last ?? nil)?.back == true
    }

    package func beginSwipeBack() {
        let screens = self.screens
        guard canSwipeBack, screens.count > 1 else { return }
        let lower = screens[screens.count - 2], upper = screens[screens.count - 1]
        if slide == nil {
            slide = Slide(push: true, lower: lower.nodes, upper: upper.nodes, upperBar: nil, upperKey: key(of: upper), lowerKey: key(of: lower), leaving: [], otherScroll: collapsedScroll(of: lower))
            slideSpring = MotionSpring(value: 1000, target: 1000, response: PlatformMetrics.navigationPushDuration)
        }
        isSwiping = true
        // The screen under it was not laid out since it was covered.
        runtime.requestFullLayout()
    }

    /// The finger has moved `distance` from where it set off.
    package func swipeBack(to distance: CGFloat) {
        guard isSwiping, frame.width > 0 else { return }
        slideSpring?.value = 1000 * (1 - min(1, max(0, distance / frame.width)))
        runtime.requestRepaint()
    }

    /// The finger lifted at `velocity` (to the trailing side positive): the screen goes on, or
    /// comes back.
    package func endSwipeBack(velocity: CGFloat) {
        guard isSwiping, let spring = slideSpring, frame.width > 0 else { return }
        isSwiping = false
        let speed = -velocity / frame.width * 1000
        slideSpring?.velocity = speed
        if spring.value + speed * 0.2 < 500 {
            pop()
        } else {
            slideSpring?.target = 1000
            startSlideFrames()
        }
    }

    /// The lower screen's scroll under its bar, which its large title followed.
    private func collapsedScroll(of screen: Screen) -> CGFloat {
        let scrolls = screen.nodes.first?.descendants(where: { $0.declares && $0 is any _Scrollable }) ?? []
        guard let scroll = scrolls.first(where: { ($0 as? any _Scrollable)?.scrolls(.vertical) == true }) as? any _Scrollable else { return 0 }
        return scroll.contentOffset.y
    }

    /// The slide in flight with the upper screen's cover of the lower one, 0 to 1.
    private var activeSlide: (Slide, Double)? {
        guard let slide, let slideSpring else { return nil }
        return (slide, min(1, max(0, Double(slideSpring.value) / 1000)))
    }

    // MARK: Layout

    /// What the top screen's search and bottom toolbar take from it, for its safe area.
    private var screenBands: (top: CGFloat, bottom: CGFloat) = (0, 0)

    private func size(of group: [ViewNode], _ proposal: ProposedViewSize) -> CGSize {
        group.reduce(CGSize.zero) { size, node in
            let fit = node.sizeThatFits(proposal)
            return CGSize(width: max(size.width, fit.width), height: max(size.height, fit.height))
        }
    }

    /// The bar over a screen is the screen's safe area: content is laid out under it, and a
    /// view that ignores the safe area extends up under the bar (ios/representable/safearea-color,
    /// safearea-ignored). A scroll view or list is laid out under the bar as well rather than
    /// extending and insetting (the goldens place its frame there).
    override package func providedSafeAreaInsets(for child: ViewNode) -> EdgeInsets {
        let bars = laidOutBars
        for (index, screen) in screens.enumerated() where screen.nodes.contains(where: { $0 === child }) {
            var insets = EdgeInsets()
            if index < bars.count, let bar = bars[index] { insets.top = bar.height }
            if usesDeviceBars {
                insets.top = max(0, insets.top - safeAreaOverlap.top)
                if index == screens.count - 1 {
                    insets.top += screenBands.top
                    insets.bottom = screenBands.bottom
                }
            }
            return insets
        }
        return EdgeInsets()
    }

    /// macOS: the top screen's size. iOS: the proposal, whatever the content (ios/nav/sizing: a
    /// stack holding one word is 320 × 267.5 in a 300 pt column next to a text), the content
    /// sizing only an unspecified dimension.
    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let content: CGSize
        if let bar = bars.last ?? nil {
            let inner = ProposedViewSize(width: proposal.width, height: proposal.height.map { max(0, $0 - bar.height) })
            let fit = size(of: groups.last ?? [], inner)
            content = CGSize(width: fit.width, height: fit.height + bar.height)
        } else {
            content = size(of: groups.last ?? [], proposal)
        }
        guard environment.platformProfile.isIOS else { return content }
        return CGSize(width: proposal.width ?? content.width, height: proposal.height ?? content.height)
    }

    override package func layoutContents(proposal: ProposedViewSize) {
        // A search presented since the last update hides the bar: the screens read the bar
        // modes again before they are placed (the list under it drops its top inset).
        settleBarModes(force: false)
        topScrollView = findTopScrollView()
        if usesDeviceBars { followDrawer() }
        var bars = self.bars
        laidOutBars = bars
        if usesDeviceBars {
            layoutDeviceScreens(proposal: proposal)
            return
        }
        for pass in 0..<2 {
            // Only the root and the top screen are laid out (screens between them are not:
            // their probes never report in nav/path-change). The frame is the top screen's
            // size, but both centre in a box as large as the larger of the two, anchored at the
            // frame's top-left: a 16 pt presented screen over a 44 pt root sits 14 down and the
            // root at the frame's top; a 72 pt pushed screen holds the root 14 down.
            var placed = groups.count > 1 ? [(groups[0], bars[0]), (groups[groups.count - 1], bars[bars.count - 1])] : Array(zip(groups, bars))
            // The top screen gives the search its bands (ios/search); a lower screen is laid
            // out as if it had none.
            let chrome = searchChrome(over: groups.last ?? [])
            let chromes: [SearchChrome?] = placed.indices.map { $0 == placed.count - 1 ? chrome : nil }
            // The top screen's bottom toolbar takes a band under it too.
            let bottomBand = mountBottomBar(over: groups.last ?? [])
            let bottoms: [CGFloat] = placed.indices.map { $0 == placed.count - 1 ? bottomBand : 0 }
            if placed.isEmpty { placed = [] }
            var box = CGSize(width: frame.width, height: frame.height)
            for (((group, bar), chrome), bottom) in zip(zip(placed, chromes), bottoms) {
                let taken = (bar?.height ?? 0) + (chrome?.top ?? 0) + (chrome?.bottom ?? 0) + bottom
                let inner = taken > 0 ? ProposedViewSize(width: proposal.width, height: proposal.height.map { max(0, $0 - taken) }) : proposal
                for node in group {
                    let size = node.sizeThatFits(inner)
                    box.width = max(box.width, size.width)
                    box.height = max(box.height, size.height + taken)
                }
            }
            for (((group, bar), chrome), bottom) in zip(zip(placed, chromes), bottoms) {
                let above = (bar?.height ?? 0) + (chrome?.top ?? 0)
                let taken = above + (chrome?.bottom ?? 0) + bottom
                let inner = taken > 0 ? ProposedViewSize(width: proposal.width, height: proposal.height.map { max(0, $0 - taken) }) : proposal
                for node in group {
                    let size = node.sizeThatFits(inner)
                    node.place(at: CGPoint(x: (box.width - size.width) / 2, y: above + (box.height - taken - size.height) / 2),
                               anchor: .topLeading, proposal: inner, by: self)
                }
            }
            layoutSearchChrome(chrome, barHeight: (bars.last ?? nil)?.height ?? 0)
            layoutChromes(bars)
            layoutTitleBar(bars.last ?? nil)
            placeBottomBar(band: bottomBand, below: chrome?.bottom ?? 0)
            // Placing the content may have scrolled it (a programmatic target) past the large
            // title: the screen is placed again under the inline bar.
            guard pass == 0, collapseChanged else { break }
            collapseChanged = false
            bars = self.bars
            laidOutBars = bars
        }
        // The back button sits at the leading edge of the top screen's bar.
        backButton.isShown = (bars.last ?? nil)?.back ?? false
        if backButton.isShown {
            let inset = PlatformMetrics.navigationBackButtonInset
            backButton.place(at: CGPoint(x: inset, y: PlatformMetrics.navigationBackButtonTop + barTopInset), anchor: .topLeading, proposal: .unspecified, by: self)
        }
    }

    /// The bar items of the top screen and, during a slide, of the other one.
    private func layoutChromes(_ bars: [Bar?]) {
        let screens = self.screens
        guard let top = screens.last else { return }
        var live: Set<ObjectIdentifier> = [key(of: top)]
        if drawerSearch?.presented == true, let rest = bar(over: top.nodes, index: screens.count - 1, previousLarge: false, hiddenBySearch: false) {
            // Out of sight under the presented field, they come back with its dismissal.
            layoutChrome(rest, for: key(of: top))
        } else {
            layoutChrome(bars.last ?? nil, for: key(of: top))
        }
        if let slide {
            let other = slide.lowerKey == key(of: top) ? slide.upperKey : slide.lowerKey
            let bar = screens.firstIndex { key(of: $0) == other }.flatMap { $0 < bars.count ? bars[$0] : nil } ?? (other == slide.upperKey ? slide.upperBar : nil)
            live.insert(other)
            layoutChrome(bar, for: other)
        }
        for (key, chrome) in chromes where !live.contains(key) {
            chrome.unmount()
            chromes[key] = nil
        }
    }

    /// iPhone without a Home button: the top screen (and the one under it while a slide shows
    /// both) fills the stack; a scroll view runs under the bar and to the window's bottom, its
    /// content inset, anything else is centred in the part the bars leave.
    private func layoutDeviceScreens(proposal: ProposedViewSize) {
        let screens = self.screens
        let bars = laidOutBars
        let chrome = searchChrome(over: groups.last ?? [])
        let bottomBand = mountBottomBar(over: groups.last ?? [])
        screenBands = (chrome?.top ?? 0, (chrome?.bottom ?? 0) + bottomBand)
        let size = frame.size
        var shown = [screens.count - 1]
        if let slide, let other = screens.firstIndex(where: { [slide.lowerKey, slide.upperKey].contains(key(of: $0)) }), other != screens.count - 1 { shown.insert(other, at: 0) }
        for index in shown where index >= 0 {
            let isTop = index == screens.count - 1
            let above = (bars[index]?.height ?? safeAreaOverlap.top) + (isTop ? screenBands.top : 0)
            let below = safeAreaOverlap.bottom + (isTop ? screenBands.bottom : 0)
            for node in screens[index].nodes {
                if node.extendsIntoSafeArea {
                    node.safeAreaOverlap = EdgeInsets(top: above, leading: safeAreaOverlap.leading, bottom: below, trailing: safeAreaOverlap.trailing)
                    node.place(at: .zero, anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
                } else {
                    let inner = CGSize(width: size.width, height: max(0, size.height - above - below))
                    let fit = node.sizeThatFits(ProposedViewSize(inner))
                    node.place(at: CGPoint(x: (size.width - fit.width) / 2, y: above + (inner.height - fit.height) / 2), anchor: .topLeading, proposal: ProposedViewSize(inner), by: self)
                }
            }
        }
        if topScrollView == nil || topScrollView?.isMounted == false || (topScrollView?.safeAreaOverlap.top ?? 0) == 0 { topScrollView = findTopScrollView() }
        layoutSearchChrome(chrome, barHeight: (bars.last ?? nil)?.height ?? 0)
        layoutChromes(bars)
        layoutTitleBar(bars.last ?? nil)
        placeBottomBar(band: bottomBand, below: chrome?.bottom ?? 0)
        backButton.isShown = (bars.last ?? nil)?.back ?? false
        if backButton.isShown {
            backButton.place(at: CGPoint(x: PlatformMetrics.navigationBackButtonInset, y: PlatformMetrics.navigationBackButtonTop + barTopInset), anchor: .topLeading, proposal: .unspecified, by: self)
        }
        collapseChanged = false
    }

    // MARK: Painting

    override package func paintChildren(into list: inout DisplayList, context: PaintContext) {
        let bars = laidOutBars
        let topKey = screens.last.map { key(of: $0) } ?? ObjectIdentifier(self)
        guard let (slide, cover) = activeSlide else {
            var top = bars.last ?? nil
            // The title control (`titleBar`) draws the inline title itself.
            if titleBar != nil, top?.titleIsControl == true { top?.title = nil }
            if let progress = drawerProgress, let move = drawerMove, let drawerSearch {
                // The content goes with the field; the bar's title and buttons fade under it.
                let presented = drawerSearch.presented
                paintScreen(groups.last ?? [], bar: move.rest, shift: 0, contentShift: move.distance * (presented ? 1 - progress : -progress), barOpacity: 1 - min(1, progress * 2),
                            scroll: presented ? 0 : move.distance * progress, chrome: chromes[topKey], into: &list, context: context)
                paintItems(of: chromes[topKey], bar: move.rest, opacity: 1 - min(1, progress * 2), into: &list, context: context)
            } else {
                paintScreen(groups.last ?? [], bar: top, shift: 0, barOpacity: 1, scroll: largeTitleScroll, chrome: chromes[topKey], into: &list, context: context)
                if drawerSearch?.presented != true { paintItems(of: chromes[topKey], bar: top, opacity: 1, into: &list, context: context) }
            }
            paintChromeNodes(bar: top, into: &list, context: context)
            return
        }
        let bounds = absoluteBounds(context)
        let width = bounds.width
        let parallax = PlatformMetrics.navigationPushParallax
        let upperIsTop = slide.upperKey == topKey
        let index = screens.firstIndex { key(of: $0) == slide.lowerKey }
        let lowerBar = index.flatMap { $0 < bars.count ? bars[$0] : nil }
        let upperBar = upperIsTop ? bars.last ?? nil : slide.upperBar
        let scroll = largeTitleScroll
        list.append(.save)
        list.append(.clipRect(bounds))
        paintScreen(slide.lower, bar: lowerBar, shift: -width * parallax * cover, barOpacity: 1 - cover, scroll: upperIsTop ? slide.otherScroll : scroll, chrome: chromes[slide.lowerKey],
                    into: &list, context: context)
        if cover > 0 { list.append(.fillRect(bounds, RGBA(r: 0, g: 0, b: 0, a: PlatformMetrics.navigationPushDim * cover))) }
        paintScreen(slide.upper, bar: upperBar, shift: width * (1 - cover), barOpacity: cover, scroll: upperIsTop ? scroll : slide.otherScroll, chrome: chromes[slide.upperKey],
                    into: &list, context: context)
        list.append(.restore)
        // The bars' buttons stay where they are and fade into one another (iOS 26).
        paintItems(of: chromes[slide.lowerKey], bar: lowerBar, opacity: max(0, 1 - 2 * cover), into: &list, context: context)
        paintItems(of: chromes[slide.upperKey], bar: upperBar, opacity: max(0, 2 * cover - 1), into: &list, context: context)
        paintChromeNodes(bar: bars.last ?? nil, into: &list, context: context)
    }

    /// The hosted items over the screens, the drawer's field where the scroll and its own
    /// movement have it.
    private func paintChromeNodes(bar: Bar?, into list: inout DisplayList, context: PaintContext) {
        guard drawerSearch != nil, searchBar != nil else {
            for node in chromeNodes { node.paint(into: &list, context: context.child(at: node.presentedFrame)) }
            return
        }
        for node in titleBarNodes + shownBottomBarNodes + (scopeBar?.layoutChildren ?? []) { node.paint(into: &list, context: context.child(at: node.presentedFrame)) }
        if slide == nil { paintDrawer(bar: bar, into: &list, context: context) }
    }

    /// A screen's back button and toolbar items at `opacity`.
    private func paintItems(of chrome: ScreenChrome?, bar: Bar?, opacity: Double, into list: inout DisplayList, context: PaintContext) {
        guard opacity > 0 else { return }
        if bar?.back == true {
            let bounds = absoluteBounds(context)
            backButton.paintLook(into: &list, at: CGPoint(x: bounds.minX, y: bounds.minY + barTopInset), opacity: opacity, context: context)
        }
        for node in chrome?.items?.layoutChildren ?? [] {
            let start = list.commands.count
            node.paint(into: &list, context: context.child(at: node.presentedFrame))
            list.fade(from: start, by: opacity)
        }
    }

    /// One screen shifted sideways by `shift`: its ground (a grouped list's continues under the
    /// bar, as on iOS: ios/nav/basic is grey throughout), its nodes, then its bar's band and
    /// title, which travel with the screen and fade to `barOpacity`.
    private func paintScreen(_ nodes: [ViewNode], bar: Bar?, shift: CGFloat, contentShift: CGFloat = 0, barOpacity: Double, scroll: CGFloat, chrome: ScreenChrome?,
                             into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        if shift != 0 {
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: shift, y: 0)))
        }
        let start = list.commands.count
        let opaque = usesDeviceBars ? runtime.presentation(containing: self)?.groundOpacity ?? 1 : 1
        if bar != nil, let top = nodes.first,
           let ground = (top.descendants(where: { $0.declares && $0 is any _ListGroundProviding }).first as? any _ListGroundProviding)?._groundColor {
            list.append(.fillRect(bounds, ground.resolve(in: environment).multiplyingAlpha(by: opaque)))
        } else if environment.platformProfile.isIOS {
            // An iOS screen is opaque: the window's colour (white; black in the dark appearance)
            // behind content without a ground of its own (ios/dark/nav `push`).
            list.append(.fillRect(bounds, environment.platformProfile.resolve(.windowBackground, scheme: environment.colorScheme).multiplyingAlpha(by: opaque)))
        }
        for node in nodes { node.paint(into: &list, context: context.child(at: node.presentedFrame.offsetBy(dx: 0, dy: contentShift))) }
        if let bar {
            if usesDeviceBars {
                // A `safeAreaBar` under the bar blurs the content up to the window's edge itself.
                let covered = nodes.contains { !$0.descendants(where: { $0.declares && ($0 as? any _EdgeBar)?.coversTopEdge == true }).isEmpty }
                paintDeviceBar(bar, opacity: barOpacity, scroll: scroll, ground: list.ground(from: start, over: bounds), coversTopEdge: covered, chrome: chrome, into: &list, context: context)
            } else if barOpacity > 0 {
                paintBar(bar, opacity: barOpacity, into: &list, context: context)
            }
        }
        if shift != 0 { list.append(.restore) }
    }

    /// iPhone without a Home button (iPhone 17): the content that went under the bar shows
    /// blurred through a tint of the screen's own ground, down to a sharp edge at the bar's
    /// bottom; a large title scrolls away with the content and the inline one takes its place.
    private func paintDeviceBar(_ bar: Bar, opacity: Double, scroll: CGFloat, ground: RGBA?, coversTopEdge: Bool, chrome: ScreenChrome?, into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let profile = environment.platformProfile
        let top = bounds.minY + barTopInset
        let band = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: barTopInset + PlatformMetrics.navigationBarInlineHeight)
        let scroll = titleScroll(scroll, under: bar)
        let past = bar.large ? scroll - bar.collapse : scroll
        let background = runtime.toolbarBackground(for: .navigationBar)
        if let style = background.style {
            style._fill(Path(band), in: band, eoFill: false, environment: environment, scale: context.scale, into: &list)
        } else if background.visibility == .visible {
            list.append(.fillRect(band, ground ?? environment._windowBackground))
        } else if background.visibility != .hidden, past > 0, !coversTopEdge {
            _EdgeBand.paint(band, strength: min(1, Double(past) / 8), ground: ground ?? environment._windowBackground, environment: environment, into: &list)
        }
        guard opacity > 0 else { return }
        let ink = (environment.foregroundColor ?? .primary).resolve(in: environment)
        if bar.large {
            // Pulled down, the title goes with the content.
            let gone = min(1, max(0, Double(scroll / max(1, bar.collapse))))
            let shown = opacity * min(1, max(0, 1.25 * (1 - gone)))
            if shown > 0 {
                let start = list.commands.count
                if let nodes = chrome?.largeTitle?.layoutChildren, !nodes.isEmpty {
                    for node in nodes { node.paint(into: &list, context: context.child(at: node.presentedFrame.offsetBy(dx: 0, dy: -scroll))) }
                } else if let title = bar.title {
                    let font = Font.largeTitle.bold().resolve(profile: profile)
                    let metrics = profile.systemFontMetrics(for: font)
                    let line = bar.subtitle == nil ? PlatformMetrics.navigationLargeTitleTop : PlatformMetrics.navigationLargeTitleTopWithSubtitle
                    let x = bounds.minX + PlatformMetrics.navigationTitleInset
                    list.append(.drawText(title, DisplayFont(font), origin: CGPoint(x: x, y: top + line + metrics.baseline - scroll), ink))
                    if let subtitle = bar.subtitle {
                        let subFont = Font.subheadline.resolve(profile: profile)
                        list.append(.drawText(subtitle, DisplayFont(subFont), origin: CGPoint(x: x, y: top + line + metrics.lineHeight + PlatformMetrics.navigationLargeTitleSubtitleGap + profile.systemFontMetrics(for: subFont).baseline - scroll),
                                              Color.secondary.resolve(in: environment)))
                    }
                }
                list.fade(from: start, by: shown)
            }
        }
        // The inline title: over a large one, once that is under the bar.
        let inline = bar.large ? min(1, max(0, Double(scroll - bar.collapse + 14) / 14)) : 1
        guard inline > 0, let title = bar.title, !(titleBar != nil && bar.titleIsControl) else { return }
        let centre = top + PlatformMetrics.navigationBarItemHeight / 2
        let color = ink.multiplyingAlpha(by: opacity * inline)
        if let subtitle = bar.subtitle, !bar.large {
            // The title and its subtitle share the bar's height (15 and 12 pt).
            let font = Font.subheadline.weight(.semibold).resolve(profile: profile), subFont = Font.caption.resolve(profile: profile)
            let metrics = profile.systemFontMetrics(for: font), subMetrics = profile.systemFontMetrics(for: subFont)
            let first = centre - (metrics.lineHeight + subMetrics.lineHeight) / 2
            let width = runtime.layoutText(title, font: font, width: nil).size.width, subWidth = runtime.layoutText(subtitle, font: subFont, width: nil).size.width
            list.append(.drawText(title, DisplayFont(font), origin: CGPoint(x: bounds.midX - width / 2, y: first + metrics.baseline), color))
            list.append(.drawText(subtitle, DisplayFont(subFont), origin: CGPoint(x: bounds.midX - subWidth / 2, y: first + metrics.lineHeight + subMetrics.baseline),
                                  Color.secondary.resolve(in: environment).multiplyingAlpha(by: opacity)))
        } else {
            let font = Font.headline.resolve(profile: profile)
            let metrics = profile.systemFontMetrics(for: font)
            let width = runtime.layoutText(title, font: font, width: nil).size.width
            list.append(.drawText(title, DisplayFont(font), origin: CGPoint(x: bounds.midX - width / 2, y: centre - metrics.lineHeight / 2 + metrics.baseline), color))
        }
    }

    /// The bar's title and back button at `opacity` (multiplied into the colours: an opacity
    /// group would composite the whole canvas offscreen twice per frame of a slide).
    /// The bar's glass on iOS 26, over content that has scrolled under it (a large title fading,
    /// or the collapsed bar): a tint of the ink at 37/255 at the window's top easing out over
    /// 80 pt (ios/nav/scroll `row1`, `row8`: 218 at the top, 231 at 40 pt, 246 at 60, 253 at
    /// 80 over white), full once the content has moved a quarter of the collapse. At rest there
    /// is none.
    private func paintGlass(strength: Double, into list: inout DisplayList, bounds: CGRect) {
        guard strength > 0 else { return }
        let zone = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: PlatformMetrics.navigationGlassHeight)
        let ink = environment._isDark ? RGBA(r: 255, g: 255, b: 255) : RGBA(r: 0, g: 0, b: 0)
        let stops = [(0.0, 37.0), (0.25, 34.0), (0.5, 24.0), (0.75, 9.0), (1.0, 1.0)].map {
            DisplayGradient.Stop(location: $0.0, color: ink.multiplyingAlpha(by: $0.1 / 255 * strength))
        }
        let gradient = DisplayGradient(kind: .linear(start: zone.origin, end: CGPoint(x: zone.minX, y: zone.maxY)), stops: stops)
        list.append(.fillGradient(Path(zone), gradient))
    }

    private func paintBar(_ bar: Bar, opacity: Double, into list: inout DisplayList, context: PaintContext) {
        var bounds = absoluteBounds(context)
        let profile = environment.platformProfile
        let color = (environment.foregroundColor ?? .primary).resolve(in: environment).multiplyingAlpha(by: opacity)
        // The band fills from the stack's top; the title, glass and back button sit `barTopInset` lower.
        let band = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bar.height)
        bounds.origin.y += barTopInset
        // `toolbarBackground(_, for: .navigationBar)`: a style (or the window colour when
        // `.visible`) fills the bar's band behind the title and items; `.hidden` leaves iOS 26's
        // bare top and no glass (sw-toolbar, unmeasured).
        let background = runtime.toolbarBackground(for: .navigationBar)
        if let style = background.style {
            style._fill(Path(band), in: band, eoFill: false, environment: environment, scale: context.scale, into: &list)
        } else if background.visibility == .visible {
            list.append(.fillRect(band, environment._windowBackground))
        }
        if profile.isIOS, bar.large, bar.collapsed, background.visibility != .hidden, background.style == nil { paintGlass(strength: 1, into: &list, bounds: bounds) }
        if let title = bar.title {
            if bar.showsLargeTitle {
                // The large title scrolls up with the content until it is under the inline zone
                // (the bar collapses once it is gone).
                let font = Font.largeTitle.bold().resolve(profile: profile)
                let metrics = profile.systemFontMetrics(for: font)
                let scroll = largeTitleScroll
                let origin = CGPoint(x: bounds.minX + PlatformMetrics.navigationTitleInset, y: bounds.minY + PlatformMetrics.navigationLargeTitleTop + metrics.baseline - scroll)
                if scroll > 0, profile.isIOS {
                    // iOS 26 (ios/nav/scroll `row1`): the title fades as it travels under the bar's
                    // glass, the window colour thinning to nothing over the inline zone; it is
                    // not clipped.
                    let progress = min(1, scroll / PlatformMetrics.navigationLargeTitleCollapse)
                    list.append(.drawText(title, DisplayFont(font), origin: origin, color.multiplyingAlpha(by: 1 - progress)))
                    paintGlass(strength: min(1, progress * 4), into: &list, bounds: bounds)
                } else {
                    if scroll > 0 {
                        list.append(.save)
                        list.append(.clipRect(CGRect(x: bounds.minX, y: bounds.minY + PlatformMetrics.navigationBarInlineHeight, width: bounds.width,
                                                     height: PlatformMetrics.navigationBarLargeHeight - PlatformMetrics.navigationBarInlineHeight)))
                    }
                    list.append(.drawText(title, DisplayFont(font), origin: origin, color))
                    if scroll > 0 { list.append(.restore) }
                }
            } else {
                let font = Font.headline.resolve(profile: profile)
                let metrics = profile.systemFontMetrics(for: font)
                let width = runtime.layoutText(title, font: font, width: nil).size.width
                if let subtitle = bar.subtitle {
                    // `navigationSubtitle` (unmeasured): the title and a footnote subtitle in the
                    // secondary colour stack as one block, centred where the title alone sits.
                    let subFont = Font.footnote.resolve(profile: profile)
                    let subMetrics = profile.systemFontMetrics(for: subFont)
                    let top = bounds.minY + (PlatformMetrics.navigationBarInlineHeight - metrics.lineHeight - subMetrics.lineHeight) / 2
                    list.append(.drawText(title, DisplayFont(font), origin: CGPoint(x: bounds.midX - width / 2, y: top + metrics.baseline), color))
                    let subWidth = runtime.layoutText(subtitle, font: subFont, width: nil).size.width
                    let secondary = Color.secondary.resolve(in: environment).multiplyingAlpha(by: opacity)
                    list.append(.drawText(subtitle, DisplayFont(subFont), origin: CGPoint(x: bounds.midX - subWidth / 2, y: top + metrics.lineHeight + subMetrics.baseline), secondary))
                } else {
                    let origin = CGPoint(x: bounds.midX - width / 2, y: bounds.minY + (PlatformMetrics.navigationBarInlineHeight - metrics.lineHeight) / 2 + metrics.baseline)
                    list.append(.drawText(title, DisplayFont(font), origin: origin, color))
                }
            }
        }
    }

    override package var paintedChildren: [ViewNode] {
        var children: [ViewNode] = groups.last ?? []
        if backButton.isShown { children.append(backButton) }
        children += largeTitleNodes
        children += itemsBarNodes
        children += titleBarNodes
        children += shownBottomBarNodes
        children += searchChromeNodes
        return children
    }
    override package var structuralChildren: [ViewNode] { [root as ViewNode] + entries.compactMap(\.node) + [scopeBar, searchBar, titleBar, bottomItemsBar].compactMap { $0 } + chromes.values.flatMap { [$0.largeTitle, $0.items].compactMap { $0 } } }

    /// Preferences come from the root and the top screen when the top is a pushed view
    /// (nav/path-change `present`: a value screen under a presented one reports no probe); the
    /// path's own screens all report under a value on top (nav/steps `push2`, macOS 26.2).
    override package func preferenceValue<K: PreferenceKey>(for key: K.Type) -> K.Value? {
        var sources: [ViewNode] = [root]
        if let top = entries.last {
            if case .value = top.kind {
                sources += entries.compactMap(\.node)
            } else if let node = top.node {
                sources.append(node)
            }
        }
        // The bar's items (iOS) report too: ios/sheet/nav probes a button in the bar.
        if let items = topChrome?.items { sources.append(items) }
        if let bottomItemsBar { sources.append(bottomItemsBar) }
        var result: K.Value?
        for child in sources {
            guard let value = child.preferenceValue(for: key) else { continue }
            if result == nil {
                result = value
            } else {
                K.reduce(value: &result!, nextValue: { value })
            }
        }
        return transformPreference(key, result)
    }
    override package var nodeDescription: String { "NavigationStack" }

    override package func unmount() {
        finishSlide()
        endDrawerMove()
        for entry in entries { entry.node?.unmount() }
        entries.removeAll()
        searchBar?.unmount()
        searchBar = nil
        for chrome in chromes.values { chrome.unmount() }
        chromes.removeAll()
        titleBar?.unmount()
        titleBar = nil
        bottomItemsBar?.unmount()
        bottomItemsBar = nil
        scopeBar?.unmount()
        scopeBar = nil
        super.unmount()
    }
}

@MainActor private var nextNavigationIdentifier = 9_950_000

/// The back button in an iOS navigation bar: a 44 pt glass circle with a chevron at the bar's
/// leading edge (ios/nav/push, ios/nav/push-inline); pressing it pops the stack. The stack
/// places it and paints it with the bar (`paintLook`), so it has no drawing of its own.
@MainActor
package final class NavigationBackButtonNode: LeafNode<_NavigationBackButton>, _Interactive {
    private let identifier: Int
    /// Whether the top screen's bar shows it (hit-tested and exposed only then).
    package var isShown = false
    package private(set) var isPressed = false

    override package init(_ context: _NodeContext<_NavigationBackButton>) {
        nextNavigationIdentifier += 1
        identifier = nextNavigationIdentifier
        super.init(context)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: PlatformMetrics.navigationBackButtonDiameter, height: PlatformMetrics.navigationBackButtonDiameter)
    }

    package func pressBegan() {
        isPressed = true
        runtime.requestRepaint()
    }

    package func pressEnded(inside: Bool) {
        isPressed = false
        runtime.requestRepaint()
        if inside { (parent as? NavigationStackNode)?.pop() }
    }

    package var semantics: SemanticsNode {
        SemanticsNode(role: .button, label: _SystemStrings.back(environment.locale), frame: frameInRoot, identifier: identifier)
    }

    /// The circle and chevron at the bar whose origin is `barOrigin` (absolute). The chevron
    /// is the label's colour, as iOS 26 draws it whatever the tint (Docs/elements/iOS.md).
    package func paintLook(into list: inout DisplayList, at barOrigin: CGPoint, opacity: Double = 1, context: PaintContext) {
        let inset = PlatformMetrics.navigationBackButtonInset
        let diameter = PlatformMetrics.navigationBackButtonDiameter
        let circle = context.absoluteRect(CGRect(x: barOrigin.x - context.origin.x + inset, y: barOrigin.y - context.origin.y + PlatformMetrics.navigationBackButtonTop, width: diameter, height: diameter))
        let start = list.commands.count
        let device = environment.platformProfile.metrics.barsUseDeviceSafeArea
        if device { _GlassPainter.paint(Path(roundedRect: circle, cornerRadius: diameter / 2, style: .circular), in: circle, radius: diameter / 2, environment: environment, into: &list) }
        let shown = opacity
        defer { if device { list.fade(from: start, by: shown * (isPressed ? 0.6 : 1)) } }
        let opacity = device ? 1 : opacity
        let fill = device ? RGBA(red: 0, green: 0, blue: 0, alpha: 0) : environment.colorScheme == .dark ? PlatformMetrics.navigationBackFillDark : PlatformMetrics.navigationBackFill
        list.append(.fillRRect(circle, cornerRadius: diameter / 2, fill.multiplyingAlpha(by: opacity)))
        if isPressed, !device { list.append(.fillRRect(circle, cornerRadius: diameter / 2, environment._ink(PlatformMetrics.navigationBackPressedAlpha * opacity))) }
        let size = PlatformMetrics.navigationBackChevronSize
        let centre = CGPoint(x: circle.midX + PlatformMetrics.navigationBackChevronOffset.x, y: circle.midY + PlatformMetrics.navigationBackChevronOffset.y)
        var chevron = Path()
        chevron.move(to: CGPoint(x: centre.x + size.width / 2, y: centre.y - size.height / 2))
        chevron.addLine(to: CGPoint(x: centre.x - size.width / 2, y: centre.y))
        chevron.addLine(to: CGPoint(x: centre.x + size.width / 2, y: centre.y + size.height / 2))
        let tint = (environment.isEnabled ? Color.primary.resolve(in: environment) : environment._ink(PlatformMetrics.disabledLabelOpacity)).multiplyingAlpha(by: opacity)
        list.append(.strokePath(chevron, style: StrokeStyle(lineWidth: PlatformMetrics.navigationBackChevronStroke, lineCap: .round, lineJoin: .round), tint))
    }
}

/// Records a `navigationBarBackButtonHidden`; transparent for layout.
@MainActor
package protocol _NavigationBackButtonHiddenProviding: _Declaring {
    var _hidesBackButton: Bool { get }
}

@MainActor
package final class NavigationBackButtonHiddenNode<Content: View>: UnaryLayoutModifierNode<Content, _NavigationBackButtonHiddenModifier>, _NavigationBackButtonHiddenProviding {
    package var _hidesBackButton: Bool { modifier.hidden }
}

/// Registers its destination builder with the enclosing stack; transparent for layout.
@MainActor
package final class NavigationDestinationNode<Content: View, D: Hashable>: UnaryLayoutModifierNode<Content, _NavigationDestinationModifier<D>> {
    private let type: ObjectIdentifier

    package init(_ context: _NodeContext<ModifiedContent<Content, _NavigationDestinationModifier<D>>>, type: ObjectIdentifier) {
        self.type = type
        super.init(context)
        register()
    }

    override package func update(view: ModifiedContent<Content, _NavigationDestinationModifier<D>>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        register()
    }

    private func register() {
        environment._navigationContext?.stack?.destinations[type] = modifier.builder
    }
}

/// Pushes its destination while its binding is true.
@MainActor
package final class NavigationPresentedDestinationNode<Content: View>: UnaryLayoutModifierNode<Content, _NavigationPresentedSync> {
    override package init(_ context: _NodeContext<ModifiedContent<Content, _NavigationPresentedSync>>) {
        super.init(context)
        sync()
    }

    override package func update(view: ModifiedContent<Content, _NavigationPresentedSync>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        sync()
    }

    private func sync() {
        guard let stack = environment._navigationContext?.stack else { return }
        if modifier.presented {
            stack.present(modifier.destination, isPresented: modifier.binding, owner: ObjectIdentifier(self))
        } else {
            stack.dismiss(owner: ObjectIdentifier(self))
        }
    }
}

/// The title and display mode a navigation stack finds in its top view's subtree (iOS bar).
@MainActor
package protocol _NavigationTitleProviding: _Declaring {
    var _navigationTitle: String { get }
    /// The binding a `navigationTitle(_: Binding<String>)` renames (nil for a fixed title).
    var _navigationTitleBinding: Binding<String>? { get }
}

/// A `navigationSubtitle` in a screen's subtree (iOS bar).
@MainActor
package protocol _NavigationSubtitleProviding: _Declaring {
    var _navigationSubtitle: String { get }
}

/// Records a `navigationSubtitle`; transparent for layout.
@MainActor
package final class NavigationSubtitleNode<Content: View>: UnaryLayoutModifierNode<Content, _NavigationSubtitleModifier>, _NavigationSubtitleProviding {
    package var _navigationSubtitle: String { modifier.subtitle }
}

@MainActor
package protocol _NavigationTitleDisplayModeProviding: _Declaring {
    var _titleDisplayMode: NavigationBarItem.TitleDisplayMode { get }
}

/// Records a `navigationBarTitleDisplayMode`; transparent for layout.
@MainActor
package final class NavigationTitleDisplayModeNode<Content: View>: UnaryLayoutModifierNode<Content, _NavigationTitleDisplayModeModifier>, _NavigationTitleDisplayModeProviding {
    package var _titleDisplayMode: NavigationBarItem.TitleDisplayMode { modifier.mode }
}

/// Records the navigation title on the runtime (the window's title); transparent for layout.
/// A title inside a sheet or other presentation is that presentation's, not the window's.
@MainActor
package final class NavigationTitleNode<Content: View>: UnaryLayoutModifierNode<Content, _NavigationTitleModifier>, _NavigationTitleProviding {
    package var _navigationTitle: String { modifier.title }
    package var _navigationTitleBinding: Binding<String>? { modifier.binding }

    private var isPresented: Bool {
        var current = parent
        while let node = current {
            if node is PresentationNode { return true }
            current = node.parent
        }
        return false
    }

    override package init(_ context: _NodeContext<ModifiedContent<Content, _NavigationTitleModifier>>) {
        super.init(context)
        if !isPresented { runtime.navigationTitle = modifier.title }
    }

    override package func update(view: ModifiedContent<Content, _NavigationTitleModifier>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        if !isPresented { runtime.navigationTitle = modifier.title }
    }
}

extension Runtime {
    /// The stack whose top screen a finger at `point` can swipe away: the innermost one there.
    package func swipeBackStack(at point: CGPoint) -> NavigationStackNode? {
        guard animatesMotion else { return nil }
        let (roots, _) = touchedRoots(at: point)
        for root in roots.reversed() {
            let stacks = root.descendants(where: { $0 is NavigationStackNode }).compactMap { $0 as? NavigationStackNode }
            if let stack = stacks.last(where: { $0.canSwipeBack && windowFrame(of: $0).contains(point) }) { return stack }
        }
        return nil
    }

    /// Pops the innermost navigation stack that has something pushed (a host's back button or
    /// key). Returns false when nothing was popped.
    @discardableResult
    public func navigateBack() -> Bool {
        let stacks = root.descendants(where: { $0 is NavigationStackNode }).compactMap { $0 as? NavigationStackNode }
        for stack in stacks.reversed() where stack.pop() { return true }
        return false
    }
}
