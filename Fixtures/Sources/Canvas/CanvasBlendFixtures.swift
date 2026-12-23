// Canvas blend fixtures: a context's Porter-Duff blend modes, the ones a view's blendMode does
// not have (copy, sourceIn, sourceOut, destinationIn, destinationAtop, xor) beside the ones it
// has.
import SwiftUI
import FixtureKit

public enum CanvasBlendFixtures {
    /// Each cell is a blue square (the destination, on the left) and then a red circle drawn
    /// with the mode (the source, on the right, overlapping the square's right half). Row 0 and
    /// 1: the ten Porter-Duff modes with an opaque source. Row 2 and 3: the same with the
    /// source at half alpha. Row 4: destinationIn and sourceIn inside a layer, where the
    /// destination is the layer's own drawing (the grey bar under the layer is not).
    public static let porterDuff = Fixture("canvas/porter-duff", size: CGSize(width: 320, height: 280)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 8 + CGFloat(column) * 62, y: 8 + CGFloat(row) * 54, width: 54, height: 40) }
            func destination(_ cell: CGRect) -> Path { Path(CGRect(x: cell.minX, y: cell.minY + 4, width: 34, height: 32)) }
            func source(_ cell: CGRect) -> Path { Path(ellipseIn: CGRect(x: cell.minX + 18, y: cell.minY, width: 36, height: 40)) }
            let modes: [GraphicsContext.BlendMode] = [.clear, .copy, .sourceIn, .sourceOut, .sourceAtop,
                                                      .destinationOver, .destinationIn, .destinationOut, .destinationAtop, .xor]
            for (index, mode) in modes.enumerated() {
                for (band, alpha) in [1.0, 0.5].enumerated() {
                    let box = cell(index % 5, index / 5 + band * 2)
                    context.fill(destination(box), with: .color(.blue))
                    var blended = context
                    blended.blendMode = mode
                    blended.fill(source(box), with: .color(.red.opacity(alpha)))
                }
            }
            // Modes inside a layer: the destination is what the layer has drawn so far.
            for (offset, mode) in [GraphicsContext.BlendMode.destinationIn, .sourceIn].enumerated() {
                let box = cell(offset, 4)
                context.fill(Path(CGRect(x: box.minX, y: box.minY, width: 12, height: 40)), with: .color(.gray))
                context.drawLayer { layer in
                    layer.fill(destination(box), with: .color(.blue))
                    var blended = layer
                    blended.blendMode = mode
                    blended.fill(source(box), with: .color(.red))
                }
            }
        }
        .probe("canvas")
    }

    public static let all: [Fixture] = [porterDuff]
}
