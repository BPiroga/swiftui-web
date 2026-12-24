// The presentation layer: sheets, popovers, alerts and menus are nodes owned by the runtime,
// laid out over the window after the main tree, painted last and hit-tested first
// (Docs/elements/Presentation.md).

/// A presented panel and its content, positioned relative to the window (and an anchor node for
/// popovers and menus).
@MainActor
package final class PresentationNode: ViewNode {
    package let kind: _PresentationKind
    package private(set) var content: TypedNode<AnyView>!
    package weak var anchor: ViewNode?
    /// Where a menu without an anchor node opens (context menus: the pointer).
    package let anchorPoint: CGPoint?
    /// Resets the presenting binding; runs `onDismiss`.
    package let onDismissRequested: @MainActor () -> Void
    /// The element focused when the presentation opened, focused again when it closes.
    package var focusToRestore: (identifier: Int, keyboard: Bool)?
    package private(set) var panel: CGRect = .zero
    package private(set) var contentFrame: CGRect = .zero
    /// The menu row the arrow keys highlighted (an index into `interactiveNodes`).
    package private(set) var highlightedIndex: Int?

    /// Hover over a menu: the row under `point` (window coordinates) is highlighted, none when
    /// the pointer is elsewhere. Returns whether the highlight changed.
    @discardableResult
    package func highlightRow(at point: CGPoint?) -> Bool {
        guard kind.isMenu else { return false }
        var index: Int?
        if let point, panel.contains(point) {
            index = interactiveNodes.firstIndex { $0.frameInRoot.contains(point) }
        }
        guard index != highlightedIndex else { return false }
        highlightedIndex = index
        return true
    }
    private var arrow: (edge: Edge, tip: CGPoint)?

    /// The card's place and movement (Runtime/SheetCard.swift).
    package var card = SheetCard()
    private let sheetGround = _SheetGround()
    /// Runs once the presentation is gone, its way out included (`onDismiss`).
    package var onGone: (@MainActor () -> Void)?
    /// Where it stands among the presentations that show, those on their way out included.
    package let order: Int

    package init(runtime: Runtime, kind: _PresentationKind, view: AnyView, environment: EnvironmentValues, anchor: ViewNode?,
                 anchorPoint: CGPoint? = nil, fullScreen: Bool = false, onDismissRequested: @escaping @MainActor () -> Void) {
        self.kind = kind
        options.fullScreen = fullScreen
        runtime.presentationOrder += 1
        order = runtime.presentationOrder
        self.anchor = anchor
        self.anchorPoint = anchorPoint
        self.onDismissRequested = onDismissRequested
        super.init(parent: runtime.root, runtime: runtime, environment: environment)
        var contentEnvironment = environment
        contentEnvironment.dismiss = DismissAction { [weak self] in self?.dismiss() }
        contentEnvironment.isPresented = true
        contentEnvironment._sheetGround = isCard ? sheetGround : nil
        content = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: contentEnvironment))
        if preferredColorScheme != nil { applyPreferredColorScheme() }
    }

    package var isModal: Bool {
        switch kind {
        case .sheet: return !letsBackgroundThrough
        case .alert, .dialog: return true
        case .popover, .menu, .submenu, .window: return false
        }
    }

    /// A sheet's options, told by the `presentationDetents` and `presentationDragIndicator`
    /// modifiers inside its content (`PresentationOptionsNode`).
    package struct Options {
        package var detents: Set<PresentationDetent> = [.large]
        package var dragIndicator: Visibility = .automatic
        package var interactiveDismissDisabled = false
        /// `fullScreenCover`: the content fills the window, undimmed, with no card.
        package var fullScreen = false
        /// `presentationDetents(_:selection:)`: the bound detent and what writes it.
        package var selectedDetent: PresentationDetent?
        package var selectDetent: (@MainActor (PresentationDetent) -> Void)?
        package var backgroundInteraction = PresentationBackgroundInteraction.Kind.automatic
        package var contentScrollsFirst = false
        package var cornerRadius: CGFloat?
        package var background: AnyShapeStyle?
    }
    package var options = Options()

    /// The platform's metrics, read explicitly: presentations lay out and paint outside a node's
    /// own profile selection.
    private var metrics: PlatformMetricsTable { environment.platformProfile.metrics }

    /// The frame the platform's window for this presentation would have: the panel, or a
    /// popover's panel plus its window margin (macOS 27; the harness records the windows).
    package var windowFrame: CGRect {
        if case .popover = kind, metrics.sheetsCentred { return panel.insetBy(dx: -metrics.popoverWindowMargin, dy: -metrics.popoverWindowMargin) }
        return panel
    }

    /// The heights of the sheet's detents in `window`, ascending, from the window's bottom edge
    /// to the card's top: the medium detent's measured height, a fraction or a point height, a
    /// custom detent's `height(in:)` with the largest detent's height as its context's
    /// `maxDetentValue` (a custom detent that returns nil is left out). A detent as tall as the
    /// large one is it; a sheet left with none rests at the large one.
    private func detentHeights(window: CGSize) -> [(detent: PresentationDetent, height: CGFloat)] {
        let m = metrics
        let largest = window.height - sheetTopInset(m)
        let context = PresentationDetent.Context(maxDetentValue: largest, environment: content.environment)
        var heights = options.detents.compactMap { detent -> (detent: PresentationDetent, height: CGFloat)? in
            let height: CGFloat?
            switch detent.kind {
            case .large: height = largest
            case .medium: height = (window.height * m.sheetMediumHeightFraction).rounded()
            case .fraction(let fraction): height = (largest * fraction).rounded()
            case .height(let points): height = points
            case .custom: height = detent.resolveHeight(context)
            }
            return height.map { (detent, min(largest, max(m.sheetMediumBottomInset, $0))) }
        }
        if heights.isEmpty { heights = [(.large, largest)] }
        return heights.sorted { $0.height < $1.height }
    }

    /// Secondary windows: the title bar above the content and the close button in it.
    package static let windowTitleBarHeight: CGFloat = 28
    package static let windowCornerRadius: CGFloat = 10
    package static let windowCascade: CGFloat = 24
    package var closeButtonFrame: CGRect {
        CGRect(x: panel.minX + 13, y: panel.minY + (Self.windowTitleBarHeight - 12) / 2, width: 12, height: 12)
    }

    /// A secondary window's scene options (sw-windows): where it opens, whether its corner
    /// resizes it, whether it has a title bar.
    package struct WindowOptions {
        package var defaultPosition: UnitPoint?
        package var resizable = true
        package var hidesTitleBar = false
    }
    package var windowOptions = WindowOptions()
    /// The title bar's height for this window (none when hidden; the lights still show).
    package var titleBarHeight: CGFloat { windowOptions.hidesTitleBar ? 0 : Self.windowTitleBarHeight }
    /// Where the user dragged the window to, and the size its corner was dragged to.
    package var windowOrigin: CGPoint?
    package var windowSize: CGSize?
    /// A window the host shows as a real window of its own (`Runtime.realWindowHost`): its
    /// frame is not clamped to the main window and the main list does not paint it.
    package var isHostedWindow = false
    /// The 16 pt square at the bottom-trailing corner that resizes a resizable window.
    package var resizeGripFrame: CGRect { CGRect(x: panel.maxX - 16, y: panel.maxY - 16, width: 16, height: 16) }
    /// The title bar's draggable part (beside the lights), or the top 16 pt without a bar.
    package var dragBarFrame: CGRect {
        let height = windowOptions.hidesTitleBar ? 16 : Self.windowTitleBarHeight
        return CGRect(x: panel.minX + 72, y: panel.minY, width: max(0, panel.width - 72), height: height)
    }

    /// Removes the presentation and resets its binding.
    package func dismiss() {
        guard isMounted, !card.isLeaving else { return }
        runtime.remove(presentation: self)
        onDismissRequested()
    }

    package func update(view: AnyView) {
        content.update(view: view, environment: content.environment, force: false)
    }

    /// `preferredColorScheme` inside the presentation: the presentation (its panel and content)
    /// takes the scheme on its own, the window keeps its appearance (sw-dark, 2026-10-11).
    package var preferredColorScheme: ColorScheme? {
        didSet { if preferredColorScheme != oldValue { applyPreferredColorScheme() } }
    }

    // MARK: Sheet toolbars (sw-toolbar)

    /// `toolbar` modifiers inside the presentation: a macOS sheet (or a window) shows their
    /// items in a bar of its own across its top (unmeasured: the bar is the window toolbar's
    /// 52 pt row, the sheet's panel grows by it).
    package private(set) var toolbarSources: [ToolbarSource] = []
    package private(set) var toolbarBar: ToolbarChromeNode?

    package func registerToolbar(_ node: ViewNode, items: [_ToolbarItemData]) {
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

    private var toolbarItems: [_ToolbarItemData] { toolbarSources.filter { $0.node?.isMounted == true }.flatMap(\.items) }

    /// The bar's height when the presentation has one: a sheet or window with toolbar items.
    private var toolbarHeight: CGFloat {
        guard kind == .sheet || kind.isWindow, !metrics.sheetsFillWindow, !toolbarItems.isEmpty else { return 0 }
        return Runtime.toolbarHeight
    }

    /// Builds or drops the bar and lays it out across the panel's top (below a window's title bar).
    private func layoutToolbar(top: CGFloat) {
        let items = toolbarItems
        guard !items.isEmpty, toolbarHeight > 0 else {
            toolbarBar?.unmount()
            toolbarBar = nil
            return
        }
        let view = AnyView(_ToolbarBarView(items: items, title: nil, search: nil, scopes: nil))
        if let toolbarBar {
            toolbarBar.update(view: view, environment: environment)
        } else {
            toolbarBar = ToolbarChromeNode(runtime: runtime, view: view, environment: environment)
        }
        toolbarBar?.layout(in: CGSize(width: panel.width, height: Runtime.toolbarHeight))
        toolbarBar?.frame.origin = CGPoint(x: panel.minX, y: panel.minY + top)
    }

    /// Moves the presentation and its content to the preferred scheme (the modifier may tell
    /// it while the content is still being built: `init` applies it afterwards), or to the
    /// root's when that moved under an open presentation (Ember's onboarding cover picks Dark
    /// and shows it at once, decision 0021).
    package func applyPreferredColorScheme() {
        guard let content else { return }
        let scheme = preferredColorScheme ?? runtime.rootEnvironment.colorScheme
        guard scheme != environment.colorScheme else { return }
        environment.colorScheme = scheme
        var contentEnvironment = content.environment
        contentEnvironment.colorScheme = scheme
        content.update(view: content.view, environment: contentEnvironment, force: true)
        runtime.requestLayout(invalidatingSizes: true)
    }

    private var target: ViewNode? { content.layoutChildren.first }

    // MARK: Layout

    /// Places the content in a box of `size` at the panel's origin whose edges are unsafe by
    /// `insets`: a scroll view or a navigation stack fills the box and insets its own content,
    /// anything else is centred in the safe part and may extend beyond it.
    private func placeInSafeArea(_ target: ViewNode, size: CGSize, insets: EdgeInsets) {
        contentSafeArea = insets
        guard let root = runtime.root else { return }
        if target.extendsIntoSafeArea {
            target.safeAreaOverlap = insets
            target.place(at: panel.origin, anchor: .topLeading, proposal: ProposedViewSize(size), by: root)
        } else {
            let safe = CGRect(x: panel.minX, y: panel.minY + insets.top, width: size.width, height: max(0, size.height - insets.top - insets.bottom))
            target.place(at: CGPoint(x: safe.midX, y: safe.midY), anchor: .center, proposal: ProposedViewSize(safe.size), by: root)
        }
    }

    /// The unsafe depth of the content's edges, for `RootNode.assignSafeArea`: the card's own,
    /// not the window's (a card starts below the window's).
    package private(set) var contentSafeArea: EdgeInsets?
    package func contains(contentRoot node: ViewNode) -> Bool { target === node }

    package func layout(in window: CGSize) {
        guard let target else { return }
        isHostedWindow = kind.isWindow && runtime.realWindowHost != nil
        let m = metrics
        // macOS 27 sheets, alerts and popovers are windows the size of their content (which pads
        // itself); menus pad nothing either.
        var padsNothing = kind.isMenu
        if m.sheetsCentred, !environment.platformProfile.isIOS {
            switch kind {
            case .sheet, .alert, .dialog, .popover: padsNothing = true
            default: break
            }
        }
        let padding: CGFloat = padsNothing ? 0 : PlatformMetrics.presentationPadding
        if !isCard, !kind.isWindow { beginPop() }
        switch kind {
        case .sheet where options.fullScreen && !m.sheetsFillWindow:
            // A full-screen cover: the window is the panel; the content fills it.
            panel = CGRect(origin: .zero, size: window)
            arrow = nil
            contentFrame = panel
            placeInSafeArea(target, size: window, insets: runtime.safeAreaInsets)
            return
        case .sheet where m.sheetsFillWindow:
            // iOS: the large detent's card from `sheetTopInset` to the bottom, a smaller one
            // floating in from the sides and the bottom; a cover fills the window.
            updateStops(window: window, heights: options.fullScreen ? [] : detentHeights(window: window))
            arrow = nil
            let g = drawnGeometry
            panel = g.card
            // Laid out at the window's width where a floating card is the sheet drawn smaller.
            let size = CGSize(width: panel.width / g.scale, height: panel.height / g.scale)
            let safe = runtime.safeAreaInsets
            if options.fullScreen {
                contentFrame = panel
                placeInSafeArea(target, size: size, insets: safe)
            } else if m.barsUseDeviceSafeArea {
                contentFrame = CGRect(origin: panel.origin, size: size)
                placeInSafeArea(target, size: size, insets: EdgeInsets(top: 0, leading: 0, bottom: max(0, safe.bottom - (window.height - panel.maxY)) / g.scale, trailing: 0))
            } else {
                let fit = target.sizeThatFits(ProposedViewSize(panel.size))
                contentFrame = CGRect(x: panel.midX - fit.width / 2, y: panel.midY - fit.height / 2, width: fit.width, height: fit.height)
                target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(fit), by: runtime.root)
            }
            return
        case .dialog where m.dialogsArePopovers:
            // iOS: a panel of `dialogWidth` centred on its source and floating above it, an arrow
            // pointing down at the source (below it when there is no room above); iOS 27 centres
            // the panel on the source itself, no arrow, kept inside the window.
            let size = target.sizeThatFits(ProposedViewSize(width: m.dialogFitsLabels ? window.width - 2 * m.dialogWindowMargin : m.dialogWidth, height: nil))
            let source = anchor.map(runtime.windowFrame) ?? CGRect(x: window.width / 2, y: window.height / 2, width: 0, height: 0)
            let x = min(max(m.dialogWindowMargin, (source.midX - size.width / 2).rounded(.down)), max(m.dialogWindowMargin, window.width - size.width - m.dialogWindowMargin))
            if m.dialogCentredOnSource {
                let margin = PlatformMetrics.sheetMargin
                let y = min(max(margin, (source.midY - size.height / 2).rounded()), max(margin, window.height - size.height - margin))
                panel = CGRect(x: x, y: y, width: size.width, height: size.height)
                arrow = nil
                contentFrame = panel
                target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(size), by: runtime.root)
                return
            }
            let above = source.minY - m.dialogSourceGap - m.dialogArrowHeight - size.height
            if above >= (m.dialogIsGlass ? runtime.safeAreaInsets.top : 0) {
                panel = CGRect(x: x, y: above, width: size.width, height: size.height)
                arrow = (.bottom, CGPoint(x: source.midX, y: source.minY - m.dialogSourceGap))
            } else {
                panel = CGRect(x: x, y: source.maxY + m.dialogSourceGap + m.dialogArrowHeight, width: size.width, height: size.height)
                arrow = (.top, CGPoint(x: source.midX, y: source.maxY + m.dialogSourceGap))
            }
            contentFrame = panel
            target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(size), by: runtime.root)
            return
        case .sheet:
            // The content's ideal size, limited to the window less the margins (a taller content is
            // proposed the limit, so a ScrollView inside scrolls); a toolbar inside adds its bar
            // across the top.
            let bar = toolbarHeight
            let limit = ProposedViewSize(width: window.width - 2 * PlatformMetrics.sheetMargin - 2 * padding, height: nil)
            var size = target.sizeThatFits(limit)
            let maximumHeight = max(0, window.height - 2 * PlatformMetrics.sheetMargin - 2 * padding - bar)
            if size.height > maximumHeight { size = target.sizeThatFits(ProposedViewSize(width: limit.width, height: maximumHeight)); size.height = min(size.height, maximumHeight) }
            if m.sheetsCentred {
                // macOS 27 (presentation/mac-sheet): the sheet window is the content's size in
                // whole points, centred in the window as AppKit rounds (x up at a half, y from the
                // bottom), no padding of its own.
                let width = (size.width + 2 * padding).rounded(.up), height = (size.height + 2 * padding + bar).rounded(.up)
                let x = ((window.width - width) / 2).rounded(.toNearestOrAwayFromZero)
                let y = window.height - height - ((window.height - height) / 2).rounded(.toNearestOrAwayFromZero)
                panel = CGRect(x: x, y: y, width: width, height: height)
            } else {
                panel = CGRect(x: (window.width - size.width) / 2 - padding, y: 0, width: size.width + 2 * padding, height: size.height + 2 * padding + bar)
            }
            arrow = nil
            if bar > 0 {
                layoutToolbar(top: 0)
                contentFrame = CGRect(x: panel.minX + padding, y: panel.minY + bar + padding, width: size.width, height: size.height)
                target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(contentFrame.size), by: runtime.root)
                return
            }
            layoutToolbar(top: 0)
        case .alert, .dialog:
            let size = target.sizeThatFits(ProposedViewSize(width: nil, height: nil))
            if m.sheetsCentred {
                // macOS 27 (presentation/mac-alert): the alert window centred with AppKit's rounding.
                let height = size.height.rounded(.up), width = size.width.rounded(.up)
                let x = ((window.width - width) / 2).rounded(.toNearestOrAwayFromZero)
                let y = window.height - height - ((window.height - height) / 2).rounded(.toNearestOrAwayFromZero)
                panel = CGRect(x: x, y: y, width: width, height: height)
            } else {
                panel = CGRect(x: (window.width - size.width) / 2, y: (window.height - size.height) / 2, width: size.width, height: size.height)
            }
            arrow = nil
        case .popover(let edge, let attachment):
            let size = target.sizeThatFits(ProposedViewSize(width: nil, height: nil))
            let width = size.width + 2 * padding, height = size.height + 2 * padding
            let bounds = anchor.map(runtime.windowFrame) ?? CGRect(x: window.width / 2, y: window.height / 2, width: 0, height: 0)
            // The attachment anchor: the view's bounds, a rect in them, or a point of them.
            let source: CGRect
            switch attachment {
            case .rect(.bounds): source = bounds
            case .rect(.rect(let rect)): source = rect.offsetBy(dx: bounds.minX, dy: bounds.minY)
            case .point(let unit): source = CGRect(x: bounds.minX + unit.x * bounds.width, y: bounds.minY + unit.y * bounds.height, width: 0, height: 0)
            }
            let gap = PlatformMetrics.popoverArrowHeight
            var origin: CGPoint
            if m.sheetsCentred {
                // macOS 27 (presentation/mac-popover): the popover window is the content plus a
                // 15 pt margin all round (the arrow lives in it), its edge on the source's — the
                // default `.top` arrow edge puts it above the source, `.bottom` below — centred
                // on the source at whole points.
                let margin = m.popoverWindowMargin
                let panelWidth = size.width.rounded(.up), panelHeight = size.height.rounded(.up)
                switch edge {
                case .top: origin = CGPoint(x: (source.midX - panelWidth / 2).rounded(), y: source.minY - margin - panelHeight)
                case .bottom: origin = CGPoint(x: (source.midX - panelWidth / 2).rounded(), y: source.maxY + margin)
                case .leading: origin = CGPoint(x: source.minX - margin - panelWidth, y: (source.midY - panelHeight / 2).rounded())
                case .trailing: origin = CGPoint(x: source.maxX + margin, y: (source.midY - panelHeight / 2).rounded())
                }
                origin.x = min(max(origin.x, margin), max(margin, window.width - panelWidth - margin))
                origin.y = min(max(origin.y, margin), max(margin, window.height - panelHeight - margin))
                panel = CGRect(origin: origin, size: CGSize(width: panelWidth, height: panelHeight))
                let tip: CGPoint
                switch edge {
                case .top: tip = CGPoint(x: source.midX, y: panel.maxY + gap)
                case .bottom: tip = CGPoint(x: source.midX, y: panel.minY - gap)
                case .leading: tip = CGPoint(x: panel.maxX + gap, y: source.midY)
                case .trailing: tip = CGPoint(x: panel.minX - gap, y: source.midY)
                }
                // The arrow points away from the panel toward the source: its edge is the opposite one.
                let arrowEdge: Edge = edge == .top ? .bottom : edge == .bottom ? .top : edge == .leading ? .trailing : .leading
                arrow = (arrowEdge, tip)
                contentFrame = panel
                target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(contentFrame.size), by: runtime.root)
                return
            }
            switch edge {
            case .top: origin = CGPoint(x: source.midX - width / 2, y: source.maxY + gap)
            case .bottom: origin = CGPoint(x: source.midX - width / 2, y: source.minY - gap - height)
            case .leading: origin = CGPoint(x: source.maxX + gap, y: source.midY - height / 2)
            case .trailing: origin = CGPoint(x: source.minX - gap - width, y: source.midY - height / 2)
            }
            origin.x = min(max(origin.x, PlatformMetrics.sheetMargin), max(PlatformMetrics.sheetMargin, window.width - width - PlatformMetrics.sheetMargin)).rounded()
            origin.y = min(max(origin.y, PlatformMetrics.sheetMargin), max(PlatformMetrics.sheetMargin, window.height - height - PlatformMetrics.sheetMargin)).rounded()
            panel = CGRect(origin: origin, size: CGSize(width: width, height: height))
            let tip: CGPoint
            switch edge {
            case .top: tip = CGPoint(x: source.midX, y: source.maxY)
            case .bottom: tip = CGPoint(x: source.midX, y: source.minY)
            case .leading: tip = CGPoint(x: source.maxX, y: source.midY)
            case .trailing: tip = CGPoint(x: source.minX, y: source.midY)
            }
            arrow = (edge, tip)
        case .menu:
            let size = target.sizeThatFits(ProposedViewSize(width: nil, height: nil))
            let source = anchor.map(runtime.windowFrame) ?? anchorPoint.map { CGRect(origin: $0, size: .zero) } ?? .zero
            var origin = CGPoint(x: source.minX, y: source.maxY + PlatformMetrics.menuGap)
            origin.x = min(max(origin.x, 0), max(0, window.width - size.width))
            if origin.y + size.height > window.height { origin.y = max(0, source.minY - PlatformMetrics.menuGap - size.height) }
            panel = CGRect(origin: origin, size: size)
            arrow = nil
        case .window(_, let defaultSize):
            // Content-sized (or the scene's default size, or the size its corner was dragged
            // to), clamped to the window with a margin; at the scene's default position (else
            // centred) cascaded by the number of windows already open, or where it was dragged.
            let margin = PlatformMetrics.sheetMargin
            let bar = titleBarHeight + toolbarHeight
            let available = isHostedWindow ? CGSize(width: 1e6, height: 1e6) : CGSize(width: max(0, window.width - 2 * margin), height: max(0, window.height - 2 * margin - bar))
            var size: CGSize
            if let dragged = windowSize {
                size = CGSize(width: min(dragged.width, available.width), height: min(dragged.height, available.height))
            } else if let defaultSize {
                size = CGSize(width: min(defaultSize.width, available.width), height: min(defaultSize.height, available.height))
            } else {
                let natural = target.sizeThatFits(ProposedViewSize(width: nil, height: nil))
                size = CGSize(width: min(natural.width + 2 * padding, available.width), height: min(natural.height + 2 * padding, available.height))
            }
            var origin: CGPoint
            if let dragged = windowOrigin {
                origin = dragged
            } else {
                let index = runtime.presentations.filter { $0.kind.isWindow }.firstIndex { $0 === self } ?? 0
                let cascade = CGFloat(index) * Self.windowCascade
                let unit = windowOptions.defaultPosition ?? .center
                origin = CGPoint(x: ((window.width - size.width) * unit.x + cascade).rounded(), y: ((window.height - size.height - bar) * unit.y + cascade).rounded())
            }
            if !isHostedWindow {
                origin.x = min(max(margin, origin.x), max(margin, window.width - size.width - margin))
                origin.y = min(max(margin, origin.y), max(margin, window.height - size.height - bar - margin))
            }
            panel = CGRect(x: origin.x, y: origin.y, width: size.width, height: size.height + bar)
            arrow = nil
            layoutToolbar(top: titleBarHeight)
            contentFrame = CGRect(x: panel.minX + padding, y: panel.minY + bar + padding, width: size.width - 2 * padding, height: size.height - 2 * padding)
            target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(contentFrame.size), by: runtime.root)
            return
        case .submenu:
            // Beside the parent row, its first item level with the row; flipped to the left
            // when it would overflow.
            let size = target.sizeThatFits(ProposedViewSize(width: nil, height: nil))
            let source = anchor.map(runtime.windowFrame) ?? .zero
            var origin = CGPoint(x: source.maxX, y: source.minY - PlatformMetrics.menuVerticalPadding)
            if origin.x + size.width > window.width { origin.x = max(0, source.minX - size.width) }
            origin.y = min(max(origin.y, 0), max(0, window.height - size.height))
            panel = CGRect(origin: origin, size: size)
            arrow = nil
        }
        // iOS alerts carry their insets in their content.
        let inset = kind == .alert && m.alertInsets.top != PlatformMetrics.presentationPadding && environment.platformProfile.isIOS ? 0 : padding
        contentFrame = panel.insetBy(dx: inset, dy: inset)
        target.place(at: contentFrame.origin, anchor: .topLeading, proposal: ProposedViewSize(contentFrame.size), by: runtime.root)
    }

    // MARK: Painting

    /// A hosted window's content for its own window: the background, the toolbar and the
    /// content, with the panel's content origin at `context.origin` (the title bar is the real
    /// window's).
    package func paintHostedWindowContent(into list: inout DisplayList, context: PaintContext) {
        let bar = titleBarHeight
        let content = CGRect(x: panel.minX, y: panel.minY + bar, width: panel.width, height: panel.height - bar)
        list.append(.fillRect(context.absoluteRect(content), environment._windowBackground))
        if let toolbarBar { toolbarBar.paint(into: &list, context: context.child(at: toolbarBar.frame)) }
        if let target { target.paint(into: &list, context: context.child(at: target.presentedFrame)) }
    }

    /// iOS: the dimming, the card where it is on its way (its top corners only when it runs off
    /// the window, floating in the glass fill otherwise), the content scaled with it, the
    /// grabber; or a cover's ground and content.
    private func paintCard(into list: inout DisplayList, context: PaintContext) {
        guard let target else { return }
        let m = metrics
        let g = drawnGeometry
        let window = context.absoluteRect(CGRect(origin: .zero, size: runtime.layoutSize))
        if !options.fullScreen {
            let dim = m.presentationDimAlpha * dimStrength
            if dim > 0 { list.append(.fillRect(window, RGBA(red: 0, green: 0, blue: 0, alpha: dim))) }
        }
        let fading = card.fades ? cardPresence : 1
        if fading < 1 { list.append(.beginGroup(opacity: fading)) }
        list.append(.save)
        // The card is painted where it was laid out, then moved: the shift and the scale are the
        // only things a sliding frame changes.
        var transform = CGAffineTransform(translationX: -panel.minX, y: -panel.minY)
        if g.scale != 1 { transform = transform.concatenating(CGAffineTransform(scaleX: g.scale, y: g.scale)) }
        transform = transform.concatenating(CGAffineTransform(translationX: g.card.minX, y: g.card.minY + g.shift))
        let cardRect = context.absoluteRect(CGRect(x: g.card.minX, y: g.card.minY + g.shift, width: g.card.width, height: g.card.height))
        if options.fullScreen {
            if g.shift != 0 { list.append(.concat(CGAffineTransform(translationX: 0, y: g.shift))) }
            // The cover's ground is the system background; its content paints over it.
            list.append(.fillRect(window, options.background == nil ? environment.platformProfile.resolve(.windowBackground, scheme: environment.colorScheme) : RGBA(r: 0, g: 0, b: 0, a: 0)))
            if let background = options.background { background._fill(Path(window), in: window, eoFill: false, environment: environment, scale: context.scale, into: &list) }
            target.paint(into: &list, context: context.child(at: target.presentedFrame))
        } else {
            let radius = options.cornerRadius ?? m.sheetCornerRadius
            let floating = g.spread < 1
            let bottomRadius = floating ? (m.sheetFloatingBottomRadius > 0 ? m.sheetFloatingBottomRadius * (1 - g.spread * 0.6) : radius) : 0
            // A full-width card runs off the window's bottom, however far it is lifted.
            let extra: CGFloat = floating ? 0 : radius + max(0, -g.shift)
            let shape = Path(roundedRect: CGRect(x: cardRect.minX, y: cardRect.minY, width: cardRect.width, height: cardRect.height + extra),
                             cornerRadii: RectangleCornerRadii(topLeading: radius, bottomLeading: bottomRadius, bottomTrailing: bottomRadius, topTrailing: radius), style: .continuous)
            if floating {
                for (spread, alpha) in [(4.0, 0.02), (12.0, 0.015), (24.0, 0.01)] {
                    list.append(.fillRRect(cardRect.insetBy(dx: -spread, dy: -spread), cornerRadius: radius + spread, RGBA(red: 0, green: 0, blue: 0, alpha: alpha)))
                }
            }
            if let background = options.background {
                background._fill(shape, in: cardRect, eoFill: false, environment: environment, scale: context.scale, into: &list)
            } else {
                let ground = environment.platformProfile.resolve(.windowBackground, scheme: environment.colorScheme)
                if isGlass {
                    // Less than a full-width sheet is glass over the dimmed view behind; it turns
                    // opaque as it grows.
                    list.append(.backdropBlur(shape, bounds: cardRect, radius: 24))
                    let tint = m.sheetGlassTintAlpha + (1 - m.sheetGlassTintAlpha) * Double(g.spread)
                    list.append(.fillPath(shape, environment._isDark ? RGBA(red: 0.13, green: 0.13, blue: 0.14, alpha: min(1, tint + 0.1)) : RGBA(red: 1, green: 1, blue: 1, alpha: tint)))
                } else {
                list.append(.fillPath(shape, floating && !m.sheetScalesFloatingContent ? m.presentationGlassFill : ground))
                }
            }
            // The content is clipped to the card: a navigation stack's ground (ios/sheet/nav)
            // would square the corners.
            list.append(.clipPath(shape))
            list.append(.save)
            if transform != .identity { list.append(.concat(transform)) }
            var inner = context
            inner.visibleRect = nil
            sheetGround.opacity = groundOpacity
            target.paint(into: &list, context: inner.child(at: target.presentedFrame))
            list.append(.restore)
            if showsGrabber {
                let size = m.sheetGrabberSize
                let grabber = CGRect(x: cardRect.midX - size.width / 2, y: cardRect.minY + m.sheetGrabberTop, width: size.width, height: size.height)
                list.append(.fillRRect(grabber, cornerRadius: size.height / 2, environment._ink(m.sheetGrabberAlpha)))
            }
        }
        list.append(.restore)
        if fading < 1 { list.append(.endGroup) }
    }

    /// The panel and its arrow in one shape of glass, over what they blur.
    private func paintGlassDialog(_ rect: CGRect, radius: CGFloat, into list: inout DisplayList, context: PaintContext) {
        let m = metrics, dark = environment._isDark
        var shape = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        var bounds = rect
        if let arrow {
            let tip = CGPoint(x: min(max(context.origin.x + arrow.tip.x, rect.minX + radius + m.dialogArrowWidth / 2), rect.maxX - radius - m.dialogArrowWidth / 2), y: context.origin.y + arrow.tip.y)
            let h = m.dialogArrowHeight, w = m.dialogArrowWidth / 2, down = arrow.edge == .bottom ? CGFloat(1) : -1
            let base = tip.y - down * h
            // Points the way the panel's outline turns, so the two add up to one shape.
            shape.move(to: CGPoint(x: tip.x + down * w, y: base - down))
            shape.addLine(to: CGPoint(x: tip.x + down * w, y: base))
            shape.addLine(to: CGPoint(x: tip.x + down * 3, y: tip.y - down * 3))
            shape.addQuadCurve(to: CGPoint(x: tip.x - down * 3, y: tip.y - down * 3), control: CGPoint(x: tip.x, y: tip.y - down * 0.5))
            shape.addLine(to: CGPoint(x: tip.x - down * w, y: base))
            shape.addLine(to: CGPoint(x: tip.x - down * w, y: base - down))
            shape.closeSubpath()
            bounds = CGRect(x: rect.minX, y: min(rect.minY, tip.y), width: rect.width, height: max(rect.maxY, tip.y) - min(rect.minY, tip.y))
        }
        list.append(.backdropBlur(shape, bounds: bounds, radius: 14))
        list.append(.fillPath(shape, dark ? RGBA(red: 0.16, green: 0.17, blue: 0.18, alpha: 0.78) : RGBA(red: 0.985, green: 0.985, blue: 0.985, alpha: 0.78), eoFill: false))
        list.append(.strokePath(Path(roundedRect: rect, cornerRadius: radius, style: .continuous), style: StrokeStyle(lineWidth: 0.5), environment._ink(dark ? 0.2 : 0.12)))
    }

    /// The grabber shows when asked for, and by itself on a sheet that rests at several heights.
    package var showsGrabber: Bool {
        guard isCard, !options.fullScreen else { return false }
        switch options.dragIndicator {
        case .visible: return true
        case .hidden: return false
        case .automatic: return card.stops.count > 1
        }
    }

    /// Whether the card shows as glass now: floating, with no background of its own.
    package var isGlass: Bool {
        guard isCard, !options.fullScreen, options.background == nil, metrics.sheetScalesFloatingContent else { return false }
        return drawnGeometry.spread < 1
    }
    /// How opaque the grounds of the bars and lists in it are: none on the glass of a small sheet.
    package var groundOpacity: Double { isGlass ? Double(drawnGeometry.spread) : 1 }

    /// A cover at rest hides everything under it.
    package var coversWindow: Bool { isCard && options.fullScreen && !isInMotion && !card.isLeaving && card.hasAppeared }

    package func paintPresentation(into list: inout DisplayList, context: PaintContext) {
        if isHostedWindow { return }
        // The dim is always black; the panel, its shadow and border follow the appearance (unverified in dark).
        let black = { (alpha: Double) in self.environment._ink(alpha) }
        let m = metrics
        let iOS = environment.platformProfile.isIOS
        if isCard { paintCard(into: &list, context: context); return }
        if let presence = popPresence {
            // On its way in or out: it grows out of its source (an alert out of itself) and fades.
            card.isPaintingPop = true
            defer { card.isPaintingPop = false }
            let start = list.commands.count
            let tip = arrow?.tip ?? popSource
            let scale = runtime.hostReducesMotion ? 1 : kind == .alert ? 1.08 - 0.08 * presence : 0.3 + 0.7 * presence
            let centre = CGPoint(x: context.origin.x + tip.x, y: context.origin.y + tip.y)
            if kind == .alert { list.append(.fillRect(context.absoluteRect(CGRect(origin: .zero, size: runtime.layoutSize)), RGBA(red: 0, green: 0, blue: 0, alpha: m.presentationDimAlpha))) }
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: -centre.x, y: -centre.y).concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: centre.x, y: centre.y))))
            paintPresentation(into: &list, context: context)
            list.append(.restore)
            list.fade(from: start, by: min(1, max(0, presence * 1.6)))
            return
        }
        if isModal && !(kind == .dialog && m.dialogsArePopovers) && !options.fullScreen && !(card.isPaintingPop && kind == .alert) {
            list.append(.fillRect(context.absoluteRect(CGRect(origin: .zero, size: runtime.layoutSize)), RGBA(red: 0, green: 0, blue: 0, alpha: m.presentationDimAlpha)))
        }
        let rect = context.absoluteRect(panel)
        if kind == .sheet && options.fullScreen {
            // The cover's ground is the system background; its content paints over it.
            list.append(.fillRect(rect, environment._controlBackground))
        }
        if iOS && (kind == .alert || (kind == .dialog && m.dialogsArePopovers)) {
            // iOS: a glass card; the dialog with its arrow and a soft shadow around, no border.
            let dialog = kind == .dialog
            let fill = environment._isDark ? RGBA(r: 44, g: 46, b: 48) : dialog ? m.dialogGlassFill : (m.alertFill ?? m.presentationGlassFill)
            let radius = dialog ? m.dialogCornerRadius : m.alertCornerRadius
            for (spread, alpha) in [(3.0, 0.03), (8.0, 0.02), (16.0, 0.012), (28.0, 0.008)] {
                list.append(.fillRRect(rect.insetBy(dx: -spread, dy: -spread).offsetBy(dx: 0, dy: spread / 4), cornerRadius: radius + spread, RGBA(red: 0, green: 0, blue: 0, alpha: alpha)))
            }
            if dialog, m.dialogIsGlass {
                paintGlassDialog(rect, radius: radius, into: &list, context: context)
                if let target { target.paint(into: &list, context: context.child(at: target.presentedFrame)) }
                return
            }
            list.append(.fillRRect(rect, cornerRadius: radius, fill))
            if let arrow {
                let h = m.dialogArrowHeight, w = m.dialogArrowWidth / 2
                let tip = CGPoint(x: context.origin.x + arrow.tip.x, y: context.origin.y + arrow.tip.y)
                var path = Path()
                path.move(to: tip)
                if arrow.edge == .bottom {
                    path.addLine(to: CGPoint(x: tip.x - w, y: tip.y - h)); path.addLine(to: CGPoint(x: tip.x + w, y: tip.y - h))
                } else {
                    path.addLine(to: CGPoint(x: tip.x - w, y: tip.y + h)); path.addLine(to: CGPoint(x: tip.x + w, y: tip.y + h))
                }
                path.closeSubpath()
                list.append(.fillPath(path, fill))
            }
            if let target { target.paint(into: &list, context: context.child(at: target.presentedFrame)) }
            return
        }
        let radius = kind.isMenu ? PlatformMetrics.menuCornerRadius : kind.isWindow ? Self.windowCornerRadius : PlatformMetrics.presentationCornerRadius
        // A soft shadow ring, then the panel and its border.
        list.append(.fillRRect(rect.insetBy(dx: -2, dy: -2), cornerRadius: radius + 2, black(PlatformMetrics.presentationShadowAlpha)))
        list.append(.fillRRect(rect, cornerRadius: radius, environment._windowBackground))
        list.append(.strokePath(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius),
                                style: StrokeStyle(lineWidth: 1), black(PlatformMetrics.presentationBorderAlpha)))
        if let arrow {
            let h = PlatformMetrics.popoverArrowHeight, w = PlatformMetrics.popoverArrowWidth / 2
            let tip = CGPoint(x: context.origin.x + arrow.tip.x, y: context.origin.y + arrow.tip.y)
            var path = Path()
            path.move(to: tip)
            switch arrow.edge {
            case .top: path.addLine(to: CGPoint(x: tip.x - w, y: tip.y + h)); path.addLine(to: CGPoint(x: tip.x + w, y: tip.y + h))
            case .bottom: path.addLine(to: CGPoint(x: tip.x - w, y: tip.y - h)); path.addLine(to: CGPoint(x: tip.x + w, y: tip.y - h))
            case .leading: path.addLine(to: CGPoint(x: tip.x + h, y: tip.y - w)); path.addLine(to: CGPoint(x: tip.x + h, y: tip.y + w))
            case .trailing: path.addLine(to: CGPoint(x: tip.x - h, y: tip.y - w)); path.addLine(to: CGPoint(x: tip.x - h, y: tip.y + w))
            }
            path.closeSubpath()
            list.append(.fillPath(path, environment._windowBackground))
        }
        if case .window(let title, _) = kind {
            // The title bar: a hairline under it, the traffic lights, the title centred (a
            // hidden title bar keeps the lights over the content); a resizable window's grip.
            let bar = CGRect(x: panel.minX, y: panel.minY, width: panel.width, height: Self.windowTitleBarHeight)
            if !windowOptions.hidesTitleBar {
                let separator = context.absoluteRect(CGRect(x: bar.minX, y: bar.maxY - 0.5, width: bar.width, height: 0.5))
                list.append(.fillRect(separator, black(0.1)))
            }
            let lights: [RGBA] = [RGBA(r: 255, g: 95, b: 87), RGBA(r: 254, g: 188, b: 46), RGBA(r: 40, g: 200, b: 64)]
            for (i, color) in lights.enumerated() {
                let dot = CGRect(x: closeButtonFrame.minX + CGFloat(i) * 20, y: closeButtonFrame.minY, width: 12, height: 12)
                list.append(.fillPath(Path(ellipseIn: context.absoluteRect(dot)), color))
            }
            if windowOptions.resizable {
                let grip = context.absoluteRect(resizeGripFrame)
                var lines = Path()
                for offset in [4.0, 8.0] {
                    lines.move(to: CGPoint(x: grip.maxX - offset, y: grip.maxY - 3))
                    lines.addLine(to: CGPoint(x: grip.maxX - 3, y: grip.maxY - offset))
                }
                list.append(.strokePath(lines, style: StrokeStyle(lineWidth: 1), black(0.25)))
            }
            if let title, !title.isEmpty, !windowOptions.hidesTitleBar {
                let font = Font.system(size: 13, weight: .semibold).resolve(profile: environment.platformProfile)
                let layout = runtime.layoutText(title, font: font, width: nil)
                let x = bar.midX - layout.size.width / 2
                let y = bar.minY + (Self.windowTitleBarHeight - layout.size.height) / 2 + layout.firstBaseline
                let color = environment._ink(0.85)
                for line in layout.lines {
                    for fragment in line.fragments where !fragment.text.isEmpty {
                        list.append(.drawText(fragment.text, DisplayFont(font), origin: context.absoluteRect(CGRect(x: x + fragment.x, y: y, width: 0, height: 0)).origin, color))
                    }
                }
            }
        }
        if let highlightedIndex, kind.isMenu {
            let rows = interactiveNodes
            if highlightedIndex < rows.count {
                let row = context.absoluteRect(rows[highlightedIndex].frameInRoot).insetBy(dx: PlatformMetrics.menuHighlightInset, dy: 0)
                list.append(.fillRRect(row, cornerRadius: PlatformMetrics.menuHighlightCornerRadius, black(PlatformMetrics.menuHighlightAlpha)))
            }
        }
        if let toolbarBar { toolbarBar.paint(into: &list, context: context.child(at: toolbarBar.frame)) }
        if let target { target.paint(into: &list, context: context.child(at: target.presentedFrame)) }
    }

    // MARK: Keyboard

    /// Menus: Up/Down move the highlight over the rows (wrapping), Return or Space activates the
    /// highlighted row, Escape closes the menu.
    package func handleKey(_ press: KeyPress) -> Bool {
        guard kind.isMenu, press.modifiers.shortcutModifiers.isEmpty else { return false }
        let rows = interactiveNodes
        switch press.key {
        case .downArrow:
            guard !rows.isEmpty else { return true }
            highlightedIndex = highlightedIndex.map { ($0 + 1) % rows.count } ?? 0
        case .upArrow:
            guard !rows.isEmpty else { return true }
            highlightedIndex = highlightedIndex.map { ($0 + rows.count - 1) % rows.count } ?? rows.count - 1
        case .return, .space:
            guard let highlightedIndex, highlightedIndex < rows.count else { return false }
            let row = rows[highlightedIndex]
            row.pressBegan()
            row.pressEnded(inside: true)
        case .escape:
            dismiss()
        default:
            return false
        }
        runtime.setNeedsDisplay()
        return true
    }

    // MARK: Hit testing

    /// The interactive node under `point` (window coordinates), if inside the panel.
    package func interactiveNode(at point: CGPoint) -> (ViewNode & _Interactive)? {
        guard drawnPanel.contains(point), let target else { return nil }
        if showsGrabber {
            let handle = drawnPanel
            if CGRect(x: handle.midX - 50, y: handle.minY - 4, width: 100, height: 22).contains(point) { return grabber }
        }
        let point = layoutPoint(point)
        if kind.isWindow, closeButtonFrame.insetBy(dx: -4, dy: -4).contains(point) { return closeButton }
        if kind.isWindow, windowOptions.resizable, resizeGripFrame.contains(point) { windowHandle.mode = .resize; return windowHandle }
        if kind.isWindow, dragBarFrame.contains(point) { windowHandle.mode = .move; return windowHandle }
        if let toolbarBar, let hit = toolbarBar.interactiveNode(at: point) { return hit }
        let local = CGPoint(x: point.x - target.frame.minX, y: point.y - target.frame.minY)
        guard target.contains(local) else { return nil }
        return target.hitTest(local, where: { $0.isInteractiveNode }) as? (ViewNode & _Interactive)
    }

    /// The sheet's grabber, and what is outside a sheet or a dialog.
    private lazy var grabber = PresentationOutsideNode(presentation: self, action: .grabber)
    package private(set) lazy var outside = PresentationOutsideNode(presentation: self, action: .dismiss)

    /// The traffic-light close control of a secondary window.
    private lazy var closeButton: WindowCloseButton = WindowCloseButton(presentation: self)
    /// The title bar (moves the window) and the corner grip (resizes it).
    private lazy var windowHandle: WindowHandle = WindowHandle(presentation: self)

    /// The pointer style over a window's grip or bar (`Runtime.updateHover`).
    package func pointerStyle(at point: CGPoint) -> PointerStyle? {
        guard kind.isWindow, panel.contains(point) else { return nil }
        if windowOptions.resizable, resizeGripFrame.contains(point) { return .frameResize(position: .bottomTrailing) }
        return nil
    }

    package var interactiveNodes: [ViewNode & _Interactive] {
        (toolbarBar?.interactiveNodes ?? []) + (target?.collectNodes(where: { $0.isInteractiveNode }) ?? []).compactMap { $0 as? (ViewNode & _Interactive) }
    }

    override package var structuralChildren: [ViewNode] { [content] }
    override package var layoutChildren: [ViewNode] { [] }
    /// The content's layout nodes, where the semantics walk starts (it follows painted children,
    /// which only layout nodes have); the toolbar's before them.
    package var semanticsRoots: [ViewNode] { (toolbarBar?.layoutChildren ?? []) + content.layoutChildren }
    override package var nodeDescription: String { "Presentation(\(kind))" }

    override package func unmount() {
        stopMoving()
        toolbarBar?.unmount()
        toolbarBar = nil
        content.unmount()
        super.unmount()
    }

    /// The card is off the screen: the presentation goes for good.
    package func finishLeaving() {
        runtime.leavingPresentations.removeAll { $0 === self }
        unmount()
        runtime.requestRepaint()
        let action = onGone
        onGone = nil
        action?()
    }
}

