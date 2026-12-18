// `if #available` in a `SceneBuilder` (buildLimitedAvailability and buildOptional), the scene
// modifiers a page accepts without effect, and small conformances (sw-scenes).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
@MainActor @SceneBuilder private func availableScenes() -> some Scene {
    WindowGroup(id: "main") { Color.red }
    if #available(macOS 13, iOS 16, *) {
        Window("Inspector", id: "inspector") { Color.blue }
    }
}

@Suite @MainActor struct SceneAvailabilityTests {
    @Test func availabilityBlockAddsItsWindows() {
        let scene = availableScenes()
            .restorationBehavior(.disabled)
            .windowManagerRole(.principal)
        let windows = type(of: scene)._windows(of: scene)
        #expect(windows.map(\.id) == ["main", "inspector"])
        // A block that didn't run adds none.
        let none = SceneBuilder.buildOptional(nil)
        #expect(type(of: none)._windows(of: none).isEmpty)
        let some = SceneBuilder.buildOptional(SceneBuilder.buildLimitedAvailability(WindowGroup(id: "x") { Color.clear }))
        #expect(type(of: some)._windows(of: some).map(\.id) == ["x"])
        _ = [SceneRestorationBehavior.automatic, .disabled]
        _ = [WindowManagerRole.associated, .automatic, .principal]
    }

    @Test func smallConformances() {
        let placements: Set<ContainerBackgroundPlacement> = [.navigation, .tabView, .navigation]
        #expect(placements.count == 2)
        let press = KeyPress(phase: [.down, .up], key: KeyEquivalent("a"), characters: "a", modifiers: [])
        #expect(press.phase.debugDescription == "[.down, .up]")
        #expect(press.debugDescription.hasPrefix("KeyPress(phase: [.down, .up], key: \"a\""))
    }

    @Test func viewModifiersAccepted() {
        let runtime = Runtime()
        runtime.mount(Color.red
            .handlesExternalEvents(preferring: ["a"], allowing: ["*"])
            .frame(width: 20, height: 20))
        runtime.layout(in: CGSize(width: 100, height: 100))
        let hidden = Color.red.toolbarVisibility(.hidden, for: .windowToolbar)
        #expect((hidden as? ModifiedContent<Color, _ToolbarVisibilityModifier>)?.modifier.visibility == .hidden)
        // Accepted without effect: the view is unchanged.
        let url = URL(fileURLWithPath: "/notes.txt")
        #expect(Color.red.navigationDocument(url) as? Color == .red)
        #expect(Color.red.navigationDocument("notes", preview: SharePreview("Notes")) as? Color == .red)
        #expect(Color.red.handGestureShortcut(.primaryAction) as? Color == .red)
        let otherBar = Color.red.toolbarVisibility(.hidden, for: .bottomBar)
        #expect((otherBar as? ModifiedContent<Color, _ToolbarVisibilityModifier>)?.modifier.visibility == .automatic)
    }
}
#endif
