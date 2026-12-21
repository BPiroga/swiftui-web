// Re-labelling a movie's container for `AVAssetExportSession`. QuickTime movies (.mov) and
// MPEG-4 files (.mp4, .m4v, .m4a) are the same box structure: a list of sized, typed boxes,
// with the file's kind named by the brands in its leading `ftyp` box. So a movie is written as
// another of these kinds by rewriting that box, without touching the samples:
//
// - A file with an `ftyp` box gets one of the same size whose brands name the requested kind,
//   so every other byte, and every offset into the file, stays as it was.
// - An older QuickTime movie with no `ftyp` box gets one in front, and the chunk offsets in its
//   sample tables (`stco`, `co64`) move by the box's size, as the samples now start later.
//
// - An audio file (.m4a) keeps only the sound tracks: each other track's box becomes a `free`
//   box of the same size, which players skip, so nothing else moves. A movie with no sound
//   track can't be one.
//
// Bytes that are not such a file (WebM, an MPEG transport stream, anything unreadable) can't be
// re-labelled; the export fails rather than writing a file whose bytes don't match its type.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

enum MovieContainer {
    /// Why bytes could not be written as the requested kind.
    enum Failure: Error { case notAMovie, unsupportedType, unsupportedLayout, noSound }

    /// The brands each kind is labelled with: the major brand first, then compatible brands.
    static func brands(for fileType: AVFileType) -> [String]? {
        switch fileType {
        case .mov: ["qt  "]
        case .mp4: ["isom", "iso2", "mp41", "mp42"]
        case .m4v: ["M4V ", "isom", "mp42"]
        case .m4a: ["M4A ", "isom", "mp42"]
        default: nil
        }
    }

    /// The major brands that already make a file this kind, so it is written as it is.
    static func kindBrands(for fileType: AVFileType) -> Set<String> {
        switch fileType {
        case .mov: ["qt  "]
        case .mp4: ["isom", "iso2", "iso4", "iso5", "iso6", "mp41", "mp42", "avc1", "dash"]
        case .m4v: ["M4V ", "M4VH", "M4VP"]
        case .m4a: ["M4A ", "M4B "]
        default: []
        }
    }

    /// Whether `bytes` are a box-structured movie file.
    static func recognizes(_ bytes: [UInt8]) -> Bool { topLevelBoxes(bytes) != nil }

    /// `bytes` written as a `fileType` file; `audioOnly` (an .m4a file, or an export with the
    /// Apple M4A preset) keeps only the sound tracks.
    static func relabel(_ bytes: [UInt8], as fileType: AVFileType, audioOnly: Bool = false) throws(Failure) -> [UInt8] {
        guard brands(for: fileType) != nil else { throw .unsupportedType }
        guard topLevelBoxes(bytes) != nil else { throw .notAMovie }
        guard audioOnly || fileType == .m4a else { return try label(bytes, as: fileType) }
        return try label(try keepingSoundOnly(bytes), as: fileType)
    }

    /// `bytes` with every track that isn't sound turned into a `free` box of the same size.
    static func keepingSoundOnly(_ bytes: [UInt8]) throws(Failure) -> [UInt8] {
        guard let boxes = topLevelBoxes(bytes) else { throw .notAMovie }
        var out = bytes
        var sound = 0
        for movie in boxes where movie.type == "moov" {
            guard let tracks = Self.boxes(in: bytes, movie.payloadStart..<movie.end) else { throw .unsupportedLayout }
            for track in tracks where track.type == "trak" {
                if handlerType(ofTrack: track, in: bytes) == "soun" {
                    sound += 1
                } else {
                    var at = track.start + 4
                    write("free", into: &out, at: &at)
                }
            }
        }
        guard sound > 0 else { throw .noSound }
        return out
    }

    /// A track's handler type (`vide`, `soun`, `text`…), from its `mdia`/`hdlr` box.
    static func handlerType(ofTrack track: Box, in bytes: [UInt8]) -> String? {
        guard let media = boxes(in: bytes, track.payloadStart..<track.end)?.first(where: { $0.type == "mdia" }),
              let handler = boxes(in: bytes, media.payloadStart..<media.end)?.first(where: { $0.type == "hdlr" }),
              handler.end - handler.payloadStart >= 12 else { return nil }
        // version and flags, pre-defined, then the handler type.
        return String(decoding: bytes[(handler.payloadStart + 8)..<(handler.payloadStart + 12)], as: UTF8.self)
    }

    /// `bytes` labelled as a `fileType` file.
    static func label(_ bytes: [UInt8], as fileType: AVFileType) throws(Failure) -> [UInt8] {
        guard let brands = brands(for: fileType) else { throw .unsupportedType }
        guard let boxes = topLevelBoxes(bytes) else { throw .notAMovie }
        if let ftyp = boxes.first(where: { $0.type == "ftyp" }) {
            if ftyp.end - ftyp.payloadStart >= 4,
               kindBrands(for: fileType).contains(String(decoding: bytes[ftyp.payloadStart..<(ftyp.payloadStart + 4)], as: UTF8.self)) {
                return bytes   // already this kind
            }
            // Same size: major brand, minor version 0, then as many compatible brands as fit.
            let header = ftyp.payloadStart - ftyp.start
            guard header == 8, ftyp.end - ftyp.start >= 16, (ftyp.end - ftyp.start - 16) % 4 == 0 else {
                throw .unsupportedLayout
            }
            let compatibleCount = (ftyp.end - ftyp.start - 16) / 4
            var out = bytes
            var at = ftyp.payloadStart
            write(brands[0], into: &out, at: &at)
            write(UInt32(0), into: &out, at: &at)
            for i in 0..<compatibleCount { write(brands[i % brands.count], into: &out, at: &at) }
            return out
        }
        // No `ftyp`: one goes in front, and every absolute offset into the file moves with it.
        // Fragmented movies carry such offsets in their fragments too; those aren't moved here.
        guard !boxes.contains(where: { $0.type == "moof" }) else { throw .unsupportedLayout }
        let size = 16 + 4 * brands.count
        var ftyp = [UInt8](repeating: 0, count: size)
        var at = 0
        write(UInt32(size), into: &ftyp, at: &at)
        write("ftyp", into: &ftyp, at: &at)
        write(brands[0], into: &ftyp, at: &at)
        write(UInt32(0), into: &ftyp, at: &at)
        for brand in brands { write(brand, into: &ftyp, at: &at) }
        var body = bytes
        for box in boxes where box.type == "moov" {
            try shiftChunkOffsets(in: &body, box.payloadStart..<box.end, by: size)
        }
        return ftyp + body
    }

