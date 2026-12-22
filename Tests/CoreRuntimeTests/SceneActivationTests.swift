// Scene activation requests: UIKit's for a role or a session, and SwiftUI's for a hosting scene
// delegate's scenes (SwiftUIWebUIKit's HostingSceneDelegate.swift), which open as windows of
// the app's SwiftUI host.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebUIKit
import UIKitWebCore

#if !os(WASI)
@Suite @MainActor struct SceneActivationTests {
    struct Note: Codable, Hashable { var text: String }

    final class Hosting: UIHostingSceneDelegate {
        init() {}
        static var rootScene: some Scene {
            WindowGroup(id: "main") { Text("Main") }
            Window("Inspector", id: "inspector") { Color.red.frame(width: 100, height: 60) }
            WindowGroup("Note", id: "note", for: Note.self) { note in Text(note.wrappedValue?.text ?? "empty") }
            Settings { Color.blue }
        }
    }

    @Test func uikitRequestsForANewSceneFailOnTheOneSceneHost() {
        var errors: [UISceneError.Code] = []
        UIApplication.shared.activateSceneSession(for: UISceneSessionActivationRequest(role: .windowApplication)) { error in
            errors.append((error as? UISceneError)?.code ?? .requestDenied)
        }
        #expect(errors == [.multipleScenesNotSupported])

        let open = UIKitScene.shared.windowScene.session
        let again = UISceneSessionActivationRequest(session: open)
        #expect(again.role == open.role && again.session === open)
        UIApplication.shared.activateSceneSession(for: again) { _ in errors.append(.requestDenied) }
        #expect(errors.count == 1, "the open session is already active")

        let options = UIWindowScene.ActivationRequestOptions()
        options.preferredPresentationStyle = .prominent
        let a = UISceneSessionActivationRequest(role: .windowApplication, options: options)
        #expect(a == UISceneSessionActivationRequest(role: .windowApplication, options: options))
        #expect(a != UISceneSessionActivationRequest(role: .windowApplication))
        #expect(Set([a, a, again]).count == 2)
    }

    @Test func hostingRequestsPickTheDelegatesScenes() {
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self) != nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "inspector") != nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "missing") == nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, value: Note(text: "hi")) != nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, value: 3) == nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "note", value: Note(text: "hi")) != nil)
        #expect(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "inspector", value: Note(text: "hi")) == nil)
        #expect(UISceneSessionActivationRequest._hostingScene(Hosting.self, id: nil, valueType: nil)?.id == "main")
    }

    @Test func hostingRequestsOpenWindowsInTheAppsHost() throws {
        UIKitScene.shared.removeAllWindows()
        let request = try #require(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "note", value: Note(text: "hi")))
        var failed = 0
        UIApplication.shared.activateSceneSession(for: request) { _ in failed += 1 }
        #expect(failed == 1, "without a SwiftUI window host there is no second scene to open")

        let runtime = Runtime()
        runtime.installWindows([])
        runtime.mount(Text("Main"))
        _SwiftUISceneWindow.install(for: runtime)
        defer { UIKitScene.shared.removeAllWindows() }
        UIApplication.shared.activateSceneSession(for: request) { _ in failed += 1 }
        #expect(failed == 1 && runtime.openWindowCount == 1)
        UIApplication.shared.activateSceneSession(for: request) { _ in failed += 1 }
        #expect(runtime.openWindowCount == 1, "the same scene and value come forward")
        let inspector = try #require(UISceneSessionActivationRequest(hostingDelegateClass: Hosting.self, id: "inspector"))
        UIApplication.shared.activateSceneSession(for: inspector)
        #expect(runtime.openWindowCount == 2)
    }
}
#endif
