// NavigationSplitView (Docs/elements/NavigationSplitView.md): the macOS sidebar (a rounded
// panel inset 8 pt), an optional content column, and the detail area; column widths and
// visibility.

/// A view that presents views in two or three columns, where selections in leading columns
/// control presentations in subsequent columns.
public struct NavigationSplitView<Sidebar: View, Content: View, Detail: View>: View {
    package let sidebar: Sidebar
    package let content: Content?
    package let detail: Detail
    package let visibility: Binding<NavigationSplitViewVisibility>?
    @State private var localVisibility = NavigationSplitViewVisibility.automatic

    /// Creates a two-column navigation split view.
    public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.sidebar = sidebar()
        self.content = nil
        self.detail = detail()
        self.visibility = nil
    }

    /// Creates a three-column navigation split view.
    public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.sidebar = sidebar()
        self.content = content()
        self.detail = detail()
        self.visibility = nil
    }

    /// Creates a two-column navigation split view that enables programmatic control of the
    /// sidebar's visibility.
    public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar,
                @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.sidebar = sidebar()
        self.content = nil
        self.detail = detail()
        self.visibility = columnVisibility
    }

    /// Creates a three-column navigation split view that enables programmatic control of
    /// leading columns' visibility.
    public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar,
                @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.sidebar = sidebar()
        self.content = content()
        self.detail = detail()
        self.visibility = columnVisibility
    }

    /// The preferred compact column is a compact-width (iOS) concern: accepted, without effect.
    public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(sidebar: sidebar, detail: detail)
        compactColumn = preferredCompactColumn
    }

    public init(preferredCompactColumn: Binding<NavigationSplitViewColumn>, @ViewBuilder sidebar: () -> Sidebar,
                @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(sidebar: sidebar, content: content, detail: detail)
        compactColumn = preferredCompactColumn
    }

    public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>,
                @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView {
        self.init(columnVisibility: columnVisibility, sidebar: sidebar, detail: detail)
        compactColumn = preferredCompactColumn
    }

    public init(columnVisibility: Binding<NavigationSplitViewVisibility>, preferredCompactColumn: Binding<NavigationSplitViewColumn>,
                @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        self.init(columnVisibility: columnVisibility, sidebar: sidebar, content: content, detail: detail)
        compactColumn = preferredCompactColumn
    }

    /// The column a compact width shows (`preferredCompactColumn`), the view's own when unbound.
    package var compactColumn: Binding<NavigationSplitViewColumn>?
    @State private var localCompactColumn = NavigationSplitViewColumn.sidebar

    @Environment(\._navigationSplitViewStyle) private var style
    /// Set on the copy a custom style's configuration carries, so it draws the split view
    /// itself instead of asking the style again.
    nonisolated(unsafe) package var _fromStyleConfiguration = false

    public var body: some View {
        if !_fromStyleConfiguration, let style, !style._isSystemStyle {
            _styledBody(style)
        } else {
            _splitBody
        }
    }

    /// The split view drawn through an app's style, which gets the standard split view as its
    /// content.
    private func _styledBody(_ style: some NavigationSplitViewStyle) -> AnyView {
        var split = self
        split._fromStyleConfiguration = true
        return AnyView(style.makeBody(configuration: NavigationSplitViewStyleConfiguration(content: AnyView(split))))
    }

    @ViewBuilder private var _splitBody: some View {
        let binding = visibility ?? $localVisibility
        // Read the visibility inside the body so observation tracks the model it comes from.
        let value = binding.wrappedValue
        let compact = compactColumn ?? $localCompactColumn
        _NavigationSplitViewHost(sidebar: AnyView(sidebar), content: content.map { AnyView($0) }, detail: AnyView(detail),
                                 visibility: value, binding: _SplitVisibilityBinding(binding),
                                 compactColumn: compact.wrappedValue, compactBinding: _SplitCompactBinding(compact))
    }
}

/// The visibility of the leading columns in a navigation split view.
public struct NavigationSplitViewVisibility: Equatable, Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, all, doubleColumn, detailOnly }
    package let kind: Kind

    /// Show all the columns of a three-column navigation split view.
    public static let all = NavigationSplitViewVisibility(kind: .all)
    /// Show the content column and detail area of a three-column navigation split view, or the
    /// sidebar column and detail area of a two-column navigation split view.
    public static let doubleColumn = NavigationSplitViewVisibility(kind: .doubleColumn)
    /// Hide the leading two columns of a three-column navigation split view, or the leading
    /// column of a two-column navigation split view.
    public static let detailOnly = NavigationSplitViewVisibility(kind: .detailOnly)
    /// Use the default leading column visibility for the current device (all columns here).
    public static let automatic = NavigationSplitViewVisibility(kind: .automatic)
}