extension Runtime {
    /// Presents `view` in a panel of `kind` over the window.
    @discardableResult
    package func present(kind: _PresentationKind, view: AnyView, environment: EnvironmentValues, anchor: ViewNode?, at point: CGPoint? = nil, fullScreen: Bool = false,
                         onDismissRequested: @escaping @MainActor () -> Void) -> PresentationNode {
        let node = PresentationNode(runtime: self, kind: kind, view: view, environment: environment, anchor: anchor, anchorPoint: point, fullScreen: fullScreen,
                                    onDismissRequested: onDismissRequested)
        node.focusToRestore = focusedIdentifier.map { ($0, focusVisible) }
        presentations.append(node)
        semanticsCacheLayout = .max
        requestLayout()
        return node
    }

    /// Takes the presentation away: an iOS card slides off first (it no longer takes touches),
    /// everything else goes at once. `onGone` runs when nothing of it shows any more.
    package func remove(presentation node: PresentationNode) {
        guard let index = presentations.firstIndex(where: { $0 === node }) else { return }
        // What it presented goes with it.
        for child in presentations[(index + 1)...].reversed() where child.anchor.map({ $0.isInside(node) }) ?? false {
            remove(presentation: child)
            child.onDismissRequested()
        }
        presentations.removeAll { $0 === node }
        semanticsCacheLayout = .max
        let leaves = node.beginLeaving()
        if leaves { leavingPresentations.append(node) } else { node.unmount() }
        // Focus goes back to the element that had it before the presentation, when focus was
        // inside the presentation (its element is gone now) or nowhere.
        if let restore = node.focusToRestore, focusedIdentifier.flatMap({ interactiveNode(semanticsIdentifier: $0) }) == nil,
           interactiveNode(semanticsIdentifier: restore.identifier) != nil {
            focus(semanticsIdentifier: restore.identifier, keyboard: restore.keyboard)
        }
        if leaves {
            requestRepaint()
        } else {
            requestLayout()
            let action = node.onGone
            node.onGone = nil
            action?()
        }
    }

