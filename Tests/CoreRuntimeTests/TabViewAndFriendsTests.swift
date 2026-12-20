// TabView (bar geometry, selection by press and keys, own state), ContentUnavailableView (the
// title/description/actions column) and ShareLink (the share button and the host handler).
// Layout against goldens is in GoldenFrameTests.
import WebFoundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TabViewTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("One", 25.0), ("Two", 25.0), ("Three", 35.5), ("First", 27.0), ("Second", 46.0)] {
            entries[RecordedTextEngine.key(font: Self.system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 360, height: 260))
        return runtime
    }

    @Observable final class Model: @unchecked Sendable { var selection = 0 }

    @Test func barAndContent() {
        let model = Model()
        let r = runtime(TabView(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            Text("First")._probe("first").tabItem { Text("One") }.tag(0)
            Text("Second")._probe("second").tabItem { Text("Two") }.tag(1)
            Color.red.tabItem { Text("Three") }.tag(2)
        }._probe("tabs"))
        // The tab view fills its space; the bar is the segments (title + 24, 1 between) centred.
        #expect(r.probeFrames["tabs"] == CGRect(x: 0, y: 0, width: 360, height: 260))
        let node = r.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.bar == CGRect(x: 100, y: 0, width: 160, height: 24))
        #expect(node.tabs.map(\.segment.width) == [49, 49, 59.5])
        // The selected content is centred in the area under the bar; others are not laid out.
        #expect(r.probeFrames["first"] == CGRect(x: 166.5, y: 134, width: 27, height: 16))
        #expect(r.probeFrames["second"] == nil)
        let commands = r.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("fillRRect(0, 10, 360, 250) r=4.5") })
        #expect(commands.contains { $0.hasPrefix("fillRRect(100.5, 0.5, 48, 23) r=5.5") })
        #expect(commands.filter { $0.hasPrefix("drawText") }.count == 4)
        // A press on a segment selects its tab; arrow keys move it.
        r.pointerDown(at: CGPoint(x: 170, y: 12)); r.pointerUp(at: CGPoint(x: 170, y: 12))
        #expect(model.selection == 1)
        r.layout(in: CGSize(width: 360, height: 260))
        #expect(r.probeFrames["first"] == nil && r.probeFrames["second"]?.width == 46)
        let bar = r.semanticsTree().first { $0.role == .segmented }!
        #expect(bar.value == "Two")
        r.focus(semanticsIdentifier: bar.identifier)
        #expect(r.keyDown(KeyEvent(key: .rightArrow)) && model.selection == 2)
        r.layout(in: CGSize(width: 360, height: 260))
        #expect(r.keyDown(KeyEvent(key: .leftArrow)) && model.selection == 1)
    }

    @Test func ownSelection() {
        let r = runtime(TabView {
            Text("First")._probe("first").tabItem { Text("One") }
            Text("Second")._probe("second").tabItem { Text("Two") }
        })
        #expect(r.probeFrames["first"] != nil && r.probeFrames["second"] == nil)
        r.pointerDown(at: CGPoint(x: 200, y: 12)); r.pointerUp(at: CGPoint(x: 200, y: 12))
        r.layout(in: CGSize(width: 360, height: 260))
        #expect(r.probeFrames["second"] != nil && r.probeFrames["first"] == nil)
    }

    enum Place: Hashable, Sendable { case one, two, three }
    @Observable final class PlaceModel: @unchecked Sendable { var selection = Place.one }

    @MainActor final class PlacementLog { var seen: [String: TabBarPlacement?] = [:] }

    struct PlacementReader: View {
        let name: String
        let log: PlacementLog
        @Environment(\.tabBarPlacement) private var placement
        var body: some View {
            log.seen[name] = placement
            return Text(placement == .bottomBar ? "bottom" : "undefined")
        }
    }

    @Test func contentReadsWhereTheBarIs() {
        // A tab's content reads the bar the tab view draws: iOS's along the bottom, macOS's
        // segmented bar along the top. A view outside the tab view reads nil.
        let log = PlacementLog()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let phone = Runtime(environment: environment)
        phone.mount(VStack {
            PlacementReader(name: "outside", log: log)
            TabView { PlacementReader(name: "phone", log: log).tabItem { Label("First", systemImage: "house") } }
        })
        phone.layout(in: CGSize(width: 390, height: 600))
        #expect(log.seen["phone"] == .some(.bottomBar))
        #expect(log.seen["outside"] == .some(nil))
        let mac = Runtime()
        mac.mount(TabView { PlacementReader(name: "mac", log: log).tabItem { Text("First") } })
        mac.layout(in: CGSize(width: 360, height: 260))
        #expect(log.seen["mac"] == .some(.topBar))
        #expect(EnvironmentValues().tabBarPlacement == nil)
    }

    @Test func sectionsJoinTheBar() {
        // A section's tabs join the bar in order (the page has no sidebar for its title); a
        // placed tab keeps its value, so a press selects it.
        let model = PlaceModel()
        let binding = Binding(get: { model.selection }, set: { model.selection = $0 })
        let places: [Place] = [.two, .three]
        let r = runtime(TabView(selection: binding) {
            Tab("One", systemImage: "1.circle", value: .one) { Text("First")._probe("first") }
                .tabPlacement(.pinned)
            TabSection("More") {
                ForEach(places, id: \.self) { place in
                    Tab(value: place) { Text("Second")._probe("\(place)") } label: { Text(place == .two ? "Two" : "Three") }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .defaultTabBarPlacement(.sidebar)
        .defaultAdaptableTabBarPlacement())
        let node = r.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.count == 3)
        #expect(r.probeFrames["first"] != nil)
        let three = node.tabs[2].segment
        r.pointerDown(at: CGPoint(x: three.midX, y: three.midY)); r.pointerUp(at: CGPoint(x: three.midX, y: three.midY))
        #expect(model.selection == .three)
        #expect(TabPlacement.sidebarOnly != .pinned && AdaptableTabBarPlacement.tabBar != .sidebar)
    }

    @Test func sectionWithHeader() {
        // A section with a header: its tabs name their values in full, as in a ForEach.
        let model = PlaceModel()
        let r = runtime(TabView(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            TabSection {
                Tab("One", systemImage: "1.circle", value: Place.one) { Text("First") }
                Tab("Two", systemImage: "2.circle", value: Place.two) { Text("Second") }
            } header: {
                Text("Places")
            }
        })
        let node = r.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.count == 2)
    }
}

