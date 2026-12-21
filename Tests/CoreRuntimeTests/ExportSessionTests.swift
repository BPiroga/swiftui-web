// Writing an asset out (AVFoundation's AVAssetExportSession), as IceCubes' status editor does
// before it uploads a video: the movie's samples go to the output file, whatever the preset, in
// the container asked for (a QuickTime movie exported as .mp4 is labelled MPEG-4, with its sample
// offsets moved if a label had to be added); bytes that aren't a movie, an output file that
// exists, or an asset that is not a file fail the export with AVFoundation's error; an unknown
// preset makes no session.
#if !os(WASI)
import AVFoundation
import Foundation
import Testing

@Suite struct ExportSessionTests {
    // MARK: Tiny movies: boxes of a 32-bit size, a four-letter type and their contents.

    private func box(_ type: String, _ payload: [UInt8]) -> [UInt8] {
        be32(UInt32(8 + payload.count)) + Array(type.utf8) + payload
    }
    private func be32(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: v >> (24 - 8 * UInt32($0))) } }
    private func ftyp(_ brands: [String]) -> [UInt8] {
        box("ftyp", Array(brands[0].utf8) + be32(0x200) + brands.flatMap { Array($0.utf8) })
    }
    /// A movie box with one track whose single chunk starts at `offset`.
    private func moov(chunkAt offset: UInt32) -> [UInt8] {
        let stco = box("stco", be32(0) + be32(1) + be32(offset))
        return box("moov", box("trak", box("mdia", box("minf", box("stbl", stco)))))
    }
    /// A QuickTime movie: `ftyp` (if `labelled`), `moov`, then `mdat` holding `samples`.
    private func quickTimeMovie(labelled: Bool, samples: [UInt8]) -> [UInt8] {
        let head = labelled ? ftyp(["qt  ", "qt  "]) : []
        let movieSize = moov(chunkAt: 0).count
        let chunk = UInt32(head.count + movieSize + 8)
        return head + moov(chunkAt: chunk) + box("mdat", samples)
    }
    private func chunkOffset(_ bytes: [UInt8]) -> Int {
        let stco = Array("stco".utf8)
        let at = (0...(bytes.count - 4)).first { Array(bytes[$0..<($0 + 4)]) == stco }!
        return bytes[(at + 12)..<(at + 16)].reduce(0) { $0 << 8 | Int($1) }
    }

    @Test func aQuickTimeMovieExportedAsMPEG4IsLabelledMPEG4() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let samples: [UInt8] = (0..<64).map { UInt8($0) }
        let source = quickTimeMovie(labelled: true, samples: samples)
        let movie = dir.appendingPathComponent("clip.mov")
        try Data(source).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPreset1280x720))
        #expect(session.supportedFileTypes.contains(.mp4))
        let output = dir.appendingPathComponent("out.mp4")
        try await session.export(to: output, as: .mp4)
        let written = [UInt8](try Data(contentsOf: output))
        #expect(written.count == source.count)
        #expect(String(decoding: written[4..<12], as: UTF8.self) == "ftypisom")   // MPEG-4's brand now
        #expect(!String(decoding: written[16..<24], as: UTF8.self).contains("qt"))
        #expect(Array(written[24...]) == Array(source[24...]))                 // samples and tables untouched
        let chunk = chunkOffset(written)
        #expect(Array(written[chunk..<(chunk + samples.count)]) == samples)
    }

    @Test func anOlderMovieWithNoLabelGetsOneAndItsOffsetsMove() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let samples: [UInt8] = (0..<40).map { UInt8(200 - $0) }
        let source = quickTimeMovie(labelled: false, samples: samples)
        let movie = dir.appendingPathComponent("old.mov")
        try Data(source).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPresetPassthrough))
        let output = dir.appendingPathComponent("old.mp4")
        try await session.export(to: output, as: .mp4)
        let written = [UInt8](try Data(contentsOf: output))
        #expect(String(decoding: written[4..<12], as: UTF8.self) == "ftypisom")
        let added = written.count - source.count
        #expect(added > 0)
        #expect(chunkOffset(written) == chunkOffset(source) + added)
        let chunk = chunkOffset(written)
        #expect(Array(written[chunk..<(chunk + samples.count)]) == samples)
    }

    /// A track box whose media handler is `handler` (`vide`, `soun`).
    private func track(_ handler: String, chunkAt offset: UInt32) -> [UInt8] {
        let hdlr = box("hdlr", be32(0) + be32(0) + Array(handler.utf8) + [UInt8](repeating: 0, count: 13))
        let stco = box("stco", be32(0) + be32(1) + be32(offset))
        return box("trak", box("mdia", hdlr + box("minf", box("stbl", stco))))
    }
    private func trackHandlers(_ bytes: [UInt8]) -> [String] {
        let hdlr = Array("hdlr".utf8)
        return (0...(bytes.count - 4)).filter { Array(bytes[$0..<($0 + 4)]) == hdlr }.map {
            String(decoding: bytes[($0 + 12)..<($0 + 16)], as: UTF8.self)
        }
    }

    @Test func anAudioExportKeepsOnlyTheSound() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let head = ftyp(["qt  ", "qt  "])
        let tracks = track("vide", chunkAt: 0) + track("soun", chunkAt: 0)
        let samplesAt = UInt32(head.count + 8 + tracks.count + 8)
        let movieBox = box("moov", track("vide", chunkAt: samplesAt) + track("soun", chunkAt: samplesAt + 4))
        let source = head + movieBox + box("mdat", [9, 9, 9, 9, 7, 7, 7, 7])
        let movie = dir.appendingPathComponent("talk.mov")
        try Data(source).write(to: movie)

        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPresetAppleM4A))
        #expect(session.supportedFileTypes == [.m4a])
        let output = dir.appendingPathComponent("talk.m4a")
        try await session.export(to: output, as: .m4a)
        let written = [UInt8](try Data(contentsOf: output))
        #expect(written.count == source.count)
        #expect(String(decoding: written[4..<12], as: UTF8.self) == "ftypM4A ")
        #expect(trackHandlers(written) == ["vide", "soun"])        // the video track's box is still there…
        let traks = (0...(written.count - 4)).filter { Array(written[$0..<($0 + 4)]) == Array("trak".utf8) }
        #expect(traks.count == 1)                                   // …but only the sound is a track now
        #expect(String(decoding: written[(traks[0] + 4 + 8 + 8 + 8)..<(traks[0] + 4 + 8 + 8 + 12)], as: UTF8.self) == "soun")

        // The M4A preset writes only .m4a files.
        let wrongKind = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPresetAppleM4A))
        await #expect(throws: AVError.self) { try await wrongKind.export(to: dir.appendingPathComponent("talk.mp4"), as: .mp4) }
        #expect((wrongKind.error as? AVError)?.code == .operationNotSupportedForAsset)

        // A silent movie can't be an audio file.
        let silent = dir.appendingPathComponent("silent.mov")
        try Data(head + box("moov", track("vide", chunkAt: 0)) + box("mdat", [1])).write(to: silent)
        let mute = try #require(AVAssetExportSession(asset: AVURLAsset(url: silent), presetName: AVAssetExportPresetPassthrough))
        #expect(!mute.supportedFileTypes.contains(.m4a))
        #expect(mute.supportedFileTypes.contains(.mp4))
        await #expect(throws: AVError.self) { try await mute.export(to: dir.appendingPathComponent("silent.m4a"), as: .m4a) }
        #expect((mute.error as? AVError)?.code == .operationNotSupportedForAsset)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("silent.m4a").path))
    }

    @Test func bytesThatArentAMovieDontExport() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("clip.mov")
        try Data((0..<256).map { UInt8($0) }).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPreset1280x720))
        #expect(session.supportedFileTypes.isEmpty)
        let output = dir.appendingPathComponent("out.mp4")
        await #expect(throws: AVError.self) { try await session.export(to: output, as: .mp4) }
        #expect((session.error as? AVError)?.code == .fileFormatNotRecognized)
        #expect(!FileManager.default.fileExists(atPath: output.path))

        // A kind no movie can be written as.
        let movie2 = dir.appendingPathComponent("real.mov")
        try Data(quickTimeMovie(labelled: true, samples: [1, 2, 3])).write(to: movie2)
        let audio = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie2), presetName: AVAssetExportPresetPassthrough))
        await #expect(throws: AVError.self) { try await audio.export(to: dir.appendingPathComponent("a.wav"), as: .wav) }
        #expect((audio.error as? AVError)?.code == .operationNotSupportedForAsset)
    }

    /// A folder of its own, removed after the test.
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func theMovieIsWrittenToTheOutput() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("clip.mov")
        try Data(quickTimeMovie(labelled: true, samples: (0..<256).map { UInt8($0) })).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie, options: nil), presetName: AVAssetExportPreset1280x720))
        #expect(session.presetName == AVAssetExportPreset1280x720)
        #expect(session.status == .unknown)
        let output = dir.appendingPathComponent("out.mp4")
        session.shouldOptimizeForNetworkUse = true
        try await session.export(to: output, as: .mp4)
        #expect(session.status == .completed)
        #expect(session.progress == 1)
        #expect(session.outputFileType == .mp4)
        let bytes = try Data(contentsOf: output)

        // Again to the same file: it exists, so the export fails, and the file is left alone.
        let again = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPreset1920x1080))
        await #expect(throws: AVError.self) { try await again.export(to: output, as: .mp4) }
        #expect(again.status == .failed)
        #expect((again.error as? AVError)?.code == .fileAlreadyExists)
        #expect(try Data(contentsOf: output) == bytes)
    }

    @Test func theOlderCallsReportThroughStatus() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("clip.mp4")
        let mp4 = ftyp(["isom", "isom", "iso2", "mp41", "mp42"]) + moov(chunkAt: 0) + box("mdat", [1, 2, 3])
        try Data(mp4).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVAsset(url: movie), presetName: AVAssetExportPresetPassthrough))
        session.outputURL = dir.appendingPathComponent("copy.mp4")
        session.outputFileType = .mp4
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        #expect(session.status == .completed)
        #expect(try Data(contentsOf: dir.appendingPathComponent("copy.mp4")) == Data(mp4))   // already MPEG-4: unchanged

        // A cancelled session does not write.
        let cancelled = try #require(AVAssetExportSession(asset: AVAsset(url: movie), presetName: AVAssetExportPresetMediumQuality))
        cancelled.cancelExport()
        await #expect(throws: CancellationError.self) { try await cancelled.export(to: dir.appendingPathComponent("none.mp4"), as: .mp4) }
        #expect(cancelled.status == .cancelled)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("none.mp4").path))
    }

    @Test func aWebMovieOrAnUnknownPresetCannotExport() async throws {
        #expect(AVAssetExportSession(asset: AVAsset(url: URL(string: "https://example.com/a.mp4")!), presetName: "NoSuchPreset") == nil)
        let session = try #require(AVAssetExportSession(asset: AVAsset(url: URL(string: "https://example.com/a.mp4")!), presetName: AVAssetExportPresetHighestQuality))
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        await #expect(throws: AVError.self) { try await session.export(to: dir.appendingPathComponent("a.mp4"), as: .mp4) }
        #expect((session.error as? AVError)?.code == .operationNotSupportedForAsset)
        #expect(AVAssetExportSession.exportPresets(compatibleWith: AVAsset(url: URL(fileURLWithPath: "/x.mov"))).contains(AVAssetExportPreset1920x1080))
    }
}
#endif
