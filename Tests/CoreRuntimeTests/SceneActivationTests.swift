// Scene activation requests: UIKit's for a role or a session, and SwiftUI's for a hosting scene
// delegate's scenes (SwiftUIWebUIKit's HostingSceneDelegate.swift), which open as windows of
// the app's SwiftUI host.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebUIKit
import UIKitWebCore
import Foundation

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

    /// A hosting delegate that records its instances and their scenes' lifecycle.
    final class Lifecycle: NSObject, UIHostingSceneDelegate {
        nonisolated(unsafe) static var log: [String] = []
        nonisolated(unsafe) static var instances = 0
        let number: Int
        override init() {
            Self.instances += 1
            number = Self.instances
            super.init()
        }
        static var rootScene: some Scene {
            WindowGroup(id: "inspector") { Text("Inspector") }
            WindowGroup(for: String.self) { value in Text(value.wrappedValue ?? "") }
        }
        func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
            Self.log.append("\(number) connect")
        }
        func sceneWillEnterForeground(_ scene: UIScene) { Self.log.append("\(number) foreground") }
        func sceneDidBecomeActive(_ scene: UIScene) { Self.log.append("\(number) active") }
        func sceneWillResignActive(_ scene: UIScene) { Self.log.append("\(number) resign") }
        func sceneDidEnterBackground(_ scene: UIScene) { Self.log.append("\(number) background") }
        func sceneDidDisconnect(_ scene: UIScene) { Self.log.append("\(number) disconnect") }
    }

    /// Activating a hosting delegate's scene makes an instance of the delegate class, whose
    /// scene connects, enters the foreground and becomes active, and disconnects when its window
    /// closes; a window brought forward again makes no second delegate.
    @Test func hostingActivationsConnectANewDelegate() throws {
        UIKitScene.shared.removeAllWindows()
        Lifecycle.log = []
        Lifecycle.instances = 0
        let runtime = Runtime()
        runtime.installWindows([])
        runtime.mount(Text("Main"))
        _SwiftUISceneWindow.install(for: runtime)
        defer { UIKitScene.shared.removeAllWindows() }
        UIKitScene.shared.hostIsVisible = true
        UIKitScene.shared.hostIsFocused = true
        let request = try #require(UISceneSessionActivationRequest(hostingDelegateClass: Lifecycle.self, id: "inspector"))
        UIApplication.shared.activateSceneSession(for: request)
        #expect(Lifecycle.instances == 1)
        #expect(Lifecycle.log == ["1 connect", "1 foreground", "1 active"])
        #expect(UIApplication.shared.connectedScenes.count == 2 && UIApplication.shared.openSessions.count == 2)
        let hosted = try #require(UIKitScene.shared.hostedScenes.first?.scene)
        #expect(hosted.activationState == .foregroundActive && hosted.delegate is Lifecycle)

        UIApplication.shared.activateSceneSession(for: request)
        #expect(Lifecycle.instances == 1 && runtime.openWindowCount == 1, "the open window comes forward")

        runtime.closeWindow(identity: try #require(runtime.openWindows.first?.identity))
        #expect(Lifecycle.log.suffix(3) == ["1 resign", "1 background", "1 disconnect"])
        #expect(hosted.activationState == .unattached && UIApplication.shared.connectedScenes.count == 1)
    }

    /// An unnamed value group's activations bring the window for the same value forward, as
    /// SwiftUI's own `openWindow(value:)` and restoration do.
    @Test func valueActivationsOfAnUnnamedGroupReuseTheirWindow() throws {
        UIKitScene.shared.removeAllWindows()
        let runtime = Runtime()
        runtime.installWindows([])
        runtime.mount(Text("Main"))
        _SwiftUISceneWindow.install(for: runtime)
        defer { UIKitScene.shared.removeAllWindows() }
        for value in ["x", "x", "y"] {
            let request = try #require(UISceneSessionActivationRequest(hostingDelegateClass: Lifecycle.self, value: value))
            UIApplication.shared.activateSceneSession(for: request)
        }
        #expect(runtime.openWindowCount == 2)
        while let window = runtime.openWindows.first { runtime.closeWindow(identity: window.identity) }
        #expect(UIKitScene.shared.hostedScenes.isEmpty)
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