    /// Dismisses the topmost presentation, if any (hosts call this for Escape). Returns whether one was.
    @discardableResult
    public func dismissTopmostPresentation() -> Bool {
        guard let top = presentations.last else { return false }
        // `interactiveDismissDisabled` keeps it (Escape is consumed).
        if !top.options.interactiveDismissDisabled { top.dismiss() }
        return true
    }

    /// Whether anything is presented over the window.
    public var hasPresentations: Bool { !presentations.isEmpty }

    package func layoutPresentations(in size: CGSize) {
        for presentation in presentations { presentation.layout(in: size) }
        for presentation in leavingPresentations { presentation.layout(in: size) }
    }

    /// Asks for a frame that lays out the presentations alone (a sheet's card changed height).
    package func requestPresentationLayout() {
        presentationsNeedLayout = true
        requestLayout(invalidatingSizes: false)
    }

    /// The presentation whose content `node` is in, if any.
    package func presentation(containing node: ViewNode) -> PresentationNode? {
        guard !presentations.isEmpty || !leavingPresentations.isEmpty else { return nil }
        var current: ViewNode? = node
        while let candidate = current {
            if let presentation = candidate as? PresentationNode { return presentation }
            current = candidate.parent
        }
        return nil
    }

    /// `node`'s frame where the window shows it: its laid-out one, moved with the card it is in.
    package func windowFrame(of node: ViewNode) -> CGRect {
        let frame = node.frameInRoot
        return presentation(containing: node)?.windowRect(frame) ?? frame
    }

