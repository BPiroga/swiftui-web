// The rest of SwiftUI's accessibility surface: chained modifiers share one attachment, the
// isEnabled: forms, zoom and scroll actions, custom content keys, rotors keyed by a path, the
// set types, and type-erased tabs.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor fileprivate final class SurfaceLog { var events: [String] = [] }

@Suite @MainActor struct AccessibilitySurfaceTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 300))
        return runtime
    }

    private func element(_ r: Runtime, _ label: String) -> SemanticsNode? { r.semanticsTree().first { $0.label == label } }

    @Test func chainedModifiersShareOneAttachment() {
        let chained = Text("Card").accessibilityLabel("Score").accessibilityHint("Double tap").accessibilityValue("3")
        // One attachment on the text, not one per modifier.
        #expect(type(of: chained) == ModifiedContent<Text, AccessibilityAttachmentModifier>.self)
        let log = SurfaceLog()
        let r = runtime(VStack {
            chained
            Text("Row")
                .accessibilityAction(named: "One") { log.events.append("one") }
                .accessibilityAction(named: "Two") { log.events.append("two") }
                .accessibilityLabel("First")
                .accessibilityLabel("Second")
        })
        let card = element(r, "Score")!
        #expect(card.hint == "Double tap" && card.value == "3")
        // As when the modifiers nest: the first label applied wins, actions keep their order.
        let row = element(r, "First")!
        #expect(element(r, "Second") == nil)
        #expect(row.customActions == ["One", "Two"])
        r.performAccessibilityAction(semanticsIdentifier: row.identifier, name: "Two")
        #expect(log.events == ["two"])
    }

    @Test func isEnabledFormsApplyOnlyWhenEnabled() {
        let r = runtime(VStack {
            Text("Plain").accessibilityLabel("Renamed", isEnabled: false).accessibilityHint("Shown", isEnabled: true)
            Text("Other").accessibilityLabel("Relabelled", isEnabled: true).accessibilityValue("Off", isEnabled: false)
            Text("Gone").accessibilityHidden(true, isEnabled: true)
            Text("Kept").accessibilityHidden(true, isEnabled: false)
        })
        let plain = element(r, "Plain")!
        #expect(plain.hint == "Shown" && element(r, "Renamed") == nil)
        #expect(element(r, "Relabelled")?.value == nil)
        #expect(element(r, "Gone") == nil && element(r, "Kept") != nil)
    }

    @Test func zoomAndScrollActions() {
        let log = SurfaceLog()
        let r = runtime(VStack {
            Text("Map").accessibilityZoomAction { action in
                log.events.append(action.direction == .zoomIn ? "in" : "out")
                #expect(action.location == .center)
            }
            Text("Pager").accessibilityScrollAction { edge in log.events.append("\(edge)") }
        })
        let map = element(r, "Map")!, pager = element(r, "Pager")!
        #expect(map.customActions == ["Zoom In", "Zoom Out"])
        #expect(pager.customActions == ["Scroll Up", "Scroll Down", "Scroll Left", "Scroll Right"])
        r.performAccessibilityAction(semanticsIdentifier: map.identifier, name: "Zoom Out")
        r.performAccessibilityAction(semanticsIdentifier: map.identifier, name: "Zoom In")
        r.performAccessibilityAction(semanticsIdentifier: pager.identifier, name: "Scroll Down")
        r.performAccessibilityAction(semanticsIdentifier: pager.identifier, name: "Scroll Right")
        #expect(log.events == ["out", "in", "bottom", "trailing"])
    }

    @Test func customContentKeysAndCategories() {
        let log = SurfaceLog()
        let key = AccessibilityCustomContentKey("Calories", id: "calories")
        let r = runtime(VStack {
            Text("Soup").accessibilityCustomContent(key, Text("120")).accessibilityCustomContent(AccessibilityCustomContentKey("Salt"), nil)
            Text("Note").accessibilityActions(category: .edit) { Button("Copy") { log.events.append("copy") } }
        })
        #expect(element(r, "Soup")?.hint == "Calories: 120")
        #expect(key == AccessibilityCustomContentKey(Text("Calories"), id: "calories"))
        #expect(AccessibilityActionCategory("Edit things") != .edit && AccessibilityActionCategory.default == .default)
        let note = element(r, "Note")!
        #expect(note.customActions == ["Copy"])
        r.performAccessibilityAction(semanticsIdentifier: note.identifier, name: "Copy")
        #expect(log.events == ["copy"])
    }

    @Test func keyedCustomContentReplacesAndClears() {
        // A later entry under a key's id replaces the earlier one in place, and nil removes it;
        // two labels under one id are one entry.
        let status = AccessibilityCustomContentKey("Status", id: "status")
        let r = runtime(VStack {
            Text("Post").accessibilityCustomContent(status, Text("Draft")).accessibilityCustomContent("Words", "120")
                .accessibilityCustomContent(status, Text("Published"))
            Text("Memo").accessibilityCustomContent(status, Text("Draft")).accessibilityCustomContent(status, nil as Text?)
            Text("Card").accessibilityCustomContent(AccessibilityCustomContentKey("State", id: "status"), Text("Open"))
                .accessibilityCustomContent(status, Text("Closed"))
        })
        #expect(element(r, "Post")?.hint == "Status: Published; Words: 120")
        #expect(element(r, "Memo")?.hint == nil)
        #expect(element(r, "Card")?.hint == "Status: Closed")
    }

    struct Keyed: View {
        @Namespace private var namespace
        struct Item { let key: String; let name: String }
        let items = [Item(key: "a", name: "Apple"), Item(key: "b", name: "Banana")]
        var body: some View {
            VStack {
                Text("Apple").accessibilityRotorEntry(id: "a", in: namespace)
                Text("Banana").accessibilityRotorEntry(id: "b", in: namespace)
            }
            .accessibilityRotor("Fruit", entries: items, entryID: \.key, entryLabel: \.name)
        }
    }

    @Test func rotorsKeyedByAPath() {
        let r = runtime(Keyed())
        let tree = r.semanticsTree()
        let apple = tree.first { $0.label == "Apple" }!, banana = tree.first { $0.label == "Banana" }!
        let holder = tree.first { !$0.rotors.isEmpty }!
        #expect(holder.rotors == [SemanticsRotor(label: "Fruit", entries: [.init(label: "Apple", target: apple.identifier), .init(label: "Banana", target: banana.identifier)])])
        #expect(AccessibilitySystemRotor.links(visited: true) == .visitedLinks && AccessibilitySystemRotor.links(visited: false) == .links)
    }

    @Test func setTypes() {
        var traits: AccessibilityTraits = [.isButton]
        #expect(traits.insert(.isHeader).inserted && !traits.insert(.isButton).inserted)
        #expect(traits.contains([.isButton, .isHeader]) && !traits.contains(.isTabBar))
        #expect(traits.remove(.isButton) == .isButton && traits == .isHeader && traits.remove(.isLink) == nil)
        #expect(traits.union(.isTabBar).symmetricDifference(.isHeader) == .isTabBar)

        var technologies = AccessibilityTechnologies()
        #expect(technologies.isEmpty)
        technologies.formUnion(.voiceOver)
        #expect(technologies.update(with: .switchControl) == nil && technologies.update(with: .voiceOver) == .voiceOver)
        #expect(technologies == [.voiceOver, .switchControl])
        #expect(technologies.intersection(.switchControl) == .switchControl && technologies.subtracting(.voiceOver) == .switchControl)
        #expect(technologies.remove(.voiceOver) == .voiceOver && !technologies.contains(.voiceOver))

        let touch: AccessibilityDirectTouchOptions = [.silentOnTouch, .requiresActivation]
        #expect(touch.contains(.requiresActivation) && touch.rawValue == 3)
        #expect(AccessibilityHeadingLevel(rawValue: 2) == .h2 && AccessibilityHeadingLevel.h6.rawValue == 6 && AccessibilityHeadingLevel(rawValue: 7) == nil)
        #expect(AccessibilityLabeledPairRole.label != .content)
        #expect(AccessibilityZoomGestureAction.Direction.zoomIn != .zoomOut)
    }

    @Test func acceptedModifiersKeepTheElement() {
        let r = runtime(VStack {
            Text("Pad")
                .accessibilityDirectTouch(options: .silentOnTouch)
                .accessibilityActivationPoint(.center)
                .accessibilityDragPoint(.top, description: "Drag")
                .accessibilityDropPoint(.bottom, description: "Drop", isEnabled: true)
                .accessibilityScrollStatus("Page 1")
                .accessibilityTextContentType(.sourceCode)
                .accessibilityIdentifier("pad", isEnabled: true)
            Text("Name").accessibilityLabel { label in Text("Full name") }
            // The large content is built like any view: a statement, then the label it shows.
            Image(systemName: "bubble.left")
                .accessibilityShowsLargeContentViewer {
                    let unread = 2
                    Label("Chat " + String(unread), systemImage: "bubble.left")
                }
                .accessibilityLabel("Chat")
        })
        #expect(element(r, "Pad")?.accessibilityIdentifier == "pad")
        #expect(element(r, "Full name") != nil)
        #expect(element(r, "Chat") != nil)
    }

    @Test func typeErasedTabs() {
        let r = runtime(TabView(selection: .constant(1)) {
            AnyTabContent(Tab("First", systemImage: "star", value: 1) { Text("Alpha") })
            AnyTabContent(Tab("Second", systemImage: "heart", value: 2) { Text("Beta") }.accessibilityLabel("Second tab", isEnabled: true))
        })
        let node = r.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
        #expect(node.tabs.count == 2)
        #expect(element(r, "Alpha") != nil)
    }
}
#endif
