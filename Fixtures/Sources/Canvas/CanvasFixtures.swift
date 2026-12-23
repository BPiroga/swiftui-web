// Canvas fixtures: immediate-mode drawing through GraphicsContext (fills, strokes, text,
// transforms, opacity, clipping) and the canvas's sizing in a stack and a frame.
import SwiftUI
import FixtureKit

public enum CanvasFixtures {
    /// Shapes, a stroked path, text, a translated and rotated square, opacity and a clip.
    public static let basic = Fixture("canvas/basic", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            context.fill(Path(CGRect(x: 10, y: 10, width: 60, height: 40)), with: .color(.red))
            context.fill(Path(ellipseIn: CGRect(x: 90, y: 10, width: 40, height: 40)), with: .color(.blue))
            var line = Path()
            line.move(to: CGPoint(x: 150, y: 10))
            line.addLine(to: CGPoint(x: 230, y: 50))
            line.addLine(to: CGPoint(x: 150, y: 50))
            context.stroke(line, with: .color(.green), lineWidth: 3)
            context.draw(Text("Canvas"), at: CGPoint(x: 40, y: 80), anchor: .center)
            context.draw(Text("Corner"), in: CGRect(x: 100, y: 70, width: 100, height: 20))
            var moved = context
            moved.translateBy(x: 40, y: 120)
            moved.rotate(by: .degrees(45))
            moved.fill(Path(CGRect(x: -15, y: -15, width: 30, height: 30)), with: .color(.orange))
            var faded = context
            faded.opacity = 0.5
            faded.fill(Path(CGRect(x: 100, y: 100, width: 60, height: 40)), with: .color(.purple))
            var clipped = context
            clipped.clip(to: Path(ellipseIn: CGRect(x: 200, y: 90, width: 60, height: 60)))
            clipped.fill(Path(CGRect(x: 200, y: 90, width: 30, height: 60)), with: .color(.black))
            context.fill(Path(CGRect(x: size.width - 20, y: size.height - 20, width: 20, height: 20)), with: .color(.gray))
        }
        .probe("canvas")
    }

    /// A canvas fills its stack's width and shares the height; a frame sizes it.
    public static let sizing = Fixture("canvas/sizing", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 8) {
            Text("Above").probe("above")
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red))
            }
            .probe("fill")
            Canvas { context, size in
                context.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(.blue))
            }
            .frame(width: 80, height: 50)
            .probe("framed")
        }
        .probe("stack")
    }

    /// Images at a size and at their own, a system symbol, `symbols` resolved by tag, a blend
    /// mode, blur, shadow and greyscale filters, and a tiled image shading (the symbol glyph and
    /// the filters are approximate).
    public static let images = Fixture("canvas/images", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            context.draw(Image("swatch"), in: CGRect(x: 10, y: 10, width: 60, height: 40))
            context.draw(Image("swatch"), at: CGPoint(x: 120, y: 30))
            context.draw(Image(systemName: "star.fill"), at: CGPoint(x: 200, y: 30))
            if let label = context.resolveSymbol(id: "label") { context.draw(label, at: CGPoint(x: 60, y: 90)) }
            if let box = context.resolveSymbol(id: "box") { context.draw(box, in: CGRect(x: 120, y: 70, width: 50, height: 30)) }
            var blended = context
            blended.blendMode = .multiply
            blended.fill(Path(CGRect(x: 200, y: 70, width: 50, height: 40)), with: .color(.yellow))
            blended.fill(Path(CGRect(x: 225, y: 85, width: 50, height: 40)), with: .color(.cyan))
            var blurred = context
            blurred.addFilter(.blur(radius: 3))
            blurred.fill(Path(ellipseIn: CGRect(x: 10, y: 140, width: 50, height: 50)), with: .color(.red))
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black.opacity(0.5), radius: 4, x: 2, y: 2))
            shadowed.fill(Path(CGRect(x: 90, y: 140, width: 50, height: 40)), with: .color(.green))
            var grey = context
            grey.addFilter(.grayscale(1))
            grey.fill(Path(CGRect(x: 170, y: 140, width: 40, height: 40)), with: .color(.blue))
            context.fill(Path(CGRect(x: 230, y: 140, width: 70, height: 60)), with: .tiledImage(Image("swatch"), scale: 0.5))
        } symbols: {
            Text("Sym").tag("label")
            Color.purple.tag("box")
        }
        .probe("canvas")
    }

    /// `clipToLayer`: a layer's alpha masks what is drawn after it, and `.inverse` masks by what
    /// the layer leaves uncovered. Each 60 × 40 cell fills its whole rect after one clip.
    public static let clipLayer = Fixture("canvas/clip-layer", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func ellipse(_ rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: 12, dy: 6)) }
            // Row 0: the layer as a mask, inverted, inverted at half opacity, and at half opacity.
            var plain = context
            plain.clipToLayer { $0.fill(ellipse(cell(0, 0)), with: .color(.black)) }
            plain.fill(Path(cell(0, 0)), with: .color(.red))
            var inverse = context
            inverse.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(1, 0)), with: .color(.black)) }
            inverse.fill(Path(cell(1, 0)), with: .color(.blue))
            var inverseHalf = context
            inverseHalf.clipToLayer(opacity: 0.5, options: .inverse) { $0.fill(ellipse(cell(2, 0)), with: .color(.black)) }
            inverseHalf.fill(Path(cell(2, 0)), with: .color(.blue))
            var half = context
            half.clipToLayer(opacity: 0.5) { $0.fill(ellipse(cell(3, 0)), with: .color(.black)) }
            half.fill(Path(cell(3, 0)), with: .color(.red))
            // Row 1: a half-transparent layer, a stroked layer, an inverse inside a plain layer,
            // and two inverse layers.
            var soft = context
            soft.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(0, 1)), with: .color(.black.opacity(0.5))) }
            soft.fill(Path(cell(0, 1)), with: .color(.blue))
            var ring = context
            ring.clipToLayer(options: .inverse) { $0.stroke(ellipse(cell(1, 1)), with: .color(.black), lineWidth: 6) }
            ring.fill(Path(cell(1, 1)), with: .color(.green))
            var both = context
            both.clipToLayer { $0.fill(ellipse(cell(2, 1)), with: .color(.black)) }
            both.clipToLayer(options: .inverse) { $0.fill(Path(cell(2, 1).insetBy(dx: 24, dy: 0)), with: .color(.black)) }
            both.fill(Path(cell(2, 1)), with: .color(.purple))
            var twice = context
            twice.clipToLayer(options: .inverse) { $0.fill(Path(cell(3, 1).insetBy(dx: 24, dy: 0)), with: .color(.black)) }
            twice.clipToLayer(options: .inverse) { $0.fill(Path(cell(3, 1).insetBy(dx: 0, dy: 14)), with: .color(.black)) }
            twice.fill(Path(cell(3, 1)), with: .color(.orange))
            // Row 2: a gradient layer, a layer beside the drawing, a stroke and a translucent
            // fill under an inverse layer.
            var fade = context
            fade.clipToLayer(options: .inverse) {
                $0.fill(Path(cell(0, 2)), with: .linearGradient(Gradient(colors: [.black, .black.opacity(0)]),
                                                                 startPoint: CGPoint(x: cell(0, 2).minX, y: 0), endPoint: CGPoint(x: cell(0, 2).maxX, y: 0)))
            }
            fade.fill(Path(cell(0, 2)), with: .color(.red))
            var beside = context
            beside.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(0, 3)), with: .color(.black)) }
            beside.fill(Path(cell(1, 2)), with: .color(.blue))
            var stroked = context
            stroked.clipToLayer(options: .inverse) { $0.fill(Path(cell(2, 2).insetBy(dx: 20, dy: -10)), with: .color(.black)) }
            stroked.stroke(Path(cell(2, 2).insetBy(dx: 4, dy: 4)), with: .color(.black), lineWidth: 8)
            var faded = context
            faded.opacity = 0.5
            faded.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(3, 2)), with: .color(.black)) }
            faded.fill(Path(cell(3, 2)), with: .color(.purple))
            // Row 3: a moved context's inverse layer, and a layer over an earlier fill.
            var moved = context
            moved.translateBy(x: cell(0, 3).midX, y: cell(0, 3).midY)
            moved.rotate(by: .degrees(30))
            moved.clipToLayer(options: .inverse) { $0.fill(Path(CGRect(x: -8, y: -8, width: 16, height: 16)), with: .color(.black)) }
            moved.fill(Path(CGRect(x: -20, y: -15, width: 40, height: 30)), with: .color(.orange))
            context.fill(Path(cell(1, 3)), with: .color(.yellow))
            var over = context
            over.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(1, 3)), with: .color(.black)) }
            over.fill(Path(cell(1, 3)), with: .color(.blue))
            over.fill(Path(ellipseIn: cell(2, 3)), with: .color(.green))
        }
        .probe("canvas")
    }

    public static let all: [Fixture] = [basic, sizing, images, clipLayer]
}