    // MARK: - Boxes

    struct Box {
        let type: String
        let start: Int
        let payloadStart: Int
        let end: Int
    }

    /// The top-level boxes, if `bytes` are exactly a list of them that starts like a movie.
    static func topLevelBoxes(_ bytes: [UInt8]) -> [Box]? {
        guard let boxes = boxes(in: bytes, 0..<bytes.count, allowsToEnd: true), let first = boxes.first,
              ["ftyp", "moov", "mdat", "free", "skip", "wide", "pnot", "uuid"].contains(first.type),
              boxes.contains(where: { $0.type == "moov" || $0.type == "moof" }) else { return nil }
        return boxes
    }

    /// The boxes filling `range`, or nil if their sizes don't fill it exactly.
    static func boxes(in bytes: [UInt8], _ range: Range<Int>, allowsToEnd: Bool = false) -> [Box]? {
        var boxes: [Box] = []
        var at = range.lowerBound
        while at < range.upperBound {
            guard range.upperBound - at >= 8 else { return nil }
            var size = Int(readUInt32(bytes, at))
            let typeBytes = bytes[(at + 4)..<(at + 8)]
            guard typeBytes.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) else { return nil }
            let type = String(decoding: typeBytes, as: UTF8.self)
            var header = 8
            if size == 1 {
                guard range.upperBound - at >= 16 else { return nil }
                let large = readUInt64(bytes, at + 8)
                guard large <= UInt64(Int.max) else { return nil }
                size = Int(large)
                header = 16
            } else if size == 0 {
                guard allowsToEnd else { return nil }
                size = range.upperBound - at
            }
            guard size >= header, size <= range.upperBound - at else { return nil }
            boxes.append(Box(type: type, start: at, payloadStart: at + header, end: at + size))
            at += size
        }
        return boxes
    }

    /// Adds `shift` to every chunk offset in the sample tables under `range` (a `moov` box's
    /// contents).
    static func shiftChunkOffsets(in bytes: inout [UInt8], _ range: Range<Int>, by shift: Int) throws(Failure) {
        guard let children = boxes(in: bytes, range) else { throw .unsupportedLayout }
        for child in children {
            switch child.type {
            case "trak", "mdia", "minf", "stbl":
                try shiftChunkOffsets(in: &bytes, child.payloadStart..<child.end, by: shift)
            case "stco", "co64":
                let wide = child.type == "co64"
                let entrySize = wide ? 8 : 4
                // version and flags, then the entry count, then the entries.
                guard child.end - child.payloadStart >= 8 else { throw .unsupportedLayout }
                let count = Int(readUInt32(bytes, child.payloadStart + 4))
                let first = child.payloadStart + 8
                guard count <= (child.end - first) / entrySize else { throw .unsupportedLayout }
                for i in 0..<count {
                    var at = first + i * entrySize
                    if wide {
                        let (moved, overflow) = readUInt64(bytes, at).addingReportingOverflow(UInt64(shift))
                        guard !overflow else { throw .unsupportedLayout }
                        write(moved, into: &bytes, at: &at)
                    } else {
                        let moved = UInt64(readUInt32(bytes, at)) + UInt64(shift)
                        guard moved <= UInt64(UInt32.max) else { throw .unsupportedLayout }
                        write(UInt32(moved), into: &bytes, at: &at)
                    }
                }
            default:
                break
            }
        }
    }

    // MARK: - Big-endian fields

    static func readUInt32(_ bytes: [UInt8], _ at: Int) -> UInt32 {
        bytes[at..<(at + 4)].reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func readUInt64(_ bytes: [UInt8], _ at: Int) -> UInt64 {
        bytes[at..<(at + 8)].reduce(0) { $0 << 8 | UInt64($1) }
    }

    static func write(_ value: UInt32, into bytes: inout [UInt8], at: inout Int) {
        for i in 0..<4 { bytes[at + i] = UInt8(truncatingIfNeeded: value >> (24 - 8 * UInt32(i))) }
        at += 4
    }

    static func write(_ value: UInt64, into bytes: inout [UInt8], at: inout Int) {
        for i in 0..<8 { bytes[at + i] = UInt8(truncatingIfNeeded: value >> (56 - 8 * UInt64(i))) }
        at += 8
    }

    static func write(_ fourCC: String, into bytes: inout [UInt8], at: inout Int) {
        for (i, byte) in fourCC.utf8.prefix(4).enumerated() { bytes[at + i] = byte }
        at += 4
    }
}
