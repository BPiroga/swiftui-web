// Canvas tiled-image fixtures: `Shading.tiledImage` with a source rectangle (the part of the
// image that repeats, in unit coordinates), an origin and a scale.
import SwiftUI
import FixtureKit

public enum CanvasTiledFixtures {
    /// The swatch (four coloured quarters in a dark border) tiled over 70 × 50 cells. Row 0: the
    /// whole image, its top-left quarter, its bottom-right quarter, its middle half at half
    /// scale. Row 1: the left half from an origin inside the cell, a source rectangle reaching
    /// past the image (0.5 to 1.5), one twice the image's size, and an empty one.
    public static let sourceRect = Fixture("canvas/tiled-source", size: CGSize(width: 330, height: 130)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 8 + CGFloat(column) * 80, y: 8 + CGFloat(row) * 60, width: 70, height: 50) }
            let swatch = Image("swatch")
            context.fill(Path(cell(0, 0)), with: .tiledImage(swatch, origin: cell(0, 0).origin))
            context.fill(Path(cell(1, 0)), with: .tiledImage(swatch, origin: cell(1, 0).origin, sourceRect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)))
            context.fill(Path(cell(2, 0)), with: .tiledImage(swatch, origin: cell(2, 0).origin, sourceRect: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)))
            context.fill(Path(cell(3, 0)), with: .tiledImage(swatch, origin: cell(3, 0).origin, sourceRect: CGRect(x: 0.25, y: 0, width: 0.5, height: 1), scale: 0.5))
            let inside = CGPoint(x: cell(0, 1).minX + 7, y: cell(0, 1).minY + 5)
            context.fill(Path(ellipseIn: cell(0, 1)), with: .tiledImage(swatch, origin: inside, sourceRect: CGRect(x: 0, y: 0, width: 0.5, height: 1)))
            context.fill(Path(cell(1, 1)), with: .tiledImage(swatch, origin: cell(1, 1).origin, sourceRect: CGRect(x: 0.5, y: 0.5, width: 1, height: 1)))
            context.fill(Path(cell(2, 1)), with: .tiledImage(swatch, origin: cell(2, 1).origin, sourceRect: CGRect(x: 0, y: 0, width: 2, height: 2)))
            context.fill(Path(cell(3, 1)), with: .tiledImage(swatch, origin: cell(3, 1).origin, sourceRect: CGRect(x: 0.25, y: 0.25, width: 0, height: 0)))
        }
        .probe("canvas")
    }

    public static let all: [Fixture] = [sourceRect]
}