// Serialized: two tests install the global share handler, and one waits for a tapped link to
// prepare its item, long enough for the other to swap the handler out and clear it.
@Suite(.serialized) @MainActor struct UnavailableAndShareTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
    static let large = ResolvedFont(family: "system", size: 26, weight: .bold, italic: false, textStyle: .largeTitle, weightOverridden: true)

    private func runtime<V: View>(_ view: V) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        // The unavailable view's title3 bold (a 23 line) and title3 (22) texts, as measured on macOS 27.
        let title3Bold = ResolvedFont(family: "system", size: 15, weight: .bold, italic: false, textStyle: .title3, weightOverridden: true)
        let title3 = ResolvedFont(family: "system", size: 15, weight: .regular, italic: false, textStyle: .title3)
        entries[RecordedTextEngine.key(font: title3Bold, width: nil, string: "No Mail")] = .init(width: 54.5, height: 23, firstBaseline: 17, lastBaseline: 17)
        entries[RecordedTextEngine.key(font: title3, width: nil, string: "Try again.")] = .init(width: 60, height: 22, firstBaseline: 17, lastBaseline: 17)
        for width: Double in [300, 54.5, 60] {
            entries[RecordedTextEngine.key(font: title3Bold, width: width, string: "No Mail")] = .init(width: 54.5, height: 23, firstBaseline: 17, lastBaseline: 17)
            entries[RecordedTextEngine.key(font: title3, width: width, string: "Try again.")] = .init(width: 60, height: 22, firstBaseline: 17, lastBaseline: 17)
        }
        for (word, width) in [("Share…", 45.5), ("Retry", 32.5)] {
            entries[RecordedTextEngine.key(font: Self.system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 200))
        return runtime
    }

    @Test func unavailableColumn() {
        let r = runtime(ContentUnavailableView { Label("No Mail", systemImage: "tray")._probe("label") } description: { Text("Try again.")._probe("description") } actions: { Button("Retry") {}._probe("action") }._probe("view"))
        // Its own height, centred in the 200 (macOS 27, probed 2026-10-11): 20, the 36 pt symbol
        // (the tray is 50 × 37.5), 24, the title3 bold title (23), 6, the description (22), 12,
        // 6, the actions (24 with the recorded engine's button), 20 = 194.5 → 2.75 down.
        let view = r.probeFrames["view"]!
        #expect(view == CGRect(x: 0, y: 2.75, width: 300, height: 194.5), "\(view)")
        #expect(r.probeFrames["label"] == CGRect(x: 122.75, y: view.minY + 20, width: 54.5, height: 37.5 + 24 + 23), "\(r.probeFrames["label"] as Any)")
        #expect(r.probeFrames["description"] == CGRect(x: 120, y: view.minY + 20 + 84.5 + 6, width: 60, height: 22), "\(r.probeFrames["description"] as Any)")
        #expect(r.probeFrames["action"]?.minY == view.minY + 20 + 84.5 + 6 + 22 + 12 + 6)
        // Too short for the symbol (a 100 pt frame): the title-only column, top-aligned.
        let short = runtime(ContentUnavailableView { Label("No Mail", systemImage: "tray")._probe("label") } description: { Text("Try again.")._probe("description") }.frame(height: 100)._probe("view"))
        #expect(short.probeFrames["label"] == CGRect(x: 122.75, y: 50 + 20, width: 54.5, height: 23), "\(short.probeFrames["label"] as Any)")
        #expect(abs((short.probeFrames["description"]?.minY ?? 0) - (50 + 20 + 23 + 6)) < 0.01, "\(short.probeFrames["description"] as Any)")
        // Label alone: 129.5 (20 + 83.5 + 26); with a description 169.5 (+ 6 + 22 + 12).
        let alone = runtime(VStack(spacing: 0) { ContentUnavailableView { Label("No Mail", systemImage: "tray") }._probe("a"); ContentUnavailableView { Label("No Mail", systemImage: "tray") } description: { Text("Try again.") }._probe("b") }.frame(height: 400))
        #expect(alone.probeFrames["a"]?.height == 130.5 && alone.probeFrames["b"]?.height == 170.5, "\(alone.probeFrames["a"] as Any) \(alone.probeFrames["b"] as Any)")   // the stand-in tray is a point taller
        let commands = r.render(scale: 2).commands.map(\.description)
        // Secondary colour on the title and description; the symbol's stand-in strokes in the tertiary colour.
        #expect(commands.contains { $0.hasPrefix("drawText(\"No Mail\" system 15 w700") && $0.hasSuffix("#000000@0.5)") }, "\(commands)")
        #expect(commands.contains { $0.hasPrefix("strokePath") && $0.hasSuffix("@0.2975") })
        #expect(ContentUnavailableView.search.description.text.resolvedString == "Check the spelling or try a new search.")
        #expect(ContentUnavailableView.search(text: "kale").label.text == "kale" && ContentUnavailableView.search.label.text == nil)
        // A title from a localized string resource draws as the same title.
        let resource: LocalizedStringResource = "No Mail"
        let fromResource = runtime(ContentUnavailableView(resource, systemImage: "tray", description: Text("Try again.")))
        #expect(fromResource.render(scale: 2).commands.map(\.description).contains { $0.hasPrefix("drawText(\"No Mail\" system 15 w700") })
    }

    @Test func shareLink() {
        let box = _ShareBox()
        ShareAction.systemHandler = { request in box.items = request.strings; box.subject = request.subject; box.request = request }
        defer { ShareAction.systemHandler = nil }
        let r = runtime(ShareLink(item: URL(string: "https://www.apple.com")!, subject: Text("Retry"))._probe("share"))
        // A bordered button: 12 + the symbol (14.5) + 8 + "Share…" + 12, the symbol's 17.5 + 8 tall.
        #expect(abs((r.probeFrames["share"]?.width ?? 0) - 92) < 1e-9)
        // The label centres its icon on the cap height, which leaves it 17.58 tall (25.58 with the button's 8), as Apple's.
        #expect(abs((r.probeFrames["share"]?.height ?? 0) - 25.5798) < 0.01)
        let share = r.probeFrames["share"]!
        r.pointerDown(at: CGPoint(x: share.midX, y: share.midY)); r.pointerUp(at: CGPoint(x: share.midX, y: share.midY))
        #expect(box.items == ["https://www.apple.com"] && box.subject == "Retry")
        // sw-sharelink: Transferable items with previews reach the host as links, texts or data
        // with a type (a file for Web Share, an image or a file natively), with the message and
        // the preview's title; a Color's data form and a custom type's proxy to a URL.
        struct Photo: Transferable {
            static var transferRepresentation: some TransferRepresentation<Photo> {
                DataRepresentation(contentType: .png, exporting: { _ in Data([0x89, 0x50]) }, importing: { _ in Photo() })
            }
        }
        struct Post: Transferable {
            static var transferRepresentation: some TransferRepresentation<Post> {
                ProxyRepresentation(exporting: { _ in URL(string: "https://example.com/post")! })
            }
        }
        let t = runtime(VStack {
            ShareLink(item: Photo(), message: Text("Look"), preview: SharePreview("Sunset", image: Photo()))._probe("photo")
            ShareLink("Post", item: Post(), preview: SharePreview("A post"))._probe("post")
            ShareLink(items: ["one", "two"], subject: Text("Two"), message: Text("Both")) { Text("Retry") }._probe("texts")
        })
        let photo = t.probeFrames["photo"]!
        t.pointerDown(at: CGPoint(x: photo.midX, y: photo.midY)); t.pointerUp(at: CGPoint(x: photo.midX, y: photo.midY))
        #expect(box.request?.items == [_ShareItem(.data(Data([0x89, 0x50]), type: .png))] && box.request?.message == "Look" && box.request?.previewTitle == "Sunset")
        #expect(box.request?.files.map { ($0.name, $0.mimeType) }.first.map { "\($0.0) \($0.1)" } == "Sunset.png image/png")
        let post = t.probeFrames["post"]!
        t.pointerDown(at: CGPoint(x: post.midX, y: post.midY)); t.pointerUp(at: CGPoint(x: post.midX, y: post.midY))
        #expect(box.request?.items == [_ShareItem(.url("https://example.com/post"))] && box.request?.previewTitle == "A post")
        let texts = t.probeFrames["texts"]!
        t.pointerDown(at: CGPoint(x: texts.midX, y: texts.midY)); t.pointerUp(at: CGPoint(x: texts.midX, y: texts.midY))
        #expect(box.request?.strings == ["one", "two"] && box.request?.subject == "Two" && box.request?.message == "Both" && box.request?.files.isEmpty == true)
        // A Link shows the pointing hand while hovered.
        let l = runtime(Link("Retry", destination: URL(string: "https://www.apple.com")!)._probe("link"))
        let link = l.probeFrames["link"]!
        l.pointerMoved(to: CGPoint(x: link.midX, y: link.midY))
        #expect(l.pointerStyle == .link, "\(link)")
    }

    // IceCubes' media: an image whose JPEG is fetched when shared reaches the host once the
    // tap has prepared it.
    @Test func shareLinkPreparesAWaitingItemWhenTapped() async {
        struct FetchedImage: Transferable {
            static var transferRepresentation: some TransferRepresentation<FetchedImage> {
                DataRepresentation(exportedContentType: .jpeg) { _ in
                    await Task.yield()
                    return Data([0xFF, 0xD8, 0xFF])
                }
            }
        }
        let box = _ShareBox()
        ShareAction.systemHandler = { request in box.request = request }
        defer { ShareAction.systemHandler = nil }
        let r = runtime(ShareLink(item: FetchedImage(), preview: SharePreview("Photo"))._probe("share"))
        let share = r.probeFrames["share"]!
        r.pointerDown(at: CGPoint(x: share.midX, y: share.midY)); r.pointerUp(at: CGPoint(x: share.midX, y: share.midY))
        // The tap prepares the item in a task; wait for it in real time, since the export hops
        // off the main actor and yields there.
        for _ in 0..<200 where box.request == nil { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(box.request?.items == [_ShareItem(.data(Data([0xFF, 0xD8, 0xFF]), type: .jpeg))])
        #expect(box.request?.files.first?.mimeType == "image/jpeg" && box.request?.previewTitle == "Photo")
    }

    // Items prepared on the tap keep their places among those ready at once, and one that comes
    // to nothing leaves no gap.
    @Test func shareLinkKeepsItsItemsInOrderWhenSomeWait() async {
        struct Shot: Transferable {
            enum Export { case now, later, never }
            let byte: UInt8
            let export: Export
            struct Missing: Error {}
            static var transferRepresentation: some TransferRepresentation<Shot> {
                DataRepresentation(exportedContentType: .jpeg) { shot in
                    guard shot.export == .now else { throw Missing() }
                    return Data([shot.byte])
                }
                DataRepresentation(exportedContentType: .jpeg) { shot in
                    await Task.yield()
                    guard shot.export == .later else { throw Missing() }
                    return Data([shot.byte])
                }
            }
        }
        let box = _ShareBox()
        ShareAction.systemHandler = { request in box.request = request }
        defer { ShareAction.systemHandler = nil }
        let shots = [Shot(byte: 1, export: .later), Shot(byte: 2, export: .now), Shot(byte: 3, export: .never), Shot(byte: 4, export: .now),
                     Shot(byte: 5, export: .later)]
        let r = runtime(ShareLink(items: shots, preview: { _ in SharePreview("Shot") })._probe("share"))
        let share = r.probeFrames["share"]!
        r.pointerDown(at: CGPoint(x: share.midX, y: share.midY)); r.pointerUp(at: CGPoint(x: share.midX, y: share.midY))
        for _ in 0..<200 where box.request == nil { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(box.request?.items == [1, 2, 4, 5].map { _ShareItem(.data(Data([$0]), type: .jpeg)) })
    }

    @Test func shareLinkComparesItsTextsOnRerender() {
        // The subject, message and preview title live in one box; a re-render compares the
        // texts in it, not the box's identity.
        let url = URL(string: "https://www.apple.com")!
        #expect(!_valuesDifferMemberwise(ShareLink(item: url, subject: Text("Retry")), ShareLink(item: url, subject: Text("Retry"))))
        #expect(_valuesDifferMemberwise(ShareLink(item: url, subject: Text("Retry")), ShareLink(item: url, subject: Text("Again"))))
        #expect(ShareLink(item: url, subject: Text("Retry"), message: Text("Look")).message == Text("Look"))
    }
}

private final class _ShareBox: @unchecked Sendable {
    var items: [String] = []
    var subject: String?
    var request: _ShareRequest?
}
#endif

// MARK: - Phase 8 step 6, sw-tabview

@Observable
private final class TabAPIModel {
    var selection = 0
}

private struct TabAPIView: View {
    let model: TabAPIModel
    var body: some View {
        TabView(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            Tab("Home", systemImage: "house", value: 0) { Text("Home content")._probe("home") }
            Tab("Alerts", systemImage: "bell", value: 1) { Text("Alerts content")._probe("alerts") }.badge(3)
            Tab("Off", systemImage: "gear", value: 2) { Text("Off content")._probe("off") }.disabled(true)
        }
        ._probe("tabs")
    }
}

private enum TabAPISection: Hashable { case tasks, focus, inbox }

/// Tabs whose values the builder types by the selection (`Tab(value: .focus)`), with badges
/// that keep them tabs and a search-role tab, as PomPadDo writes its tab bar.
private struct TypedTabsView: View {
    @State var section: TabAPISection = .tasks
    var count = 2
    var running = true
    var body: some View {
        TabView(selection: $section) {
            Tab(value: .tasks) { Text("Tasks content")._probe("tasks") } label: { Label("Tasks", systemImage: "checkmark.square") }
                .badge(count)
            Tab(value: .focus) { Text("Focus content")._probe("focus") } label: { Label("Focus", systemImage: "timer") }
                .badge(running ? Text(verbatim: "24:59") : nil)
            Tab(value: .inbox, role: .search) { EmptyView() } label: { Label("Add to Inbox", systemImage: "tray") }
        }
    }
}

/// Titled tabs over an optional selection, with a titled search tab, as SFSafeSymbols' `Tab`
/// initialisers (IceCubes) build them: `Label == DefaultTabLabel`, `Value == T?`.
private struct OptionalTabsView: View {
    @State var section: TabAPISection? = .focus
    var body: some View {
        TabView(selection: $section) {
            Tab("Tasks", systemImage: "checkmark.square", value: TabAPISection.tasks) { Text("Tasks content")._probe("tasks") }
            Tab("Focus", systemImage: "timer", value: TabAPISection.focus, role: nil) { Text("Focus content")._probe("focus") }
            Tab("Search", systemImage: "magnifyingglass", value: TabAPISection.inbox, role: .search) { EmptyView() }
        }
    }
}

/// Built off the main actor, as SFSafeSymbols' `nonisolated` `Tab` initialisers build theirs.
nonisolated private func defaultLabelTab() -> Tab<Int, Text, DefaultTabLabel> {
    Tab("One", systemImage: "1.circle", value: 1) { Text("one") }
}

/// Titles given as string resources, as SFSafeSymbols' `Tab(_: LocalizedStringResource, systemSymbol:…)`
/// passes them on, built off the main actor too.
nonisolated private func resourceTabs() -> (Tab<Int, Text, DefaultTabLabel>, Tab<TabAPISection?, Text, DefaultTabLabel>, Tab<Never, Text, DefaultTabLabel>) {
    let title = LocalizedStringResource("Inbox")
    return (Tab(title, systemImage: "tray", value: 1) { Text("one") },
            Tab(title, image: "Mascot", value: TabAPISection.inbox, role: .search) { Text("two") },
            Tab(title, systemImage: "tray", role: nil) { Text("three") })
}

private struct PagedView: View {
    let model: TabAPIModel
    var body: some View {
        TabView(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            Color.red.frame(width: 80, height: 50)._probe("page0").tag(0)
            Color.blue.frame(width: 80, height: 50)._probe("page1").tag(1)
            Color.green.frame(width: 80, height: 50)._probe("page2").tag(2)
        }
        .tabViewStyle(.page)
        .frame(width: 240, height: 160)
        ._probe("tabs")
    }
}

@Suite @MainActor struct TabAPITests {
    private let size = CGSize(width: 360, height: 260)

    @Test func tabsCarryTitlesBadgesAndDisabledState() {
        let model = TabAPIModel()
        let runtime = Runtime()
        runtime.mount(TabAPIView(model: model))
        runtime.layout(in: size)
        let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.map(\.title) == ["Home", "Alerts", "Off"])
        #expect(node.tabs.map(\.symbol) == ["house", "bell", "gear"])
        #expect(node.tabs.map(\.badge) == [nil, "3", nil])
        #expect(node.tabs.map(\.isEnabled) == [true, true, false])
        #expect(runtime.probeFrames["home"] != nil && runtime.probeFrames["alerts"] == nil)
        // A press on the disabled segment does nothing; on the second it selects.
        let off = node.tabs[2].segment, alerts = node.tabs[1].segment
        let origin = runtime.probeFrames["tabs"]!.origin
        runtime.pointerDown(at: CGPoint(x: origin.x + off.midX, y: origin.y + off.midY))
        runtime.pointerUp(at: CGPoint(x: origin.x + off.midX, y: origin.y + off.midY))
        #expect(model.selection == 0)
        runtime.pointerDown(at: CGPoint(x: origin.x + alerts.midX, y: origin.y + alerts.midY))
        runtime.pointerUp(at: CGPoint(x: origin.x + alerts.midX, y: origin.y + alerts.midY))
        runtime.layout(in: size)
        #expect(model.selection == 1 && runtime.probeFrames["alerts"] != nil)
        // Arrow keys skip the disabled tab.
        runtime.layout(in: size)
        #expect(node.handleKey(KeyPress(phase: .down, key: .rightArrow, characters: "", modifiers: [])))
        #expect(model.selection == 1)
        #expect(node.handleKey(KeyPress(phase: .down, key: .leftArrow, characters: "", modifiers: [])))
        #expect(model.selection == 0)
    }

    @Test func tabValuesAreTypedByTheSelection() {
        let runtime = Runtime()
        runtime.mount(TypedTabsView())
        runtime.layout(in: size)
        let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.map(\.title) == ["Tasks", "Focus", "Add to Inbox"])
        #expect(node.tabs.map(\.badge) == ["2", "24:59", nil])
        #expect(runtime.probeFrames["tasks"] != nil && runtime.probeFrames["focus"] == nil)
    }

    @Test func titledTabsTakeOptionalSelectionsAndRoles() {
        let runtime = Runtime()
        runtime.mount(OptionalTabsView())
        runtime.layout(in: size)
        let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.map(\.title) == ["Tasks", "Focus", "Search"])
        #expect(node.tabs.map(\.symbol) == ["checkmark.square", "timer", "magnifyingglass"])
        #expect(runtime.probeFrames["focus"] != nil && runtime.probeFrames["tasks"] == nil)
        #expect(defaultLabelTab().value == 1)
    }

    @Test func titlesFromStringResources() {
        let (first, second, third) = resourceTabs()
        #expect(first.value == 1 && second.value == .some(.inbox) && third.value == nil)
        let runtime = Runtime()
        runtime.mount(TabView {
            Tab(LocalizedStringResource("Inbox"), systemImage: "tray", value: 0) { Text("Inbox content") }
            Tab(LocalizedStringResource("Sent"), systemImage: "paperplane", value: 1) { Text("Sent content") }
        })
        runtime.layout(in: size)
        let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.map(\.title) == ["Inbox", "Sent"])
        #expect(node.tabs.map(\.symbol) == ["tray", "paperplane"])
    }

    @Test func badgeModifiersResolveTheirText() {
        func text<V: View>(_ view: V) -> String? {
            let runtime = Runtime()
            runtime.mount(view)
            runtime.layout(in: size)
            return (runtime.root.descendants(where: { $0 is any _TabBadgeProviding }).first as? any _TabBadgeProviding)?.badgeText
        }
        #expect(text(Text("a").badge(5)) == "5")
        #expect(text(Text("a").badge(0)) == nil)
        #expect(text(Text("a").badge("New")) == "New")
        #expect(text(Text("a").badge(Text("Late"))) == "Late")
        #expect(text(Text("a").badge(nil as Text?)) == nil)
    }

    @Test func pageStyleLaysPagesSideBySideAndSwipes() {
        let model = TabAPIModel()
        let runtime = Runtime()
        runtime.mount(PagedView(model: model))
        runtime.layout(in: size)
        let tabs = runtime.probeFrames["tabs"]!
        #expect(tabs.size == CGSize(width: 240, height: 160))
        // The selected page is centred in the frame, the next one a frame's width to the right.
        #expect(runtime.probeFrames["page0"] == CGRect(x: tabs.minX + 80, y: tabs.minY + 55, width: 80, height: 50))
        #expect(runtime.probeFrames["page1"] == CGRect(x: tabs.minX + 320, y: tabs.minY + 55, width: 80, height: 50))
        model.selection = 2
        runtime.layout(in: size)
        #expect(runtime.probeFrames["page2"]?.minX == tabs.minX + 80 && runtime.probeFrames["page0"]?.minX == tabs.minX - 400)
        // A swipe to the right goes back a page; a short one does not.
        runtime.pointerDown(at: CGPoint(x: tabs.midX, y: tabs.midY))
        runtime.pointerMoved(to: CGPoint(x: tabs.midX + 60, y: tabs.midY))
        runtime.pointerUp(at: CGPoint(x: tabs.midX + 60, y: tabs.midY))
        runtime.layout(in: size)
        #expect(model.selection == 1)
        runtime.pointerDown(at: CGPoint(x: tabs.midX, y: tabs.midY))
        runtime.pointerUp(at: CGPoint(x: tabs.midX + 10, y: tabs.midY))
        #expect(model.selection == 1)
        // The indicator: three dots, the current one darker.
        let dots = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillPath") }
        #expect(dots.count == 3)
    }
}
