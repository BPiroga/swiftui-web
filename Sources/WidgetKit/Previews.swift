// WidgetKit's previews (Docs/support.json, "WidgetKit"): a `PreviewProvider` for a widget's view
// names the size it previews, `.previewContext(WidgetPreviewContext(family:))`, and the
// `#Preview(_:as:widget:timeline:)` macros preview the widget itself, with the entries a timeline
// builder lists or a provider's placeholder, optionally set up with an app intent. The gallery
// draws the widget's view for each entry at the family's size, one under another.
import SwiftUI
import AppIntents
import ActivityKit

/// The widget size a preview shows a widget's view at.
public struct WidgetPreviewContext: PreviewContext, Sendable {
    public let family: WidgetFamily

    public init(family: WidgetFamily) { self.family = family }

    /// A value the preview runs with: each key's default here.
    public subscript<Key: PreviewContextKey>(key: Key.Type) -> Key.Value { Key.defaultValue }
}

// MARK: - The preview macros

/// Previews a widget at a size, with the entries its timeline lists.
@freestanding(declaration)
public macro Preview<W: Widget, Entry: TimelineEntry>(
    _ name: String? = nil, as family: WidgetFamily, widget: @escaping @MainActor () -> W,
    @PreviewTimelineBuilder<Entry> timeline: @escaping @MainActor () async -> [Entry]
) = #externalMacro(module: "SwiftUIWebMacros", type: "WidgetPreviewMacro")

/// Previews a widget at a size, with the entries a timeline provider gives.
@freestanding(declaration)
public macro Preview<W: Widget, Provider: TimelineProvider>(
    _ name: String? = nil, as family: WidgetFamily, widget: @escaping @MainActor () -> W,
    timelineProvider: @escaping @MainActor () -> Provider
) = #externalMacro(module: "SwiftUIWebMacros", type: "WidgetPreviewMacro")

/// Previews a widget set up with an app intent, with the entries its timeline lists.
@freestanding(declaration)
public macro Preview<W: Widget, Intent: WidgetConfigurationIntent, Entry: TimelineEntry>(
    _ name: String? = nil, as family: WidgetFamily, using intent: Intent, widget: @escaping @MainActor () -> W,
    @PreviewTimelineBuilder<Entry> timeline: @escaping @MainActor () async -> [Entry]
) = #externalMacro(module: "SwiftUIWebMacros", type: "WidgetPreviewMacro")

/// Previews a widget set up with an app intent, with the entries its provider gives.
@freestanding(declaration)
public macro Preview<W: Widget, Provider: AppIntentTimelineProvider>(
    _ name: String? = nil, as family: WidgetFamily, using intent: Provider.Intent, widget: @escaping @MainActor () -> W,
    timelineProvider: @escaping @MainActor () -> Provider
) = #externalMacro(module: "SwiftUIWebMacros", type: "WidgetPreviewMacro")

/// Previews a Live Activity's view of one kind (its Lock Screen view, or a presentation of its
/// Dynamic Island) for attributes, with each state its builder lists.
@freestanding(declaration)
public macro Preview<Attributes: ActivityAttributes, W: Widget>(
    _ name: String? = nil, as viewKind: ActivityPreviewViewKind, using attributes: Attributes, widget: @escaping @MainActor () -> W,
    @PreviewActivityBuilder<Attributes.ContentState> contentStates: @escaping @MainActor () async -> [Attributes.ContentState]
) = #externalMacro(module: "SwiftUIWebMacros", type: "WidgetPreviewMacro")

/// Builds a Live Activity preview's states: each state it lists, and arrays of them, in order.
@resultBuilder
public struct PreviewActivityBuilder<State> {
    public static func buildExpression(_ state: State) -> [State] { [state] }
    public static func buildExpression(_ states: [State]) -> [State] { states }
    public static func buildBlock(_ components: [State]...) -> [State] { components.flatMap { $0 } }
    public static func buildPartialBlock(first: [State]) -> [State] { first }
    public static func buildPartialBlock(accumulated: [State], next: [State]) -> [State] { accumulated + next }
    public static func buildOptional(_ component: [State]?) -> [State] { component ?? [] }
    public static func buildEither(first component: [State]) -> [State] { component }
    public static func buildEither(second component: [State]) -> [State] { component }
    public static func buildArray(_ components: [[State]]) -> [State] { components.flatMap { $0 } }
    public static func buildLimitedAvailability(_ component: [State]) -> [State] { component }
}

/// Builds a preview's timeline: each entry it lists, and arrays of them, in order.
@resultBuilder
public struct PreviewTimelineBuilder<Entry: TimelineEntry> {
    public static func buildExpression(_ entry: Entry) -> [Entry] { [entry] }
    public static func buildExpression(_ entries: [Entry]) -> [Entry] { entries }
    public static func buildBlock(_ components: [Entry]...) -> [Entry] { components.flatMap { $0 } }
    public static func buildPartialBlock(first: [Entry]) -> [Entry] { first }
    public static func buildPartialBlock(accumulated: [Entry], next: [Entry]) -> [Entry] { accumulated + next }
    public static func buildOptional(_ component: [Entry]?) -> [Entry] { component ?? [] }
    public static func buildEither(first component: [Entry]) -> [Entry] { component }
    public static func buildEither(second component: [Entry]) -> [Entry] { component }
    public static func buildArray(_ components: [[Entry]]) -> [Entry] { components.flatMap { $0 } }
    public static func buildLimitedAvailability(_ component: [Entry]) -> [Entry] { component }
}

// MARK: - What the macros expand to

/// A configuration that draws a view for an entry of its provider's kind.
public protocol _EntryViewConfiguration {
    @MainActor func _entryView(for entry: any TimelineEntry) -> AnyView?
}

