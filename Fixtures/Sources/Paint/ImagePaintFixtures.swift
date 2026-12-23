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

    public static let all: [Fixture] = [tiles]
}