    /// The cover at rest that hides the window, if any: nothing under it is painted.
    package var coveringPresentation: PresentationNode? { presentations.last(where: \.coversWindow) }

    package func paintPresentations(into list: inout DisplayList, context: PaintContext) {
        var shown = leavingPresentations.isEmpty ? presentations : (presentations + leavingPresentations).sorted { $0.order < $1.order }
        if let cover = coveringPresentation { shown.removeAll { $0.order < cover.order } }
        for presentation in shown { presentation.paintPresentation(into: &list, context: context) }
    }

    /// The interactive node a press at `point` reaches through the presentations: a hit in the
    /// topmost panel, nothing under a modal panel, and a press outside a popover or menu
    /// dismisses it (and is consumed). Returns `nil` with `handled` when the main tree must not
    /// be searched.
    package func presentationHit(at point: CGPoint) -> (node: (ViewNode & _Interactive)?, handled: Bool) {
        for presentation in presentations.reversed() {
            if let hit = presentation.interactiveNode(at: point) {
                if presentation.kind.isWindow, presentations.last !== presentation {
                    presentations.removeAll { $0 === presentation }
                    presentations.append(presentation)
                    setNeedsDisplay()
                }
                return (hit, true)
            }
            if presentation.drawnPanel.contains(point) { return (nil, true) }
            // iOS: a tap beside a sheet or a dialog dismisses it.
            if presentation.isModal {
                let dismissible = presentation.environment.platformProfile.isIOS && !presentation.options.fullScreen && (presentation.kind == .sheet || presentation.kind == .dialog)
                return (dismissible ? presentation.outside : nil, true)
            }
            if presentation.isCard { continue }
            // A press beside a window leaves it open and goes on to what is under it.
            if presentation.kind.isWindow { continue }
            // `interactiveDismissDisabled`: the press is consumed, the presentation stays.
            if presentation.options.interactiveDismissDisabled { return (nil, true) }
            presentation.dismiss()
            // A press outside a submenu closes it and goes on to its parent menu.
            if presentation.kind == .submenu { continue }
            return (nil, true)
        }
        return (nil, false)
    }
}

