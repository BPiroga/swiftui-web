import SwiftUIWebCore
#if os(WASI)
import JavaScriptEventLoop
import JavaScriptKit
import UIKitWebCore
@_exported import WebGraphicsCanvas

/// A SwiftUI `Runtime` in the browser: the substrate's `CanvasSceneHost` (decision 0014) with the
/// runtime as its scene, the window background and chrome painted, links and share sheets wired
/// to the page, and the platform look chosen from the page's pointer (iOS on a touch device,
/// macOS elsewhere; `Docs/elements/iOS.md`) unless the page forces one.
@MainActor
public final class CanvasHost {
    public let runtime = Runtime()
    public let host: CanvasSceneHost

    /// Installs the JavaScript event loop, creates a host in `#app` (or `<body>`) and mounts.
    /// The platform hosts (audio, notifications, location, fetch, storage) are installed before `windows`
    /// is read: reading it makes the `App` value, whose delegate may already open its model
    /// container (Countries' AppEnvironment.bootstrap, decision 0021).
    public static func launch(windows: @autoclosure @MainActor () -> [_WindowDescriptor] = [], _ root: @escaping @MainActor () -> AnyView) {
        JavaScriptEventLoop.installGlobalExecutor()
        MediaHost.install()
        SpeechHost.install()
        NotificationsHost.install()
        GeolocationHost.install()
        MotionHost.install()
        TranslationHost.install()
        NowPlayingHost.install()
        CaptureHost.install()
        NetworkHost.install()
        DataHost.install()
        SecurityHost.install()
        RegexHost.install()
        AuthenticationHost.install()
        let host = CanvasHost()
        KeyboardHost.install()
        let windows = windows()
        // Open windows are remembered in localStorage and reopened on the next load (sw-windows).
        if let storage = JSObject.global.localStorage.object {
            host.runtime.windowStateStore = (get: { storage.getItem?("swiftuiweb.windows").string },
                                             set: { _ = storage.setItem?("swiftuiweb.windows", $0) })
        }
        // Documents open through a file input and save as downloads (sw-windows).
        host.runtime.documentOpenHandler = { [weak host] types, completion in host?.host.openFile(extensions: types.compactMap(\.preferredFilenameExtension), completion: completion) }
        host.runtime.documentSaveHandler = { [weak host] data, name, _, _ in host?.host.download(Array(data), name: name); return nil }
        host.runtime.installWindows(windows)
        host.mount(root())
        // An app-level `@StateObject` or `@State` change re-reads the app's body (decision 0021).
        _appRemount = (host.runtime, { [weak host] in host?.mount(root()) })
        _appDidMount?(host.runtime)
        host.runtime.restoreWindows()
        retained = host
    }

    nonisolated(unsafe) private static var retained: CanvasHost?

    public init() {
        runtime.paintsWindowBackground = true
        runtime.paintsWindowChrome = true
        host = CanvasSceneHost(scene: runtime)
        switch host.requestedPlatform {
        case "ios": runtime.hostPlatformProfile = .iOS
        case "macos": runtime.hostPlatformProfile = .macOS
        default: runtime.hostPlatformProfile = host.hasCoarsePointer ? .iOS : .macOS
        }
        runtime.animatesMotion = true
        // The device's safe area, asked for by the page (`data-safe-top`, `data-safe-bottom`).
        if let data = JSObject.global.document.object?.getElementById?("app").object?.dataset.object {
            runtime.safeAreaInsets = EdgeInsets(top: CGFloat(Double(data.safeTop.string ?? "") ?? 0), leading: 0,
                                                bottom: CGFloat(Double(data.safeBottom.string ?? "") ?? 0), trailing: 0)
            // With a notch or an island the bars and sheets are an iPhone 17's; a page shown on a
            // phone, where the browser keeps the safe area to itself, asks with `data-device`.
            if runtime.hostPlatformProfile.isIOS, runtime.safeAreaInsets.top > 20 || data.device.string == "iphone" { runtime.hostPlatformProfile = .iPhone }
        }
        // Links open in a new tab; share links use Web Share where the browser offers it.
        let host = self.host
        OpenURLAction.systemHandler = { url in host.openURL(url.absoluteString) }
        // `UIApplication.shared.open` from a SwiftUI app reaches the same tab (decision 0021).
        UIKitScene.shared.openURL = { url in host.openURL(url) }
        ShareAction.systemHandler = { request in host.share(items: request.strings, subject: request.subject, message: request.message, files: request.files) }
    }

    /// Mounts (or replaces) the root view and schedules a frame.
    public func mount(_ view: AnyView) {
        runtime.mount(view)
        host.invalidate()
    }
}

#else
/// The canvas host exists only on wasm; this keeps the module importable elsewhere.
public enum SwiftUIWebCanvas {}
#endif
