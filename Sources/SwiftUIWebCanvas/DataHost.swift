// The browser behind SwiftData's stores (decision 0021, pf-swiftdata): a container that is not
// in-memory-only keeps its rows in localStorage under `swiftuiweb.swiftdata.<name>` — one JSON
// document per store, written at every save, read when a container of that name opens. The
// page's origin bounds it as it bounds every localStorage key.
//
// Storage can be refused at any step: reading `window.localStorage` throws a SecurityError when
// the page is denied storage (a sandboxed frame, blocked site data), `getItem` can throw the
// same, `setItem` throws when the origin's quota is spent. Each is caught in JavaScript and
// comes back as a Swift error — a persistent container then fails to open
// (`storageUnavailable`) or the save fails (`saveFailed`), as the app would see an unwritable
// store on a device; nothing traps and nothing stands in for the storage.
#if os(WASI)
import JavaScriptKit
import SwiftDataHost

@MainActor
enum DataHost {
    static let prefix = "swiftuiweb.swiftdata."

    /// What the browser said when it refused storage.
    struct StorageError: Error, CustomStringConvertible {
        let description: String
    }

    /// `op(key, value)`: "get", "set" or "remove" on localStorage, every exception returned as
    /// `{ error: "<message>" }` rather than thrown into the wasm caller.
    private static let op: JSObject? = {
        guard let make = JSObject.global.Function.function else { return nil }
        let body = """
        try {
          var s = window.localStorage;
          if (!s) return { error: "no localStorage" };
          if (op === "get") { var v = s.getItem(key); return { value: v === null ? undefined : v }; }
          if (op === "set") { s.setItem(key, value); return {}; }
          s.removeItem(key); return {};
        } catch (e) { return { error: String(e) }; }
        """
        return try? make.throws.new("op", "key", "value", body)
    }()

    private static func run(_ what: String, _ key: String, _ value: String? = nil) throws -> String? {
        guard let op else { throw StorageError(description: "no Function constructor") }
        let result = op(what, key, value.map { JSValue.string($0) } ?? .undefined).object
        if let error = result?.error.string { throw StorageError(description: error) }
        return result?.value.string
    }

    /// The writes waiting for the page to be idle, and the closures the browser calls.
    private static var waiting: [() -> Void] = []
    private static var timer: JSClosure?
    private static var leaving: JSClosure?

    private static func writeWaiting() {
        let writes = waiting
        waiting = []
        for write in writes { write() }
    }

    private static func later(_ write: @escaping () -> Void) {
        waiting.append(write)
        guard waiting.count == 1, let timer else { return }
        _ = JSObject.global.setTimeout?(timer, 700)
    }

    static func install() {
        timer = JSClosure { _ in MainActor.assumeIsolated { writeWaiting() }; return .undefined }
        let leaving = JSClosure { _ in MainActor.assumeIsolated { writeWaiting() }; return .undefined }
        self.leaving = leaving
        if let document = JSObject.global.document.object { _ = document.addEventListener?("visibilitychange", leaving) }
        _ = JSObject.global.addEventListener?("pagehide", leaving)
        _SwiftDataHost.later = { write in MainActor.assumeIsolated { later(write) } }
        _SwiftDataHost.store = (
            load: { name in try run("get", prefix + name) },
            save: { name, json in
                if let json { _ = try run("set", prefix + name, json) } else { _ = try run("remove", prefix + name) }
            }
        )
    }
}
#endif
