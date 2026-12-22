// Members OldOS calls: times in order, text a formatter writes, a map delegate's renderer of no
// overlay, the microphone data sources its voice memos look through, and a camera frame as a
// Core Image image, the session's output volume, observed by key path, a script evaluated in
// the page's content world, and a colour that tiles an image.
import Testing
import SwiftUI
import SwiftUIWebCore
import AVFoundation
import MapKit
import WebKit
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#if !canImport(CoreGraphics) || os(WASI)
import WebGraphics
import WebCoreImage
#endif

@Suite @MainActor struct OldOSMembersTests {
    @Test func aScriptInTheContentWorldIsRefusedAsAnyOtherIs() async {
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        // OldOS's keyboard asks the page for its focused field in the page's world.
        webView.evaluateJavaScript("document.activeElement", in: nil, in: .page) { _ in }
        await #expect(throws: (any Error).self) {
            try await webView.evaluateJavaScript("document.activeElement", in: nil, in: .page)
        }
    }

    @Test func aPatternColourKeepsItsImage() {
        let tile = UIImage(systemName: "square.fill")!
        let pattern = UIColor(patternImage: tile)
        #expect(pattern.patternImage === tile)
        #expect(UIColor.red.patternImage == nil)
    }

    @Test func timesAreInOrder() {
        let half = CMTime(value: 1, timescale: 2), one = CMTime(seconds: 1)
        #expect(half < one && one > half)
        // CMTimeCompare puts an invalid time after every other, positive infinity included.
        #expect(half < CMTime.invalid && CMTime.positiveInfinity < CMTime.invalid && !(CMTime.invalid < half))
        #expect(CMTimeCompare(CMTime.invalid, CMTime.positiveInfinity) == 1 && CMTimeCompare(CMTime.invalid, CMTime.invalid) == 0)
        #expect(CMTimeMinimum(CMTime.invalid, half) == half && CMTimeMaximum(CMTime.invalid, half) == CMTime.invalid)
        #expect(CMTimeCompare(half, one) == -1 && CMTimeCompare(one, CMTime(value: 600, timescale: 600)) == 0
                && CMTimeCompare(one, half) == 1)
        #expect(CMTimeMaximum(half, one) == one && CMTimeMinimum(half, one) == half)
    }

    @Test func aFormatterWritesTheText() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let date = Date(timeIntervalSince1970: 1_775_000_000)
        let written = formatter.string(from: date)
        #expect(written.count == 10)
        #expect(Text(date, formatter: formatter).resolvedString == written)
        let key: LocalizedStringKey = "Edited \(date, formatter: formatter)"
        #expect(Text(key).resolvedString == "Edited \(written)")
    }

    @Test func aRendererOfNoOverlayDrawsAnEmptyLine() {
        let renderer = MKOverlayRenderer()
        #expect((renderer.overlay as? MKPolyline)?.pointCount == 0)
        #expect(MKPolylineRenderer().polyline?.pointCount == 0)
    }

    @Test func theBrowsersMicrophoneHasNoDataSourceToFace() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord)
        let mic = try #require(session.availableInputs?.first { $0.portType == .builtInMic })
        #expect(mic.dataSources?.first(where: { $0.orientation == .back }) == nil)
        #expect(AVAudioSession.Orientation.back.rawValue == "Back" && AVAudioSession.PolarPattern.cardioid != .omnidirectional)
        try session.setCategory(.playback)
    }

    #if os(WASI)
    /// OldOS's volume overlay observes the session's output volume by key path.
    @Test func theSessionsOutputVolumeIsObservable() {
        var volumes: [Float] = []
        let observation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.initial, .new]) { _, change in
            volumes.append(change.newValue ?? -1)
        }
        #expect(volumes == [1])
        observation.invalidate()
    }
    #endif

    #if !canImport(CoreGraphics) || os(WASI)
    @Test func aCameraFrameBecomesAnImageInItsColors() throws {
        // One red and one blue pixel, stored blue-green-red-alpha as the web camera delivers them.
        let frame = CVPixelBuffer(width: 2, height: 1, bytes: [0, 0, 255, 255, 255, 0, 0, 255])
        let image = CIImage(cvPixelBuffer: frame)
        #expect(image.extent.size == CGSize(width: 2, height: 1))
        let content = try #require(image.cgImage?._content)
        guard case .bitmap(let bitmap) = content else { Issue.record("not a bitmap"); return }
        #expect(bitmap.pixels == [255, 0, 0, 255, 0, 0, 255, 255])
        let argb = CVPixelBuffer(width: 1, height: 1, pixelFormatType: kCVPixelFormatType_32ARGB, bytes: [255, 10, 20, 30])
        guard case .bitmap(let other)? = CIImage(cvImageBuffer: argb, options: nil).cgImage?._content else {
            Issue.record("not a bitmap"); return
        }
        #expect(other.pixels == [10, 20, 30, 255])
    }
    #endif
}
