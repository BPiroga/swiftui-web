// The browser's Media Session as MediaPlayer's Now Playing and remote command centres use it:
// the hook SwiftUIWebCanvas installs (NowPlayingHost.swift) and MediaPlayer calls. A module of
// its own, depending on nothing, so installing the hook links only this into an app that never
// touches MediaPlayer (decision 0006).

public enum _MediaPlayerHost {
    /// The actions a page's media session takes, in the browser's own names.
    public static let actions = ["play", "pause", "stop", "nexttrack", "previoustrack",
                                 "seekforward", "seekbackward", "seekto"]

    /// Shows what is playing in the browser's media controls (a phone's lock screen, a
    /// keyboard's media keys, the browser's own panel); all nil clears it.
    nonisolated(unsafe) public static var setMetadata: ((_ title: String?, _ artist: String?, _ album: String?) -> Void)?
    /// "none", "paused" or "playing".
    nonisolated(unsafe) public static var setPlaybackState: ((_ state: String) -> Void)?
    /// The item's length, the time played and the rate, in seconds; a duration of nil clears it.
    nonisolated(unsafe) public static var setPosition: ((_ duration: Double?, _ position: Double, _ rate: Double) -> Void)?
    /// Answers one of `actions` with the handler, or stops answering it (nil). The handler
    /// gets the seek offset (`seekforward`, `seekbackward`) or seek time (`seekto`) the
    /// browser gave, in seconds.
    nonisolated(unsafe) public static var setAction: ((_ action: String, _ handler: ((_ seekOffset: Double?, _ seekTime: Double?) -> Void)?) -> Void)?
}