/// Presents while its `presented` flag is true; dismisses when it turns false or the node leaves.
@MainActor
package final class PresentationSyncNode<Content: View>: UnaryLayoutModifierNode<Content, _PresentationSync> {
    private var presented: PresentationNode?

    override package init(_ context: _NodeContext<ModifiedContent<Content, _PresentationSync>>) {
        super.init(context)
        sync()
    }

    override package func update(view: ModifiedContent<Content, _PresentationSync>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        sync()
    }

    /// `onDismiss`, run once the presentation is gone.
    private var afterwards: (@MainActor () -> Void)? {
        guard let dismiss = modifier.onDismiss else { return nil }
        return { dismiss.run() }
    }

    private func sync() {
        if modifier.presented {
            if let presented, presented.isMounted, !presented.card.isLeaving {
                presented.update(view: modifier.content.make())
                presented.onGone = afterwards
            } else {
                let binding = modifier.binding
                presented = runtime.present(kind: modifier.kind, view: modifier.content.make(), environment: environment, anchor: self, fullScreen: modifier.fullScreen) {
                    binding.wrappedValue = false
                }
                presented?.onGone = afterwards
            }
        } else if let presented {
            self.presented = nil
            if presented.isMounted, !presented.card.isLeaving { runtime.remove(presentation: presented) }
        }
    }

    override package func unmount() {
        if let presented, presented.isMounted, !presented.card.isLeaving {
            presented.onGone = nil
            runtime.remove(presentation: presented)
        }
        presented = nil
        super.unmount()
    }
}

