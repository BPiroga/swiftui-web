// The browser behind MediaPlayer's Now Playing and remote command centres: the Media Session
// API (`navigator.mediaSession`), which a phone shows on its lock screen and a computer answers
// from its media keys. A browser without it gets nothing, as a page that never set them.
#if os(WASI)
import MediaPlayerHost
import JavaScriptKit

@MainActor
enum NowPlayingHost {
    /// One closure per action, made once and kept: each looks up the app's current handler.
    nonisolated(unsafe) static var closures: [String: JSClosure] = [:]
    nonisolated(unsafe) static var handlers: [String: (Double?, Double?) -> Void] = [:]

    private static func function(_ a: String, _ b: String, _ c: String, _ body: String) -> JSObject? {
        guard let make = JSObject.global.Function.function else { return nil }
        return try? make.throws.new(a, b, c, body)
    }

    private static let metadata = function("t", "a", "b", """
        var s = navigator.mediaSession; if (!s) return;
        if (t === null && a === null && b === null) { s.metadata = null; return; }
        if (typeof MediaMetadata === 'undefined') return;
        s.metadata = new MediaMetadata({ title: t || '', artist: a || '', album: b || '' });
        """)
    private static let state = function("v", "_", "__", """
        var s = navigator.mediaSession; if (s) s.playbackState = v;
        """)
    private static let position = function("d", "p", "r", """
        var s = navigator.mediaSession; if (!s || !s.setPositionState) return;
        try {
          if (d === null || !(d > 0) || !isFinite(d)) { s.setPositionState(); return; }
          s.setPositionState({ duration: d, position: Math.min(Math.max(p, 0), d), playbackRate: r || 1 });
        } catch (e) {}
        """)
    private static let action = function("n", "h", "_", """
        var s = navigator.mediaSession; if (!s) return;
        var num = function (x) { return (typeof x === 'number' && isFinite(x)) ? x : null; };
        try {
          s.setActionHandler(n, h ? function (d) { h(num(d && d.seekOffset), num(d && d.seekTime)); } : null);
        } catch (e) {}
        """)

    private static func optional(_ string: String?) -> JSValue { string.map { JSValue.string($0) } ?? .null }

    static func install() {
        _MediaPlayerHost.setMetadata = { title, artist, album in
            _ = metadata?.callAsFunction(optional(title), optional(artist), optional(album))
        }
        _MediaPlayerHost.setPlaybackState = { value in
            _ = state?.callAsFunction(JSValue.string(value))
        }
        _MediaPlayerHost.setPosition = { duration, elapsed, rate in
            _ = position?.callAsFunction(duration.map { JSValue.number($0) } ?? .null, JSValue.number(elapsed), JSValue.number(rate))
        }
        _MediaPlayerHost.setAction = { name, handler in
            handlers[name] = handler
            guard let action else { return }
            guard handler != nil else { _ = action(JSValue.string(name), JSValue.null); return }
            let closure = closures[name] ?? JSClosure { (arguments: [JSValue]) -> JSValue in
                let offset = arguments.count > 0 ? arguments[0].number : nil
                let time = arguments.count > 1 ? arguments[1].number : nil
                MainActor.assumeIsolated { handlers[name]?(offset, time) }
                return .undefined
            }
            closures[name] = closure
            _ = action(JSValue.string(name), closure.jsValue)
        }
    }
}
#endif
