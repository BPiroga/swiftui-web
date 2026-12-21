// AVPlayerViewController for UIKit code and `UIViewControllerRepresentable` wrappers: its view
// hosts a `VideoPlayer` for the controller's player, so playback is the host's `<video>` element
// as in SwiftUI. Picture in picture and full-screen presentation are accepted and not shown.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import AVFoundation

/// Methods a player view controller calls on its delegate; each has a do-nothing default.
@MainActor
public protocol AVPlayerViewControllerDelegate: AnyObject {
    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerWillStopPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController)
    func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool
    /// Restores the app's interface when picture in picture stops: true once it is restored.
    func playerViewControllerRestoreUserInterfaceForPictureInPictureStop(_ playerViewController: AVPlayerViewController) async -> Bool
    /// Restores the app's interface when full screen ends: true once it is restored.
    func playerViewControllerRestoreUserInterfaceForFullScreenExit(_ playerViewController: AVPlayerViewController) async -> Bool
}

extension AVPlayerViewControllerDelegate {
    public func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerWillStopPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {}
    public func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool { true }
    public func playerViewControllerRestoreUserInterfaceForPictureInPictureStop(_ playerViewController: AVPlayerViewController) async -> Bool { true }
    public func playerViewControllerRestoreUserInterfaceForFullScreenExit(_ playerViewController: AVPlayerViewController) async -> Bool { true }
}

/// A view controller that displays content from a player and presents a native user interface
/// to control playback.
@MainActor
open class AVPlayerViewController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        super.init(nibName: nibName, bundle: bundle)
    }

    open var player: AVPlayer? {
        didSet {
            if let selectedSpeed { player?.defaultRate = selectedSpeed.rate }
            applyPlayer()
        }
    }
    open var showsPlaybackControls = true {
        didSet { applyPlayer() }
    }
    open var videoGravity: AVLayerVideoGravity = .resizeAspect
    open var allowsPictureInPicturePlayback = true
    open var canStartPictureInPictureAutomaticallyFromInline = false
    open var entersFullScreenWhenPlaybackBegins = false
    open var exitsFullScreenWhenPlaybackEnds = false
    open var updatesNowPlayingInfoCenter = true
    open var showsTimecodes = false
    open var requiresLinearPlayback = false
    open weak var delegate: AVPlayerViewControllerDelegate?
    /// Overlay views are kept and not drawn over the video yet.
    open private(set) lazy var contentOverlayView: UIView? = UIView(frame: .zero)
    open var isReadyForDisplay: Bool { player?.currentItem != nil }
    /// The video's rectangle in the view: the view's bounds, as the picture's size isn't known.
    open var videoBounds: CGRect { viewIfLoaded?.bounds ?? .zero }
    /// Accepted for the frames the controller would hand out (the host's element draws them).
    open var pixelBufferAttributes: [String: Any]?
    /// The speeds the speed menu offers.
    open var speeds: [AVPlaybackSpeed] = AVPlaybackSpeed.systemDefaultSpeeds
    /// The speed chosen in the speed menu, or with `selectSpeed(_:)`.
    open private(set) var selectedSpeed: AVPlaybackSpeed?
    /// Whether a paused frame is analysed for text and subjects: kept, nothing analyses here.
    open var allowsVideoFrameAnalysis = true
    open var videoFrameAnalysisTypes: AVVideoFrameAnalysisType = .default
    open var preferredDisplayDynamicRange: AVDisplayDynamicRange = .automatic
    /// Turns Visual Look Up on and off for the paused frame (nothing to look up on the web).
    open private(set) lazy var toggleLookupAction = UIAction(title: "Look Up") { _ in }

    /// Plays at `speed` from now on: `play()` and resuming start at it, and a playing player
    /// changes to it at once. A speed the menu doesn't offer (not in `speeds`, by instance or
    /// rate) is ignored.
    open func selectSpeed(_ speed: AVPlaybackSpeed) {
        guard speeds.contains(where: { $0 === speed || $0.rate == speed.rate }) else { return }
        selectedSpeed = speed
        guard let player else { return }
        player.defaultRate = speed.rate
        if player.rate != 0 { player.rate = speed.rate }
    }

    private var hosting: UIHostingController<AnyView>?

    override open func viewDidLoad() {
        super.viewDidLoad()
        let hosting = UIHostingController(rootView: content)
        addChild(hosting)
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
        self.hosting = hosting
    }

    private var content: AnyView {
        if let player { AnyView(VideoPlayer(player: player)) } else { AnyView(Color.black) }
    }

    private func applyPlayer() {
        player?.showsControls = showsPlaybackControls
        hosting?.rootView = content
    }
}