/// `presentationDetents` / `presentationDragIndicator`: transparent to layout; tells the
/// presentation above it (the nearest `PresentationNode` ancestor) the sheet's options.
@MainActor
package final class PresentationOptionsNode<Content: View>: UnaryLayoutModifierNode<Content, _PresentationOptionsModifier> {
    override package init(_ context: _NodeContext<ModifiedContent<Content, _PresentationOptionsModifier>>) {
        super.init(context)
        tell()
    }

    override package func update(view: ModifiedContent<Content, _PresentationOptionsModifier>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        tell()
    }

    private func tell() {
        var current = parent
        while let node = current {
            if let presentation = node as? PresentationNode {
                if let detents = modifier.detents { presentation.options.detents = detents }
                if let indicator = modifier.dragIndicator { presentation.options.dragIndicator = indicator }
                if let disabled = modifier.interactiveDismissDisabled { presentation.options.interactiveDismissDisabled = disabled }
                if let selected = modifier.selected {
                    let moved = presentation.options.selectedDetent != selected && presentation.card.hasAppeared && presentation.card.detent != selected
                    presentation.options.selectedDetent = selected
                    presentation.options.selectDetent = modifier.select
                    if moved { runtime.requestPresentationLayout() }
                }
                if let interaction = modifier.backgroundInteraction { presentation.options.backgroundInteraction = interaction.kind }
                if let content = modifier.contentInteraction { presentation.options.contentScrollsFirst = content == .scrolls }
                if let radius = modifier.cornerRadius { presentation.options.cornerRadius = radius }
                if let background = modifier.background { presentation.options.background = background }
                return
            }
            current = node.parent
        }
    }
}

