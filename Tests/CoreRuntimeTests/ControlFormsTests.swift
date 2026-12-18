// Collapsible sections (`Section(isExpanded:)`), the image and system-image control forms with a
// role, primary action or several sources, titled share links for several items, formatted
// steppers with a custom label, and small conformances (sw-controls).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
private struct CollapsibleHost: View {
    @State var open = false
    var body: some View {
        VStack(spacing: 0) {
            Section(isExpanded: $open) {
                Color.blue.frame(width: 20, height: 20)._probe("content")
            } header: {
                Color.red.frame(width: 20, height: 20)._probe("header")
            }
            Section("Titled", isExpanded: .constant(true)) {
                Color.green.frame(width: 20, height: 20)._probe("titled")
            }
        }
    }
}

private struct Source { var isOn: Binding<Bool> }

@Suite @MainActor struct ControlFormsTests {
    @Test func collapsibleSectionShowsItsContentOnlyWhileExpanded() throws {
        let runtime = Runtime()
        runtime.mount(CollapsibleHost())
        runtime.layout(in: CGSize(width: 200, height: 200))
        #expect(runtime.probeFrames["content"] == nil)
        #expect(runtime.probeFrames["titled"] != nil)
        let header = try #require(runtime.probeFrames["header"])
        // A press on the header row toggles the section open.
        runtime.pointerDown(at: CGPoint(x: header.midX, y: header.midY))
        runtime.pointerUp(at: CGPoint(x: header.midX, y: header.midY))
        runtime.layout(in: CGSize(width: 200, height: 200))
        let content = try #require(runtime.probeFrames["content"])
        // The stack grew, so the header moved; the content sits right under it.
        let opened = try #require(runtime.probeFrames["header"])
        #expect(content.minY >= opened.maxY)
    }

    @Test func labelledControlFormsBuild() {
        let logo = ImageResource(name: "logo", bundle: .main)
        let button = Button("Delete", image: logo, role: .destructive) {}
        #expect(button.role == .destructive)
        _ = Button(String("Delete"), image: logo, role: nil) {}
        _ = Menu("Add", image: logo) { Text("One") }
        _ = Menu("Add", image: logo) { Text("One") } primaryAction: {}
        _ = Menu("Add", systemImage: "plus") { Text("One") } primaryAction: {}
        _ = Menu(String("Add"), systemImage: "plus") { Text("One") } primaryAction: {}
        let sources = [Source(isOn: .constant(true)), Source(isOn: .constant(false))]
        _ = Toggle("All", image: logo, sources: sources, isOn: \.isOn)
        _ = Toggle("All", systemImage: "bell", sources: sources, isOn: \.isOn)
        _ = Toggle(String("All"), systemImage: "bell", sources: sources, isOn: \.isOn)
        let links = [URL(string: "https://example.com/a")!, URL(string: "https://example.com/b")!]
        let share = ShareLink("Share both", items: links)
        #expect(share.items.count == 2)
        _ = ShareLink(String("Share"), items: links, subject: Text("Links"))
        let value = Binding<Int>.constant(3)
        _ = Stepper(value: value, step: 2, format: .number) { Text("Count") }
        _ = Stepper(value: value, in: 0...10, format: .number) { Text("Count") } onEditingChanged: { _ in }
    }

    @Test func smallConformances() throws {
        #expect(GridItem(.fixed(20)) == GridItem(.fixed(20)))
        #expect(GridItem(.fixed(20)) != GridItem(.flexible()))
        #expect(GridItem.Size.adaptive(minimum: 10) == .adaptive(minimum: 10))
        #expect(FocusedValues() == FocusedValues())
        let data = try JSONEncoder().encode([NavigationSplitViewVisibility.detailOnly, .all])
        #expect(String(decoding: data, as: UTF8.self) == "[\"detailOnly\",\"all\"]")
        #expect(try JSONDecoder().decode([NavigationSplitViewVisibility].self, from: data) == [.detailOnly, .all])
        let pinch = MagnifyGesture.Value(magnification: 2, velocity: 0, startAnchor: .center, startLocation: .zero,
                                         time: Date(timeIntervalSince1970: 5))
        #expect(pinch.time.timeIntervalSince1970 == 5)
        let across = WiggleSymbolEffect.wiggle.custom(angle: .degrees(170))
        let upward = WiggleSymbolEffect.wiggle.custom(angle: .degrees(80))
        #expect(across._kind != upward._kind)
        TimelineViewDefaultContext(date: Date(), cadence: .live).invalidateTimelineContent()
    }

    @Test func sectionActionsFollowTheSection() {
        let runtime = Runtime()
        runtime.mount(List {
            Section("Fruit") { Text("Apple") }
                .sectionActions { Button("Add") {} }
        })
        runtime.layout(in: CGSize(width: 320, height: 480))
        let buttons = runtime.semanticsTree().filter { $0.role == .button && $0.label == "Add" }
        #expect(buttons.count == 1)
    }

    @Test func tabCustomizationIsStoredAsData() throws {
        let suite = try #require(UserDefaults(suiteName: "ControlFormsTests.tabs"))
        suite.removeObject(forKey: "tabs")
        let stored = AppStorage<TabViewCustomization>("tabs", store: suite)
        #expect(stored.wrappedValue == TabViewCustomization())
        var custom = TabViewCustomization()
        custom[tab: "inbox"].tabBarVisibility = .hidden
        stored.wrappedValue = custom
        #expect(AppStorage<TabViewCustomization>("tabs", store: suite).wrappedValue == custom)
        #expect(SceneStorage<TabViewCustomization>("tabs", store: suite).wrappedValue == custom)
    }

    @Test func toolbarFormsBuild() {
        let item = ToolbarItem(id: "share") { Text("Share") }
        #expect(item.showsByDefault && item.id == "share")
        let group = ToolbarItemGroup(placement: .primaryAction) {
            Button("A") {}
            Button("B") {}
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        #expect(group._toolbarItems.count == 1)
        if #available(macOS 15.0, *) {
            _ = Color.red.task(id: 1, name: "load", executorPreference: globalConcurrentExecutor) {}
        }
    }
}
#endif
