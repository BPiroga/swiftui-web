// Writing an asset out as a new movie file: `AVAssetExportSession`, which apps use to shrink a
// picked video before uploading it (IceCubes' status editor exports at a 1280x720 or 1920x1080
// preset to an `.mp4`). A page cannot re-encode a movie, so the samples are written as they are,
// whatever the preset, in the container the export asks for: QuickTime and MPEG-4 files share one
// box structure, and MovieContainer.swift re-labels a movie as the requested kind. An .m4a file,
// or an export with `AVAssetExportPresetAppleM4A`, keeps only the movie's sound tracks.
//
// Failures, as Apple's export reports them: bytes that are not such a movie fail with
// `fileFormatNotRecognized`; a kind outside `supportedFileTypes` (an audio file from a movie
// with no sound, the M4A preset to anything but .m4a), or an asset this app can't read as a
// file (a web URL, or the bytes a resource loader answers with), with
// `operationNotSupportedForAsset`; and an output file that already exists with
// `fileAlreadyExists`. Nothing is written when an export fails.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

public let AVAssetExportPresetLowQuality = "AVAssetExportPresetLowQuality"
public let AVAssetExportPresetMediumQuality = "AVAssetExportPresetMediumQuality"
public let AVAssetExportPresetHighestQuality = "AVAssetExportPresetHighestQuality"
public let AVAssetExportPresetHEVCHighestQuality = "AVAssetExportPresetHEVCHighestQuality"
public let AVAssetExportPreset640x480 = "AVAssetExportPreset640x480"
public let AVAssetExportPreset960x540 = "AVAssetExportPreset960x540"
public let AVAssetExportPreset1280x720 = "AVAssetExportPreset1280x720"
public let AVAssetExportPreset1920x1080 = "AVAssetExportPreset1920x1080"
public let AVAssetExportPreset3840x2160 = "AVAssetExportPreset3840x2160"
public let AVAssetExportPresetHEVC1920x1080 = "AVAssetExportPresetHEVC1920x1080"
public let AVAssetExportPresetHEVC3840x2160 = "AVAssetExportPresetHEVC3840x2160"
public let AVAssetExportPresetAppleM4A = "AVAssetExportPresetAppleM4A"
public let AVAssetExportPresetPassthrough = "AVAssetExportPresetPassthrough"

/// Writes an asset to a file.
open class AVAssetExportSession: NSObject, @unchecked Sendable {
    /// Where an export is.
    public enum Status: Int, Sendable {
        case unknown = 0, waiting, exporting, completed, failed, cancelled
    }

    /// Every preset a session can be made with.
    public static func allExportPresets() -> [String] {
        [AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality, AVAssetExportPresetHighestQuality,
         AVAssetExportPresetHEVCHighestQuality, AVAssetExportPreset640x480, AVAssetExportPreset960x540,
         AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160,
         AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetAppleM4A,
         AVAssetExportPresetPassthrough]
    }

    /// The presets an asset can be exported with (every one: the bytes are written as they are).
    public static func exportPresets(compatibleWith asset: AVAsset) -> [String] { allExportPresets() }

    public let asset: AVAsset
    public let presetName: String
    /// Where the movie is written.
    open var outputURL: URL?
    /// The file's format: the movie is written as this kind (with none set, as it is).
    open var outputFileType: AVFileType?
    /// Whether the movie is arranged for streaming (kept, as the bytes are the asset's own).
    open var shouldOptimizeForNetworkUse = false
    /// The formats an export can write: the QuickTime and MPEG-4 kinds for a movie in either
    /// (.m4a only when it has sound, and only .m4a with the M4A preset), and none for anything
    /// else (a page converts containers, not codecs).
    open var supportedFileTypes: [AVFileType] {
        guard let bytes = assetBytes(), MovieContainer.recognizes(bytes) else { return [] }
        let hasSound = (try? MovieContainer.keepingSoundOnly(bytes)) != nil
        if presetName == AVAssetExportPresetAppleM4A { return hasSound ? [.m4a] : [] }
        return hasSound ? [.mov, .mp4, .m4v, .m4a] : [.mov, .mp4, .m4v]
    }

    open private(set) var status: Status = .unknown
    /// Why the export failed, once it has.
    open private(set) var error: (any Error)?
    /// How much of the export is done, from 0 to 1.
    open private(set) var progress: Float = 0

    public init?(asset: AVAsset, presetName: String) {
        guard Self.allExportPresets().contains(presetName) else { return nil }
        self.asset = asset
        self.presetName = presetName
        super.init()
    }

    /// Writes the movie to `outputURL`, then calls `handler` (once `status` is `.completed`,
    /// `.failed` or `.cancelled`).
    open func exportAsynchronously(completionHandler handler: @escaping @Sendable () -> Void) {
        Task {
            await export()
            handler()
        }
    }

    /// Writes the movie to `outputURL`; `status` and `error` say how it went.
    open func export() async {
        guard status != .cancelled else { return }
        status = .exporting
        do {
            guard let outputURL else { throw AVError(.unknown) }
            try write(to: outputURL)
            progress = 1
            status = .completed
        } catch {
            self.error = error
            status = .failed
        }
    }

    /// Writes the movie to `url` as `fileType`, throwing why it could not.
    open func export(to url: URL, as fileType: AVFileType) async throws {
        outputURL = url
        outputFileType = fileType
        await export()
        if status == .cancelled { throw CancellationError() }
        if let error { throw error }
    }

    /// Stops an export that has not finished; it ends as cancelled.
    open func cancelExport() {
        guard status != .completed, status != .failed else { return }
        status = .cancelled
    }

    private func write(to url: URL) throws {
        guard url.isFileURL else { throw AVError(.operationNotSupportedForAsset) }
        if FileManager.default.fileExists(atPath: url.path) { throw AVError(.fileAlreadyExists) }
        guard let bytes = assetBytes() else { throw AVError(.operationNotSupportedForAsset) }
        var written = bytes
        if presetName == AVAssetExportPresetAppleM4A, outputFileType != .m4a {
            throw AVError(.operationNotSupportedForAsset)
        }
        if let outputFileType {
            do throws(MovieContainer.Failure) {
                written = try MovieContainer.relabel(bytes, as: outputFileType, audioOnly: presetName == AVAssetExportPresetAppleM4A)
            } catch {
                throw AVError(error == .notAMovie ? .fileFormatNotRecognized : .operationNotSupportedForAsset)
            }
        }
        try Data(written).write(to: url)
    }

    /// The asset's bytes, when it is a file this app can read.
    private func assetBytes() -> [UInt8]? {
        guard asset.url.isFileURL, let data = try? Data(contentsOf: asset.url) else { return nil }
        return [UInt8](data)
    }
}