/// A secondary window's title bar and corner grip: dragging the bar moves the window, dragging
/// the grip resizes it (the content lays out again at the new size); both clamp to the host.
@MainActor
package final class WindowHandle: ViewNode, _Interactive {
    package enum Mode { case move, resize }
    private weak var owner: PresentationNode?
    package var mode = Mode.move
    private var start: (point: CGPoint, origin: CGPoint, size: CGSize)?

    package init(presentation: PresentationNode) {
        self.owner = presentation
        super.init(parent: presentation.runtime.root, runtime: presentation.runtime, environment: presentation.environment)
    }

    /// The handle covers the whole panel, so press points are panel-relative.
    override package var frame: CGRect {
        get { owner?.panel ?? .zero }
        set {}
    }

    package func pressBegan() {}
    package func pressBegan(at point: CGPoint) {
        guard let owner else { return }
        start = (point, owner.panel.origin, CGSize(width: owner.panel.width, height: owner.panel.height - owner.titleBarHeight))
        if mode == .resize { runtime.interactiveResizeChanged(in: owner, true) }
    }

    package func pressMoved(to point: CGPoint) {
        guard let owner, let start else { return }
        let dx = point.x - start.point.x, dy = point.y - start.point.y
        switch mode {
        case .move: owner.windowOrigin = CGPoint(x: start.origin.x + dx, y: start.origin.y + dy)
        case .resize: owner.windowSize = CGSize(width: max(120, start.size.width + dx), height: max(60, start.size.height + dy))
        }
        runtime.requestLayout(invalidatingSizes: mode == .resize)
    }

    package func pressEnded(inside: Bool) {
        if start != nil, mode == .resize, let owner { runtime.interactiveResizeChanged(in: owner, false) }
        start = nil
    }
    package var semantics: SemanticsNode {
        SemanticsNode(role: .group, label: "", frame: owner?.dragBarFrame ?? .zero, identifier: ObjectIdentifier(self).hashValue)
    }
    override package var nodeDescription: String { "WindowHandle" }
}

/// The close control in a secondary window's title bar.
@MainActor
package final class WindowCloseButton: ViewNode, _Interactive {
    private weak var owner: PresentationNode?

    package init(presentation: PresentationNode) {
        self.owner = presentation
        super.init(parent: presentation, runtime: presentation.runtime, environment: presentation.environment)
    }

    package func pressBegan() {}
    package func pressEnded(inside: Bool) { if inside { owner?.dismiss() } }
    package var semantics: SemanticsNode {
        SemanticsNode(role: .button, label: _SystemStrings.close(environment.locale), frame: owner?.closeButtonFrame ?? .zero, identifier: ObjectIdentifier(self).hashValue)
    }
    override package var nodeDescription: String { "WindowClose" }
}
