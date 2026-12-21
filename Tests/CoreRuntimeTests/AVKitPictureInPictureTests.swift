// Picture in picture, playback speeds, AirPlay's route picker, the input picker, route
// selection and capture events: AVKit's edges a page answers as a device without them.
#if !os(WASI)
import AVKit
import SwiftUI
import Testing

@MainActor private final class PiPWatcher: AVPictureInPictureControllerDelegate {
    var failures: [AVKitError.Code] = []
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error) {
        if let error = error as? AVKitError { failures.append(error.code) }
    }
}

@MainActor private final class SampleSource: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}
    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRangeMake(start: CMTime(value: 0, timescale: 1), duration: CMTime(value: 10, timescale: 1))
    }
    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool { true }
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
}

@MainActor
struct AVKitPictureInPictureTests {
    @Test func pictureInPictureIsUnsupportedAndStartsFail() {
        #expect(!AVPictureInPictureController.isPictureInPictureSupported())
        #expect(AVPictureInPictureController(playerLayer: AVPlayerLayer()) == nil)

        let source = SampleSource()
        let layer = AVSampleBufferDisplayLayer()
        let controller = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: layer, playbackDelegate: source))
        let watcher = PiPWatcher()
        controller.delegate = watcher
        #expect(controller.contentSource?.sampleBufferDisplayLayer === layer)
        #expect(controller.contentSource?.sampleBufferPlaybackDelegate === source)
        #expect(!controller.isPictureInPicturePossible)
        controller.startPictureInPicture()
        #expect(watcher.failures == [.pictureInPictureStartFailed])
        #expect(!controller.isPictureInPictureActive)
        #expect(AVKitError.errorDomain == "AVKitErrorDomain")
        #expect(AVKitError(.pictureInPictureStartFailed).errorCode == -1001)
    }

    @Test func aPlayerViewControllerOffersSpeeds() {
        #expect(AVPlaybackSpeed.systemDefaultSpeeds.map(\.rate) == [0.5, 1, 1.25, 1.5, 2])
        #expect(AVPlaybackSpeed.systemDefaultSpeeds.map(\.localizedNumericName) == ["0.5×", "1×", "1.25×", "1.5×", "2×"])

        let controller = AVPlayerViewController()
        controller.player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
        let fast = AVPlaybackSpeed(rate: 2, localizedName: "Fast")
        controller.selectSpeed(fast)
        #expect(controller.selectedSpeed === fast)
        #expect(controller.player?.rate == 0)   // paused players stay paused
        controller.player?.play()
        controller.selectSpeed(fast)
        #expect(controller.player?.rate == 2)
        #expect(controller.videoFrameAnalysisTypes == .default)
        #expect(controller.preferredDisplayDynamicRange == .automatic)
    }

    @Test func aSpeedChosenWhilePausedIsUsedOnPlayAndResume() throws {
        let controller = AVPlayerViewController()
        let player = AVPlayer(url: URL(string: "https://example.com/a.mp4")!)
        controller.player = player
        let double = try #require(controller.speeds.first { $0.rate == 2 })
        controller.selectSpeed(double)
        #expect(player.rate == 0)          // choosing doesn't start playback
        #expect(player.defaultRate == 2)
        player.play()
        #expect(player.rate == 2)
        player.pause()
        player.play()
        #expect(player.rate == 2)          // resuming keeps the speed

        controller.selectSpeed(AVPlaybackSpeed(rate: 3, localizedName: "3×"))
        #expect(controller.selectedSpeed === double)   // not offered: ignored
        #expect(player.rate == 2)

        let next = AVPlayer(url: URL(string: "https://example.com/b.mp4")!)
        controller.player = next
        next.play()
        #expect(next.rate == 2)            // a new player takes the chosen speed
        #expect(AVPlayer().defaultRate == 1)
    }

    @Test func pickersStayClosed() {
        let picker = AVInputPickerInteraction(audioSession: .sharedInstance())
        let view = UIView(frame: .zero)
        view.addInteraction(picker)
        picker.present()
        #expect(!picker.isPresented)
        #expect(picker.view === view)

        let routes = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        #expect(!routes.prioritizesVideoDevices)
        #expect(routes.activeTintColor === UIColor.systemBlue)

        var ran = false
        let capture = AVCaptureEventInteraction { _ in ran = true }
        #expect(capture.isEnabled)
        #expect(!ran)
        _ = Text("Shutter").onCameraCaptureEvent { _ in ran = true }
        #expect(!ran)
    }
}

struct AVKitRouteSelectionTests {
    @Test func routeSelectionPlaysLocally() async {
        let (play, route) = await AVAudioSession.sharedInstance().prepareRouteSelectionForPlayback()
        #expect(play && route == .local)
    }
}
#endif
