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

    /// A blend mode together with the context's opacity, a filter or a layer mask: the blend
    /// applies to the finished operation, against the canvas. Row 0: yellow multiplied over
    /// cyan at half opacity, blurred, in grayscale, with a shadow, and under a layer mask. Row 1:
    /// destinationOut at half opacity and blurred, copy at half opacity, and plusLighter blurred.
    public static let withEffects = Fixture("canvas/blend-effects", size: CGSize(width: 330, height: 124)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 8 + CGFloat(column) * 64, y: 10 + CGFloat(row) * 58, width: 56, height: 44) }
            func under(_ cell: CGRect) -> Path { Path(CGRect(x: cell.minX, y: cell.minY + 6, width: 36, height: 32)) }
            func over(_ cell: CGRect) -> Path { Path(CGRect(x: cell.minX + 18, y: cell.minY + 12, width: 30, height: 20)) }
            func blended(_ mode: GraphicsContext.BlendMode) -> GraphicsContext {
                var copy = context
                copy.blendMode = mode
                return copy
            }
            let cyan = Color(red: 0, green: 1, blue: 1), yellow = Color(red: 1, green: 1, blue: 0)
            for column in 0..<5 { context.fill(under(cell(column, 0)), with: .color(cyan)) }
            var faded = blended(.multiply)
            faded.opacity = 0.5
            faded.fill(over(cell(0, 0)), with: .color(yellow))
            var blurred = blended(.multiply)
            blurred.addFilter(.blur(radius: 3))
            blurred.fill(over(cell(1, 0)), with: .color(yellow))
            var gray = blended(.multiply)
            gray.addFilter(.grayscale(1))
            gray.fill(over(cell(2, 0)), with: .color(yellow))
            var shadowed = blended(.multiply)
            shadowed.addFilter(.shadow(color: .red, radius: 0, x: 4, y: 8))
            shadowed.fill(over(cell(3, 0)), with: .color(yellow))
            var masked = blended(.multiply)
            masked.clipToLayer { $0.fill(Path(ellipseIn: CGRect(x: cell(4, 0).minX + 18, y: cell(4, 0).minY + 12, width: 30, height: 20)), with: .color(.black)) }
            masked.fill(over(cell(4, 0)), with: .color(yellow))

            for column in 0..<4 { context.fill(under(cell(column, 1)), with: .color(.blue)) }
            var erased = blended(.destinationOut)
            erased.opacity = 0.5
            erased.fill(over(cell(0, 1)), with: .color(.black))
            var softErased = blended(.destinationOut)
            softErased.addFilter(.blur(radius: 3))
            softErased.fill(over(cell(1, 1)), with: .color(.black))
            var copied = blended(.copy)
            copied.opacity = 0.5
            copied.fill(over(cell(2, 1)), with: .color(.red))
            var lit = blended(.plusLighter)
            lit.addFilter(.blur(radius: 3))
            lit.fill(over(cell(3, 1)), with: .color(.red))
        }
        .probe("canvas")
    }

    public static let all: [Fixture] = [porterDuff, withEffects]
}