extension StaticConfiguration: _EntryViewConfiguration {
    @MainActor public func _entryView(for entry: any TimelineEntry) -> AnyView? { _view(for: entry).map { AnyView($0) } }
}

extension IntentConfiguration: _EntryViewConfiguration {
    @MainActor public func _entryView(for entry: any TimelineEntry) -> AnyView? { _view(for: entry).map { AnyView($0) } }
}

extension AppIntentConfiguration: _EntryViewConfiguration {
    @MainActor public func _entryView(for entry: any TimelineEntry) -> AnyView? { _view(for: entry).map { AnyView($0) } }
}

extension _ConditionalWidgetConfiguration: _EntryViewConfiguration {
    @MainActor public func _entryView(for entry: any TimelineEntry) -> AnyView? {
        switch content {
        case .first(let first): (first as? any _EntryViewConfiguration)?._entryView(for: entry)
        case .second(let second): (second as? any _EntryViewConfiguration)?._entryView(for: entry)
        }
    }
}

/// A widget preview's content: the widget's view for each entry, at the family's size, in the
/// family's environment.
public struct _WidgetPreview: View {
    let family: WidgetFamily
    let configuration: @MainActor @Sendable () -> any WidgetConfiguration
    let load: @MainActor @Sendable () async -> [any TimelineEntry]
    @State private var entries: [any TimelineEntry]?
    /// A Live Activity preview's views, made when it appears; nil for a widget's preview.
    var activity: _ActivityPreviewContent? = nil
    @State private var activityViews: [AnyView]?

    public init<W: Widget, Entry: TimelineEntry>(family: WidgetFamily, widget: @escaping @MainActor @Sendable () -> W,
                                                 @PreviewTimelineBuilder<Entry> timeline: @escaping @MainActor @Sendable () async -> [Entry]) {
        self.family = family
        configuration = { widget().body }
        load = { await timeline() }
    }

    public init<W: Widget, Provider: TimelineProvider>(family: WidgetFamily, widget: @escaping @MainActor @Sendable () -> W,
                                                       timelineProvider: @escaping @MainActor @Sendable () -> Provider) {
        self.family = family
        configuration = { widget().body }
        let context = TimelineProviderContext(family: family)
        load = { [timelineProvider().placeholder(in: context)] }
    }

    public init<W: Widget, Intent: WidgetConfigurationIntent, Entry: TimelineEntry>(
        family: WidgetFamily, intent: Intent, widget: @escaping @MainActor @Sendable () -> W,
        @PreviewTimelineBuilder<Entry> timeline: @escaping @MainActor @Sendable () async -> [Entry]
    ) {
        self.init(family: family, widget: widget, timeline: timeline)
    }

    /// The provider's timeline for the intent, so previews of one widget with different
    /// intents show each intent's entries (its snapshot when the timeline is empty).
    /// `Provider` comes first among the generic parameters: Swift 6.4's isolated-conformance check
    /// skips the conformance a protocol requirement is called through only when the conforming
    /// type is the first generic parameter, and warns otherwise (an error under this package's
    /// warnings-as-errors), though that conformance never leaves the call.
    public init<Provider: AppIntentTimelineProvider, W: Widget>(family: WidgetFamily, intent: Provider.Intent, widget: @escaping @MainActor @Sendable () -> W,
                                                                timelineProvider: @escaping @MainActor @Sendable () -> Provider) {
        self.family = family
        configuration = { widget().body }
        let context = TimelineProviderContext(family: family)
        load = {
            let entries: [any TimelineEntry] = await timelineProvider().timeline(for: intent, in: context).entries
            if !entries.isEmpty { return entries }
            return [await timelineProvider().snapshot(for: intent, in: context)]
        }
    }

    /// A Live Activity's view of one kind for each state the builder lists.
    public init<W: Widget, Attributes: ActivityAttributes>(
        family viewKind: ActivityPreviewViewKind, intent attributes: Attributes, widget: @escaping @MainActor @Sendable () -> W,
        @PreviewActivityBuilder<Attributes.ContentState> contentStates: @escaping @MainActor () async -> [Attributes.ContentState]
    ) {
        family = .systemMedium
        configuration = { widget().body }
        load = { [] }
        activity = _ActivityPreviewContent(load: {
            let configuration = widget().body as? any _ActivityPreviewConfiguration
            return await contentStates().map {
                configuration?._previewView(attributes: attributes, state: $0, isStale: false, kind: viewKind) ?? AnyView(Color.clear)
            }
        })
    }

    public var body: some View {
        if activity != nil {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(Array((activityViews ?? []).enumerated()), id: \.offset) { $0.element }
                }
                .padding()
            }
            .task {
                if let activity { activityViews = await activity.load() }
            }
        } else {
            widgetEntries
        }
    }

    @ViewBuilder private var widgetEntries: some View {
        let size = TimelineProviderContext.size(of: family)
        let configuration = configuration() as? any _EntryViewConfiguration
        let shown = (entries ?? []).enumerated().map { (offset: $0.offset, view: configuration?._entryView(for: $0.element)) }
        ScrollView {
            VStack(spacing: 16) {
                ForEach(shown, id: \.offset) { item in
                    (item.view ?? AnyView(Color.clear))
                        .frame(width: size.width, height: size.height)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: family.rawValue >= WidgetFamily.accessoryCorner.rawValue ? 12 : 22))
                }
            }
            .padding()
        }
        .environment(\.widgetFamily, family)
        .task { entries = await load() }
    }
}

/// A Live Activity preview's views: the activity's view of the kind asked for, for each state.
struct _ActivityPreviewContent {
    let load: @MainActor () async -> [AnyView]
}
