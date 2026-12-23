// Measures how SwiftUI colours the layers of every SF Symbol that has a stand-in glyph
// (the names of SystemSymbolGlyphs.swift), in the multicolor and hierarchical rendering modes.
// Each symbol is rendered at 40 pt with a magenta foreground through `ImageRenderer`, and the
// flat colours that cover at least 1 % of its inked pixels are reported: in multicolor mode by
// name (`fg` for the foreground, `tint` for the accent colour, `white`, or a system colour), in
// hierarchical mode by the
// foreground's opacity in percent. Writes `Fixtures/Goldens/symbol/layers.txt`: one line per
// symbol that SF Symbols has, `name|m:colour=share,…|h:opacity=share,…`, shares in percent of
// the inked pixels (antialiased edges make up the rest). scripts/symbol-layers-table.py turns
// it into the table the painter reads.
//
//     xcrun swiftc -O scripts/symbol-layers.swift -o .build/symbol-layers && .build/symbol-layers
import AppKit
import SwiftUI

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let glyphSource = try! String(contentsOf: root.appendingPathComponent("Packages/WebGraphics/Sources/WebGraphics/Text/SystemSymbolGlyphs.swift"), encoding: .utf8)
var names: [String] = []
var inNames = false
for line in glyphSource.split(separator: "\n", omittingEmptySubsequences: false) {
    if line.contains("static let namesBlob") { inNames = true; continue }
    if inNames {
        if line.hasPrefix("\"\"\"") { break }
        if let bar = line.firstIndex(of: "|") { names.append(String(line[..<bar])) }
    }
}

let marker = Color(.sRGB, red: 1, green: 0, blue: 1, opacity: 1)
/// The tint of the renders: a layer that follows the accent colour reads as `tint`.
let tintMarker = Color(.sRGB, red: 0, green: 1, blue: 1, opacity: 1)
let side = 64, scale = 2
let pixels = side * scale

/// The view's pixels as premultiplied sRGB RGBA, or nil when it draws nothing.
@MainActor func render<V: View>(_ view: V) -> [UInt8]? {
    let renderer = ImageRenderer(content: view.frame(width: CGFloat(side), height: CGFloat(side)))
    renderer.scale = CGFloat(scale)
    guard let image = renderer.cgImage else { return nil }
    var data = [UInt8](repeating: 0, count: pixels * pixels * 4)
    let ok = data.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(data: buffer.baseAddress, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        return true
    }
    return ok ? data : nil
}

/// Flat colours (unpremultiplied, with alpha) covering at least 1 % of the inked pixels.
func flats(_ data: [UInt8]) -> [(r: Int, g: Int, b: Int, a: Int, share: Int)] {
    var counts: [UInt32: Int] = [:]
    var inked = 0
    for i in stride(from: 0, to: data.count, by: 4) where data[i + 3] > 0 {
        inked += 1
        counts[UInt32(data[i]) << 24 | UInt32(data[i + 1]) << 16 | UInt32(data[i + 2]) << 8 | UInt32(data[i + 3]), default: 0] += 1
    }
    guard inked > 0 else { return [] }
    return counts.filter { $0.value * 100 >= inked }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { key, count in
        let a = Int(key & 0xFF)
        func channel(_ shift: UInt32) -> Int { min(255, Int((Double((key >> shift) & 0xFF) * 255 / Double(a)).rounded())) }
        return (channel(24), channel(16), channel(8), a, count * 100 / inked)
    }
}

@MainActor func main() {
    // The system colours as this pipeline renders them.
    let system: [(String, Color)] = [("red", .red), ("orange", .orange), ("yellow", .yellow), ("green", .green), ("mint", .mint), ("teal", .teal), ("cyan", .cyan),
                                     ("blue", .blue), ("indigo", .indigo), ("purple", .purple), ("pink", .pink), ("brown", .brown), ("gray", .gray),
                                     ("white", .white), ("fg", marker), ("tint", tintMarker)]
    var palette: [(name: String, r: Int, g: Int, b: Int)] = []
    for (name, color) in system {
        if let data = render(color), let flat = flats(data).first { palette.append((name, flat.r, flat.g, flat.b)) }
    }
    func colourName(_ r: Int, _ g: Int, _ b: Int) -> String {
        let best = palette.min { abs($0.r - r) + abs($0.g - g) + abs($0.b - b) < abs($1.r - r) + abs($1.g - g) + abs($1.b - b) }!
        if abs(best.r - r) + abs(best.g - g) + abs(best.b - b) <= 12 { return best.name }
        return String(format: "#%02X%02X%02X", r, g, b)
    }
    var lines: [String] = []
    for name in names {
        guard NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil else { continue }
        let image = Image(systemName: name).font(.system(size: 40)).foregroundStyle(marker).tint(tintMarker)
        guard let multi = render(image.symbolRenderingMode(.multicolor)), let hier = render(image.symbolRenderingMode(.hierarchical)) else { continue }
        var m: [String: Int] = [:]
        var mOrder: [String] = []
        for flat in flats(multi) {
            var key = colourName(flat.r, flat.g, flat.b)
            if flat.a < 250 { key += "@\(Int((Double(flat.a) / 2.55).rounded()))" }
            if m[key] == nil { mOrder.append(key) }
            m[key, default: 0] += flat.share
        }
        var h: [Int: Int] = [:]
        var hOrder: [Int] = []
        for flat in flats(hier) {
            let level = Int((Double(flat.a) / 2.55).rounded())
            if h[level] == nil { hOrder.append(level) }
            h[level, default: 0] += flat.share
        }
        guard !mOrder.isEmpty || !hOrder.isEmpty else { continue }
        lines.append("\(name)|m:" + mOrder.map { "\($0)=\(m[$0]!)" }.joined(separator: ",") + "|h:" + hOrder.map { "\($0)=\(h[$0]!)" }.joined(separator: ","))
    }
    let out = root.appendingPathComponent("Fixtures/Goldens/symbol/layers.txt")
    try! (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
    print("\(lines.count) of \(names.count) names measured → \(out.path)")
}

MainActor.assumeIsolated { main() }
