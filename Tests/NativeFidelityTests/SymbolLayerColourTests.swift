#if canImport(AppKit)
import AppKit
import Foundation
import Testing
import SwiftUI
import SwiftUIWebNative
import SwiftUIWebHeadless
import FixtureKit
import SwiftUIWebFixtures

/// `symbol/rendering-modes`: the stand-in glyphs differ from SF Symbols in shape, so the pixel
/// comparison is off for `symbol/`; the colours of their layers must still be SwiftUI's. For each
/// probe: the hues that cover a good share of either render must be in the other, and every
/// flat colour that covers a good share of Apple's symbol (a layer at its level) must be drawn
/// here too.
@MainActor
@Suite struct SymbolLayerColourTests {
    /// Symbols whose layers the stand-ins do not have (a badge on another glyph).
    static let notReproduced: Set<String> = ["folder.badge.plus", "bell.badge.fill"]
    static let settings = ["mono", "hier", "two", "three", "multi", "plainHier", "plainMulti", "styles"]

    /// The colours other than white that each cover at least `share` of the inked pixels of
    /// `rect` (points), in steps of 8 per channel. With `hues`, each pixel is first read as the
    /// most saturated colour that gives it over white (so a layer's tints and its antialiased
    /// edges are one hue), in steps of 64.
    private func colours(_ bitmap: Bitmap, in rect: CGRect, share: Double, hues: Bool = false) -> Set<[Int]> {
        var counts: [[Int]: Int] = [:]
        var inked = 0
        let x0 = max(0, Int(rect.minX * 2) - 2), x1 = min(bitmap.width, Int(rect.maxX * 2) + 2)
        let y0 = max(0, Int(rect.minY * 2) - 2), y1 = min(bitmap.height, Int(rect.maxY * 2) + 2)
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * bitmap.width + x) * 4
                let pixel = [Int(bitmap.data[i]), Int(bitmap.data[i + 1]), Int(bitmap.data[i + 2])]
                guard pixel != [255, 255, 255] else { continue }
                if hues {
                    let cover = 255 - pixel.min()!
                    guard cover >= 24 else { continue }
                    inked += 1
                    counts[pixel.map { ((($0 - (255 - cover)) * 255 / cover) + 32) / 64 }, default: 0] += 1
                } else {
                    inked += 1
                    counts[pixel.map { ($0 + 4) / 8 }, default: 0] += 1
                }
            }
        }
        guard inked > 0 else { return [] }
        return Set(counts.filter { Double($0.value) >= Double(inked) * share }.keys)
    }

    private func near(_ colour: [Int], _ others: Set<[Int]>) -> Bool {
        others.contains { other in zip(colour, other).allSatisfy { abs($0 - $1) <= 1 } }
    }

    /// The two renders of a fixture: SwiftUI's golden and this renderer's.
    private func renders(_ name: String) throws -> (apple: Bitmap, ours: Bitmap, frames: [String: CGRect]) {
        let fixture = try #require(AllFixtures.all.first { $0.name == name })
        let golden = try #require(try NativeGoldens.frames(for: name), "missing golden for \(name)")
        let engine = CoreTextEngine()
        let painter = CoreGraphicsPainter(textEngine: engine, assetBase: NativeGoldens.assetBase)
        let runner = FixtureRunner(fixture, textEngine: engine, assets: try NativeGoldens.assets())
        runner.runtime.symbolMetricsDidLoad(NativeGoldens.symbolMetrics)
        _ = runner.layoutFrames()
        let ours = Bitmap.render(runner.runtime.render(scale: 2), size: fixture.size, scale: 2, painter: painter)
        if let dump = ProcessInfo.processInfo.environment["TIER_C_DUMP"] {
            try ours.writePNG(to: URL(fileURLWithPath: dump).appendingPathComponent(name.replacingOccurrences(of: "/", with: "_") + ".png"))
        }
        let apple = try #require(Bitmap.golden(NativeGoldens.root.appendingPathComponent(name).appendingPathComponent("image@2x.png")))
        return (apple, ours, golden.frames.mapValues { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) })
    }

    /// One symbol's colours in both renders: the hues, the flat levels and a filled container.
    private func compare(_ symbol: String, _ setting: String, in rect: CGRect, apple: Bitmap, ours: Bitmap) {
        // Hues: what covers 15 % of one render is at least 2 % of the other (the
        // stand-ins' strokes are thinner than SF Symbols').
        let appleHues = colours(apple, in: rect, share: 0.02, hues: true), ourHues = colours(ours, in: rect, share: 0.02, hues: true)
        for hue in colours(apple, in: rect, share: 0.15, hues: true) {
            #expect(near(hue, ourHues), "\(symbol) \(setting): SwiftUI draws the hue \(hue.map { $0 * 64 }), this renderer \(ourHues.map { $0.map { $0 * 64 } })")
        }
        for hue in colours(ours, in: rect, share: 0.15, hues: true) {
            #expect(near(hue, appleHues), "\(symbol) \(setting): this renderer draws the hue \(hue.map { $0 * 64 }), SwiftUI \(appleHues.map { $0.map { $0 * 64 } })")
        }
        // Levels: a flat colour over 30 % of SwiftUI's symbol (a container's fill at its
        // opacity) is drawn here.
        let ourFlats = colours(ours, in: rect, share: 0.02)
        for flat in colours(apple, in: rect, share: 0.30) {
            #expect(near(flat, ourFlats), "\(symbol) \(setting): SwiftUI draws \(flat.map { $0 * 8 }), this renderer \(ourFlats.map { $0.map { $0 * 8 } })")
        }
        // A filled container is most of the symbol in both renders: the same colour.
        if symbol.hasSuffix(".circle.fill") || symbol.hasSuffix(".square.fill") || symbol.hasSuffix(".triangle.fill") {
            let theirs = colours(apple, in: rect, share: 0.5), mine = colours(ours, in: rect, share: 0.5)
            #expect(theirs.count == 1 && mine.count == 1 && near(theirs.first ?? [], mine),
                    "\(symbol) \(setting): the container is \(theirs.map { $0.map { $0 * 8 } }) in SwiftUI, \(mine.map { $0.map { $0 * 8 } }) here")
        }
    }

    @Test func layerColoursMatchSwiftUI() throws {
        let (apple, ours, frames) = try renders("symbol/rendering-modes")
        var compared = 0
        for (index, symbol) in SymbolFixtures.renderingModeNames.enumerated() where !Self.notReproduced.contains(symbol) {
            for setting in Self.settings {
                let rect = try #require(frames["\(setting)\(index)"], "no frame for \(setting)\(index)")
                compare(symbol, setting, in: rect, apple: apple, ours: ours)
                compared += 1
            }
        }
        #expect(compared == (SymbolFixtures.renderingModeNames.count - Self.notReproduced.count) * Self.settings.count)
    }

    /// `symbol/canvas-shadings`: a canvas's shadings on resolved symbols, cell by cell (40 pt
    /// cells from the canvas's corner), and palette mode with one style as views. The gradient
    /// column is left to the unit tests: its colours are not flat.
    @Test func canvasShadingColoursMatchSwiftUI() throws {
        let (apple, ours, frames) = try renders("symbol/canvas-shadings")
        let canvas = try #require(frames["canvas"])
        let columns = ["own", "colour", "palette", "paletteMode", "hierarchical", "multicolor", "gradient", "paletteAlone", "hierarchicalPalette"]
        for (row, symbol) in SymbolFixtures.canvasShadingNames.enumerated() {
            for (column, setting) in columns.enumerated() where setting != "gradient" {
                let cell = CGRect(x: canvas.minX + 40 * CGFloat(column), y: canvas.minY + 40 * CGFloat(row), width: 40, height: 40)
                compare(symbol, setting, in: cell, apple: apple, ours: ours)
            }
            compare(symbol, "single", in: try #require(frames["single\(row)"]), apple: apple, ours: ours)
        }
        // The last row: a path and a catalog image under a palette draw in its first shading.
        compare("path", "palette", in: CGRect(x: canvas.minX, y: canvas.minY + 160, width: 80, height: 40), apple: apple, ours: ours)
        compare("photo", "palette", in: CGRect(x: canvas.minX + 84, y: canvas.minY + 160, width: 40, height: 40), apple: apple, ours: ours)
        compare("photo", "colour", in: CGRect(x: canvas.minX + 124, y: canvas.minY + 160, width: 40, height: 40), apple: apple, ours: ours)
    }
}
#endif