extension NavigationSplitViewVisibility: Codable {
    private static let names: [(Kind, String)] = [(.automatic, "automatic"), (.all, "all"), (.doubleColumn, "doubleColumn"), (.detailOnly, "detailOnly")]

    /// Encodes the visibility by its name (`"all"`), so a scene can keep it in `SceneStorage`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Self.names.first { $0.0 == kind }?.1 ?? "automatic")
    }

    public init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let kind = Self.names.first(where: { $0.1 == name })?.0 else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown visibility \(name)"))
        }
        self.init(kind: kind)
    }
}

/// A view that represents a column in a navigation split view.
public struct NavigationSplitViewColumn: Equatable, Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case sidebar, content, detail }
    package let kind: Kind

    public static let sidebar = NavigationSplitViewColumn(kind: .sidebar)
    public static let content = NavigationSplitViewColumn(kind: .content)
    public static let detail = NavigationSplitViewColumn(kind: .detail)
}

/// Type-erased access to the visibility binding (a class so field reflection ignores it).
@MainActor
package final class _SplitVisibilityBinding {
    package let get: () -> NavigationSplitViewVisibility
    package let set: (NavigationSplitViewVisibility) -> Void

    package init(_ binding: Binding<NavigationSplitViewVisibility>) {
        get = { binding.wrappedValue }
        set = { binding.wrappedValue = $0 }
    }
}

/// Type-erased access to the compact column binding.
@MainActor
package final class _SplitCompactBinding {
    package let get: () -> NavigationSplitViewColumn
    package let set: (NavigationSplitViewColumn) -> Void

    package init(_ binding: Binding<NavigationSplitViewColumn>) {
        get = { binding.wrappedValue }
        set = { binding.wrappedValue = $0 }
    }
}

/// The primitive a `NavigationSplitView` resolves to (`NavigationSplitViewNode`).
public struct _NavigationSplitViewHost: View {
    package let sidebar: AnyView
    package let content: AnyView?
    package let detail: AnyView
    package let visibility: NavigationSplitViewVisibility
    package let binding: _SplitVisibilityBinding
    package let compactColumn: NavigationSplitViewColumn
    package let compactBinding: _SplitCompactBinding

    package init(sidebar: AnyView, content: AnyView?, detail: AnyView, visibility: NavigationSplitViewVisibility, binding: _SplitVisibilityBinding,
                 compactColumn: NavigationSplitViewColumn, compactBinding: _SplitCompactBinding) {
        self.sidebar = sidebar
        self.content = content
        self.detail = detail
        self.visibility = visibility
        self.binding = binding
        self.compactColumn = compactColumn
        self.compactBinding = compactBinding
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<_NavigationSplitViewHost>) -> TypedNode<_NavigationSplitViewHost> {
        NavigationSplitViewNode(context)
    }
}

// MARK: - Column widths

/// A column's width: fixed, or an ideal clamped to a range.
package struct _SplitColumnWidth: Equatable {
    package var min: CGFloat?
    package var ideal: CGFloat?
    package var max: CGFloat?

    /// The width the column takes given the platform default: the default clamped to the
    /// range (macOS 27, `splitview/columns` and `three`: a `min: 100, ideal: 120, max: 200`
    /// sidebar is the 144 default, a `min: 120, ideal: 160, max: 220` content column the 200
    /// default; a fixed width is the three together). 26.2 took the ideal.
    package func resolved(default fallback: CGFloat) -> CGFloat { clamped(fallback) }

    /// `width` within the range.
    package func clamped(_ width: CGFloat) -> CGFloat {
        var width = width
        if let min { width = Swift.max(width, min) }
        if let max { width = Swift.min(width, max) }
        return width
    }
}

/// A `navigationSplitViewColumnWidth` modifier: transparent for layout, read by the enclosing
/// split view.
public struct _NavigationSplitViewColumnWidthModifier {
    package let width: _SplitColumnWidth
    package init(width: _SplitColumnWidth) { self.width = width }
}

extension _NavigationSplitViewColumnWidthModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        SplitColumnWidthNode(context)
    }
}

extension View {
    /// Sets a fixed, preferred width for the column containing this view.
    nonisolated public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View {
        modifier(_NavigationSplitViewColumnWidthModifier(width: _SplitColumnWidth(min: width, ideal: width, max: width)))
    }

    /// Sets a flexible, preferred width for the column containing this view.
    nonisolated public func navigationSplitViewColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View {
        modifier(_NavigationSplitViewColumnWidthModifier(width: _SplitColumnWidth(min: min, ideal: ideal, max: max)))
    }
}

// MARK: - Styles

/// A type that specifies the appearance and interaction of navigation split views within a
/// view hierarchy.
@MainActor @preconcurrency
public protocol NavigationSplitViewStyle {
    /// A view that represents the body of a navigation split view.
    associatedtype Body: View
    /// The properties of a navigation split view instance.
    typealias Configuration = NavigationSplitViewStyleConfiguration
    /// Creates a view that represents the body of a navigation split view.
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
    /// Whether this is one of the system styles, which the split view draws itself.
    var _isSystemStyle: Bool { get }
}

extension NavigationSplitViewStyle {
    public var _isSystemStyle: Bool { false }
}

/// The properties of a navigation split view instance: the standard split view, which a style
/// places in its body.
public struct NavigationSplitViewStyleConfiguration {
    package let content: AnyView
    package init(content: AnyView) { self.content = content }
}

/// The standard split view a system style draws (every system style is the macOS look here).
public struct _SystemNavigationSplitViewStyleBody: View {
    let configuration: NavigationSplitViewStyleConfiguration
    public var body: some View { configuration.content }
}

/// A navigation split style that resolves its appearance automatically based on the current
/// context.
public struct AutomaticNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemNavigationSplitViewStyleBody
    public func makeBody(configuration: NavigationSplitViewStyleConfiguration) -> Body { Body(configuration: configuration) }
}

/// A navigation split style that reduces the size of the detail content to make room when
/// showing the leading column or columns.
public struct BalancedNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemNavigationSplitViewStyleBody
    public func makeBody(configuration: NavigationSplitViewStyleConfiguration) -> Body { Body(configuration: configuration) }
}

/// A navigation split style that attempts to maintain the size of the detail content when
/// hiding or showing the leading columns.
public struct ProminentDetailNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemNavigationSplitViewStyleBody
    public func makeBody(configuration: NavigationSplitViewStyleConfiguration) -> Body { Body(configuration: configuration) }
}

extension NavigationSplitViewStyle where Self == AutomaticNavigationSplitViewStyle {
    public static var automatic: AutomaticNavigationSplitViewStyle { AutomaticNavigationSplitViewStyle() }
}
extension NavigationSplitViewStyle where Self == BalancedNavigationSplitViewStyle {
    public static var balanced: BalancedNavigationSplitViewStyle { BalancedNavigationSplitViewStyle() }
}
extension NavigationSplitViewStyle where Self == ProminentDetailNavigationSplitViewStyle {
    public static var prominentDetail: ProminentDetailNavigationSplitViewStyle { ProminentDetailNavigationSplitViewStyle() }
}

extension View {
    /// Sets the style for navigation split views within this view. The system styles all draw
    /// the macOS look here; an app's style draws its body around the standard split view.
    nonisolated public func navigationSplitViewStyle<S: NavigationSplitViewStyle>(_ style: S) -> some View {
        environment(\._navigationSplitViewStyle, style)
    }
}

// MARK: - Environment

package struct NavigationSplitViewStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: (any NavigationSplitViewStyle)? = nil
}

package struct SidebarColumnKey: EnvironmentKey {
    package static let defaultValue = false
}

extension EnvironmentValues {
    /// The split view style `navigationSplitViewStyle(_:)` set, if any.
    package var _navigationSplitViewStyle: (any NavigationSplitViewStyle)? {
        get { self[NavigationSplitViewStyleKey.self] }
        set { self[NavigationSplitViewStyleKey.self] = newValue }
    }

    /// Whether the view is in a split view's sidebar column (lists default to the sidebar
    /// style, transparent over the panel).
    package var _inSidebarColumn: Bool {
        get { self[SidebarColumnKey.self] }
        set { self[SidebarColumnKey.self] = newValue }
    }
}
