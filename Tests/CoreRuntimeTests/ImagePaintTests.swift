// ImagePaint: a shape filled or stroked with a repeated catalog image.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ImagePaintTests {
    private func render<V: View>(_ view: V) -> [String] {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.assetCatalog = AssetCatalog(images: ["tile": CatalogImage(name: "tile", variants: [ImageVariant(file: "tile@2x.png", scale: 2, pixelWidth: 20, pixelHeight: 20)])])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    @Test func aFillTilesTheImageFromTheShapesCorner() {
        // A 10-point tile at half scale: 5-point tiles from the frame's corner (75, 35).
        let painted = render(Rectangle().fill(ImagePaint(image: Image("tile"), scale: 0.5)).frame(width: 50, height: 30))
        let draw = painted.firstIndex { $0.hasPrefix("drawImage(") }
        #expect(draw.map { painted[$0] } == "drawImage(tile@2x.png @4x (75, 35, 50, 30) tile)", "\(painted)")
        #expect(draw.map { $0 > 0 && painted[$0 - 1].hasPrefix("clipPath(") } == true)
    }

    @Test func aStrokeClipsToTheOutlineAndKeepsTheGrid() {
        // The 4-point stroke reaches 2 points past the frame; the tiles still line up with its corner.
        let painted = render(Rectangle().stroke(.image(Image("tile")), lineWidth: 4).frame(width: 50, height: 30))
        #expect(painted.contains { $0.hasPrefix("drawImage(tile@2x.png @2x (65, 25, 70, 50) tile") }, "\(painted)")
    }

    @Test func templatesTakeTheForegroundAndMissingImagesDrawNothing() {
        let template = render(Circle().fill(.image(Image("tile").renderingMode(.template))).foregroundStyle(.red).frame(width: 40, height: 40))
        #expect(template.contains { $0.hasPrefix("drawImage(") && $0.contains(" tint=") }, "\(template)")
        let missing = render(Circle().fill(.image(Image("nowhere"))).frame(width: 40, height: 40))
        #expect(!missing.contains { $0.hasPrefix("drawImage(") || $0.hasPrefix("fill") })
        // Text under an image paint keeps the foreground colour.
        let text = render(Text("Hi").foregroundStyle(ImagePaint(image: Image("tile"))))
        #expect(!text.contains { $0.hasPrefix("drawImage(") })
    }

    @Test func aSourceRectTilesOnlyThatPartOfTheImage() {
        // The left half of a 10-point image: 5 x 10 tiles, each the whole image behind a tile clip.
        let left = render(Rectangle().fill(.image(Image("tile"), sourceRect: CGRect(x: 0, y: 0, width: 0.5, height: 1))).frame(width: 50, height: 30))
        let draws = left.indices.filter { left[$0].hasPrefix("drawImage(") }
        #expect(draws.count == 30, "\(left)")
        #expect(draws.first.map { left[$0 - 1] + " " + left[$0] } == "clipRect(75, 35, 5, 10) drawImage(tile@2x.png @2x (75, 35, 10, 10))", "\(left)")
        #expect(draws.dropFirst().first.map { left[$0 - 1] + " " + left[$0] } == "clipRect(80, 35, 5, 10) drawImage(tile@2x.png @2x (80, 35, 10, 10))")
        // The right half shifts the image left by half its width; an empty crop draws nothing.
        let right = render(Rectangle().fill(.image(Image("tile"), sourceRect: CGRect(x: 0.5, y: 0, width: 0.5, height: 1))).frame(width: 50, height: 30))
        #expect(right.contains("drawImage(tile@2x.png @2x (70, 35, 10, 10))"), "\(right)")
        // The tiles start at the source's offset in the image placed at the shape's corner
        // (`paint/image-paint`): the middle half starts a quarter of the image in, 2.5 points.
        let middle = render(Rectangle().fill(.image(Image("tile"), sourceRect: CGRect(x: 0.25, y: 0, width: 0.5, height: 1))).frame(width: 50, height: 30))
        let first = middle.firstIndex { $0.hasPrefix("drawImage(") }
        #expect(first.map { middle[$0 - 1] + " " + middle[$0] } == "clipRect(72.5, 35, 5, 10) drawImage(tile@2x.png @2x (70, 35, 10, 10))", "\(middle)")
        // A source reaching past the image keeps its size as the tile's, the part inside the
        // image stretched over it: the right half, twice as wide, in 10-point tiles from 80.
        let past = render(Rectangle().fill(.image(Image("tile"), sourceRect: CGRect(x: 0.5, y: 0, width: 1, height: 1))).frame(width: 50, height: 30))
        let stretched = past.firstIndex { $0.hasPrefix("drawImage(") }
        #expect(stretched.map { past[$0 - 1] + " " + past[$0] } == "clipRect(70, 35, 10, 10) drawImage(tile@2x.png @2x (60, 35, 20, 10))", "\(past)")
        let empty = render(Rectangle().fill(.image(Image("tile"), sourceRect: CGRect(x: 2, y: 0, width: 1, height: 1))).frame(width: 50, height: 30))
        #expect(!empty.contains { $0.hasPrefix("drawImage(") })
    }
}
#endif
