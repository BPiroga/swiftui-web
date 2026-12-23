// `GraphicsContext.Shading.tiledImage`'s source rectangle (`canvas/tiled-source`,
// Docs/elements/Canvas.md): the tiles' size, where they start, and the image behind each.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct CanvasTiledSourceTests {
    /// The 64 × 40 pt swatch of the fixtures.
    private static let catalog = AssetCatalog(images: [
        "swatch": CatalogImage(name: "swatch", variants: [ImageVariant(file: "swatch@2x.png", scale: 2, pixelWidth: 128, pixelHeight: 80)]),
    ], colors: [:])

    private func commands(_ shading: @escaping () -> GraphicsContext.Shading) -> [String] {
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100), scale: 2, assets: Self.catalog)
        renderer.mount(Canvas { context, _ in
            context.fill(Path(CGRect(x: 0, y: 0, width: 64, height: 40)), with: shading())
        }.frame(width: 200, height: 100, alignment: .topLeading))
        return renderer.renderFrame().commands.map(\.description)
    }

    /// The tiles' clips: each `clipRect` that an image draw follows.
    private func tileClips(_ painted: [String]) -> [String] {
        painted.indices.dropLast().filter { painted[$0].hasPrefix("clipRect(") && painted[$0 + 1].hasPrefix("drawImage(") }.map { painted[$0] }
    }

    @Test func theWholeImageStaysOneTiledDraw() {
        let painted = commands { .tiledImage(Image("swatch")) }
        #expect(painted.filter { $0.hasPrefix("drawImage(") }.count == 1 && painted.contains { $0.hasPrefix("drawImage(") && $0.contains("tile") }, "\(painted)")
    }

    /// A quarter of the image: 32 × 20 tiles, each the whole image behind the tile's clip, placed
    /// so the quarter shows; the tiles start at the quarter's offset from the origin.
    @Test func aQuarterTilesAtItsOwnSize() {
        let painted = commands { .tiledImage(Image("swatch"), sourceRect: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)) }
        let clips = tileClips(painted), draws = painted.filter { $0.hasPrefix("drawImage(") }
        #expect(clips.count == 4 && draws.count == 4, "\(painted)")
        #expect(clips.first?.contains("(0, 0, 32, 20)") == true && clips.last?.contains("(32, 20, 32, 20)") == true, "\(clips)")
        // The image's bottom-right quarter in the first tile: the image starts a quarter back.
        #expect(draws.first?.contains("(-32, -20, 64, 40)") == true && !draws.contains { $0.contains("tile") }, "\(draws)")
    }

    /// The tiles start where the source rectangle lies in the image placed at the origin: a
    /// source from a quarter across puts the first tile's edge 8 pt in (at half scale).
    @Test func tilesStartAtTheSourcesOffset() {
        let painted = commands { .tiledImage(Image("swatch"), sourceRect: CGRect(x: 0.25, y: 0, width: 0.5, height: 1), scale: 0.5) }
        let clips = tileClips(painted)
        // 16 × 20 tiles from x = 8 - 16: five columns and two rows over the 64 × 40 fill.
        #expect(clips.count == 10 && clips.first?.contains("(-8, 0, 16, 20)") == true, "\(clips)")
        #expect(painted.first { $0.hasPrefix("drawImage(") }?.contains("(-16, 0, 32, 20)") == true, "\(painted)")
    }

    /// A source reaching past the image: the tile keeps the rectangle's size, and the part
    /// inside the image is stretched over it.
    @Test func aSourcePastTheImageStretchesWhatIsInside() {
        let painted = commands { .tiledImage(Image("swatch"), sourceRect: CGRect(x: 0, y: 0, width: 2, height: 2)) }
        let draws = painted.filter { $0.hasPrefix("drawImage(") }
        #expect(draws.count == 1 && draws.first?.contains("(0, 0, 128, 80)") == true, "\(painted)")
        let half = commands { .tiledImage(Image("swatch"), sourceRect: CGRect(x: 0.5, y: 0.5, width: 1, height: 1)) }
        // 64 × 40 tiles from (32, 20) back one: the bottom-right quarter at twice its size.
        #expect(tileClips(half).first?.contains("(-32, -20, 64, 40)") == true, "\(half)")
        #expect(half.first { $0.hasPrefix("drawImage(") }?.contains("(-96, -60, 128, 80)") == true, "\(half)")
    }

    @Test func anEmptySourceDrawsNothing() {
        let painted = commands { .tiledImage(Image("swatch"), sourceRect: CGRect(x: 0.25, y: 0.25, width: 0, height: 0)) }
        #expect(!painted.contains { $0.hasPrefix("drawImage(") }, "\(painted)")
    }
}
#endif
