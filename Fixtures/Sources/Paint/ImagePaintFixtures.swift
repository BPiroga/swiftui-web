// ImagePaint fixtures: shapes filled and stroked with a repeated image (`.image(_:sourceRect:scale:)`).
// The swatch is 64 × 40 pt: a 2 pt dark border around four 30 × 18 quarters.
import SwiftUI
import FixtureKit

public enum ImagePaintFixtures {
    private struct Offcentre: Shape {
        func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX + 13, y: rect.minY + 9, width: rect.width - 13, height: rect.height - 9)) }
    }

    /// Row 1: a filled rectangle, the same at half scale, a circle, a 10 pt stroke. Row 2:
    /// the bottom-right quarter as the source, the middle half at half scale, a source reaching
    /// past the image, a source twice the image. Row 3: a shape whose path starts inside its
    /// frame, a background, a stroke border, a template image under a foreground colour.
    public static let tiles = Fixture("paint/image-paint", size: CGSize(width: 340, height: 220)) {
        let swatch = Image("swatch")
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Rectangle().fill(.image(swatch)).frame(width: 70, height: 50).probe("fill")
                Rectangle().fill(.image(swatch, scale: 0.5)).frame(width: 70, height: 50).probe("half")
                Circle().fill(ImagePaint(image: swatch)).frame(width: 50, height: 50).probe("circle")
                Rectangle().stroke(.image(swatch), lineWidth: 10).frame(width: 60, height: 40).padding(5).probe("stroke")
            }
            HStack(spacing: 12) {
                Rectangle().fill(.image(swatch, sourceRect: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))).frame(width: 70, height: 50).probe("quarter")
                Rectangle().fill(.image(swatch, sourceRect: CGRect(x: 0.25, y: 0, width: 0.5, height: 1), scale: 0.5)).frame(width: 70, height: 50).probe("middle")
                Rectangle().fill(.image(swatch, sourceRect: CGRect(x: 0.5, y: 0.5, width: 1, height: 1))).frame(width: 70, height: 50).probe("past")
                Rectangle().fill(.image(swatch, sourceRect: CGRect(x: 0, y: 0, width: 2, height: 2))).frame(width: 70, height: 50).probe("double")
            }
            HStack(spacing: 12) {
                Offcentre().fill(.image(swatch)).frame(width: 70, height: 50).probe("offcentre")
                Color.clear.frame(width: 70, height: 50).background(.image(swatch, scale: 0.5)).probe("background")
                RoundedRectangle(cornerRadius: 12).strokeBorder(.image(swatch, scale: 0.5), lineWidth: 8).frame(width: 70, height: 50).probe("border")
                Rectangle().fill(.image(swatch.renderingMode(.template))).foregroundStyle(.purple).frame(width: 70, height: 50).probe("template")
            }
        }
        .probe("stack")
    }

    /// A 20 × 12 pt drawn image: a red rectangle with a blue 6 pt square at its top-left.
    private static let drawn = Image(size: CGSize(width: 20, height: 12)) { context in
        context.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 12)), with: .color(.red))
        context.fill(Path(CGRect(x: 0, y: 0, width: 6, height: 6)), with: .color(.blue))
    }

    /// A symbol as the image. Row 1: `star.fill`, the same under a foreground colour, under the
    /// large title font, at twice the scale, with the small image scale. Row 2: a stroke, and a
    /// multicolor symbol. The glyphs are stand-ins, so the golden is used for its frames and
    /// its measurements (Docs/elements/Paint.md).
    public static let symbols = Fixture("paint/image-paint-symbols", size: CGSize(width: 420, height: 150)) {
        let star = Image(systemName: "star.fill")
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Rectangle().fill(.image(star)).frame(width: 70, height: 50).probe("symbol")
                Rectangle().fill(.image(star)).foregroundStyle(.purple).frame(width: 70, height: 50).probe("coloured")
                Rectangle().fill(.image(star)).font(.largeTitle).frame(width: 70, height: 50).probe("large")
                Rectangle().fill(.image(star, scale: 2)).frame(width: 70, height: 50).probe("double")
                Rectangle().fill(.image(star)).imageScale(.small).frame(width: 70, height: 50).probe("small")
            }
            HStack(spacing: 12) {
                Rectangle().stroke(.image(star), lineWidth: 10).frame(width: 60, height: 40).padding(5).probe("stroke")
                Rectangle().fill(.image(star.symbolRenderingMode(.multicolor))).frame(width: 70, height: 50).probe("multicolor")
            }
        }
        .probe("stack")
    }

    /// A drawn image as the image: at its size, at half scale, its right half as the source,
    /// a stroke, and a circle.
    public static let drawnTiles = Fixture("paint/image-paint-drawn", size: CGSize(width: 420, height: 80)) {
        HStack(spacing: 12) {
            Rectangle().fill(.image(drawn)).frame(width: 70, height: 50).probe("drawn")
            Rectangle().fill(.image(drawn, scale: 0.5)).frame(width: 70, height: 50).probe("drawnHalf")
            Rectangle().fill(.image(drawn, sourceRect: CGRect(x: 0.5, y: 0, width: 0.5, height: 1))).frame(width: 70, height: 50).probe("drawnSource")
            Rectangle().stroke(.image(drawn), lineWidth: 10).frame(width: 60, height: 40).padding(5).probe("drawnStroke")
            Circle().fill(.image(drawn)).frame(width: 50, height: 50).probe("drawnCircle")
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [tiles, symbols, drawnTiles]
}
