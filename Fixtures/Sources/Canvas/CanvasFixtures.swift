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

    private struct LayerStopped: Error {}

    /// `drawLayer`: what the closure draws is one layer, composited into the context with the
    /// context's opacity, filters, blend mode and clips applied once to the whole of it.
    public static let drawLayer = Fixture("canvas/draw-layer", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func left(_ rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.minX, y: rect.minY, width: 40, height: 40)) }
            func right(_ rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.minX + 20, y: rect.minY, width: 40, height: 40)) }
            // Row 0: half opacity over a layer and over each fill, a blur and a shadow over a layer.
            var faded = context
            faded.opacity = 0.5
            faded.drawLayer { layer in
                layer.fill(left(cell(0, 0)), with: .color(.red))
                layer.fill(right(cell(0, 0)), with: .color(.red))
            }
            faded.fill(left(cell(1, 0)), with: .color(.red))
            faded.fill(right(cell(1, 0)), with: .color(.red))
            var blurred = context
            blurred.addFilter(.blur(radius: 3))
            blurred.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(2, 0).minX + 5, y: cell(2, 0).minY + 5, width: 25, height: 30)), with: .color(.blue))
                layer.fill(Path(CGRect(x: cell(2, 0).minX + 30, y: cell(2, 0).minY + 5, width: 25, height: 30)), with: .color(.yellow))
            }
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black, radius: 2, x: 6, y: 6))
            shadowed.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(3, 0).minX, y: cell(3, 0).minY, width: 30, height: 20)), with: .color(.green))
                layer.fill(Path(CGRect(x: cell(3, 0).minX + 15, y: cell(3, 0).minY + 10, width: 30, height: 20)), with: .color(.orange))
            }
            // Row 1: a blend mode, a clip and a layer mask over a layer, and the state a layer starts with.
            context.fill(Path(cell(0, 1)), with: .color(.yellow))
            var multiplied = context
            multiplied.blendMode = .multiply
            multiplied.drawLayer { layer in
                layer.fill(left(cell(0, 1)), with: .color(.cyan))
                layer.fill(right(cell(0, 1)), with: .color(.pink))
            }
            var clipped = context
            clipped.clip(to: Path(ellipseIn: cell(1, 1)))
            clipped.drawLayer { layer in
                layer.fill(Path(cell(1, 1)), with: .color(.purple))
                layer.fill(Path(cell(1, 1).insetBy(dx: 20, dy: 0)), with: .color(.white))
            }
            var masked = context
            masked.clipToLayer(opacity: 0.5) { $0.fill(Path(ellipseIn: cell(2, 1)), with: .color(.black)) }
            masked.drawLayer { layer in
                layer.fill(left(cell(2, 1)), with: .color(.blue))
                layer.fill(right(cell(2, 1)), with: .color(.blue))
            }
            var state = context
            state.opacity = 0.5
            state.blendMode = .multiply
            state.translateBy(x: cell(3, 1).minX, y: cell(3, 1).minY)
            state.clip(to: Path(CGRect(x: 0, y: 0, width: 60, height: 40)))
            state.addFilter(.brightness(0))
            let outer = state
            state.drawLayer { layer in
                func mark(_ index: Int, _ same: Bool) {
                    layer.fill(Path(CGRect(x: CGFloat(index % 3) * 20 + 2, y: CGFloat(index / 3) * 20 + 2, width: 16, height: 16)), with: .color(same ? .green : .red))
                }
                mark(0, layer.opacity == 1)
                mark(1, layer.blendMode == .normal)
                mark(2, layer.transform == outer.transform)
                mark(3, layer.clipBoundingRect == outer.clipBoundingRect)
                mark(4, layer.clipBoundingRect.width > 1000)
                mark(5, layer.opacity == 0.5)
            }
            // Row 2: opacity set inside a faded layer, a rotated context's layer, layers in layers,
            // and a filter added inside a layer that ends with it.
            var twice = context
            twice.opacity = 0.5
            twice.drawLayer { layer in
                layer.fill(left(cell(0, 2)), with: .color(.red))
                layer.opacity = 0.5
                layer.fill(right(cell(0, 2)), with: .color(.red))
            }
            var turned = context
            turned.translateBy(x: cell(1, 2).midX, y: cell(1, 2).midY)
            turned.rotate(by: .degrees(20))
            turned.opacity = 0.5
            turned.drawLayer { layer in
                layer.fill(Path(CGRect(x: -20, y: -12, width: 30, height: 24)), with: .color(.orange))
                layer.translateBy(x: 10, y: 0)
                layer.fill(Path(CGRect(x: -10, y: -12, width: 30, height: 24)), with: .color(.orange))
            }
            var nested = context
            nested.opacity = 0.5
            nested.drawLayer { layer in
                layer.fill(left(cell(2, 2)), with: .color(.green))
                layer.opacity = 0.5
                layer.drawLayer { inner in
                    inner.fill(right(cell(2, 2)), with: .color(.blue))
                    inner.fill(Path(cell(2, 2).insetBy(dx: 10, dy: 15)), with: .color(.blue))
                }
            }
            var scoped = context
            scoped.drawLayer { layer in
                layer.addFilter(.blur(radius: 3))
                layer.fill(Path(CGRect(x: cell(3, 2).minX + 5, y: cell(3, 2).minY + 8, width: 22, height: 24)), with: .color(.purple))
            }
            scoped.fill(Path(CGRect(x: cell(3, 2).minX + 33, y: cell(3, 2).minY + 8, width: 22, height: 24)), with: .color(.purple))
            // Row 3: a blur over two shapes in one layer, a colour filter over a layer, a stroke
            // in a faded layer, an empty layer, and a layer whose closure throws after drawing.
            var merged = context
            merged.addFilter(.blur(radius: 4))
            merged.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 3).minX + 4, y: cell(0, 3).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 3).minX + 32, y: cell(0, 3).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            var grey = context
            grey.addFilter(.grayscale(1))
            grey.opacity = 0.5
            grey.drawLayer { layer in
                layer.fill(left(cell(1, 3)), with: .color(.red))
                layer.fill(right(cell(1, 3)), with: .color(.blue))
            }
            var outlined = context
            outlined.opacity = 0.5
            outlined.drawLayer { layer in
                layer.fill(Path(cell(2, 3).insetBy(dx: 6, dy: 6)), with: .color(.blue))
                layer.stroke(Path(cell(2, 3).insetBy(dx: 6, dy: 6)), with: .color(.blue), lineWidth: 8)
            }
            var empty = context
            empty.opacity = 0.5
            empty.drawLayer { _ in }
            empty.fill(Path(CGRect(x: cell(3, 3).minX, y: cell(3, 3).minY, width: 28, height: 40)), with: .color(.gray))
            try? context.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(3, 3).minX + 32, y: cell(3, 3).minY, width: 28, height: 40)), with: .color(.red))
                throw LayerStopped()
            }
        }
        .probe("canvas")
    }

    /// `Filter.alphaThreshold`: what a filtered operation covers with an alpha inside the range
    /// is painted in the filter's colour, the rest not at all.
    public static let alphaThreshold = Fixture("canvas/alpha-threshold", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func fade(_ rect: CGRect, _ color: Color = .black) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors: [color.opacity(0), color]), startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0))
            }
            // Row 0: an opaque fill, fills under and over the minimum, and a fade cut at a half.
            var plain = context
            plain.addFilter(.alphaThreshold(min: 0.5))
            plain.fill(Path(cell(0, 0)), with: .color(.blue))
            var under = context
            under.addFilter(.alphaThreshold(min: 0.5, color: .red))
            under.fill(Path(cell(1, 0)), with: .color(.blue.opacity(0.3)))
            var over = context
            over.addFilter(.alphaThreshold(min: 0.5, color: .red))
            over.fill(Path(cell(2, 0)), with: .color(.blue.opacity(0.7)))
            var cut = context
            cut.addFilter(.alphaThreshold(min: 0.5, color: .blue))
            cut.fill(Path(cell(3, 0)), with: fade(cell(3, 0)))
            // Row 1: a band between two alphas, an ellipse's edge, a translucent colour, and two
            // blurred circles in one layer.
            var band = context
            band.addFilter(.alphaThreshold(min: 0.25, max: 0.75, color: .green))
            band.fill(Path(cell(0, 1)), with: fade(cell(0, 1)))
            var edge = context
            edge.addFilter(.alphaThreshold(min: 0.5, color: .purple))
            edge.fill(Path(ellipseIn: cell(1, 1)), with: .color(.black))
            var soft = context
            soft.addFilter(.alphaThreshold(min: 0.5, color: .red.opacity(0.5)))
            soft.fill(Path(cell(2, 1)), with: .color(.black))
            var drops = context
            drops.addFilter(.alphaThreshold(min: 0.5, color: .orange))
            drops.addFilter(.blur(radius: 4))
            drops.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(3, 1).minX + 4, y: cell(3, 1).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(3, 1).minX + 32, y: cell(3, 1).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            // Row 2: the blur added before the threshold, a faded context, two colours under one
            // threshold, and a blurred rect cut at a half.
            var reversed = context
            reversed.addFilter(.blur(radius: 4))
            reversed.addFilter(.alphaThreshold(min: 0.5, color: .orange))
            reversed.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 2).minX + 4, y: cell(0, 2).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 2).minX + 32, y: cell(0, 2).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            var faded = context
            faded.opacity = 0.4
            faded.addFilter(.alphaThreshold(min: 0.5, color: .blue))
            faded.fill(Path(cell(1, 2)), with: .color(.black))
            var mixed = context
            mixed.addFilter(.alphaThreshold(min: 0.5, color: .gray))
            mixed.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(2, 2).minX, y: cell(2, 2).minY, width: 30, height: 40)), with: .color(.red))
                layer.fill(Path(CGRect(x: cell(2, 2).minX + 30, y: cell(2, 2).minY, width: 30, height: 40)), with: .color(.blue.opacity(0.8)))
            }
            var rounded = context
            rounded.addFilter(.alphaThreshold(min: 0.5, color: .purple))
            rounded.addFilter(.blur(radius: 4))
            rounded.fill(Path(cell(3, 2).insetBy(dx: 6, dy: 6)), with: .color(.black))
            // Row 3: a fade cut low and cut high, a coloured fade cut by its alpha alone, and a
            // band that an opaque fill is above.
            var low = context
            low.addFilter(.alphaThreshold(min: 0.1, color: .red))
            low.fill(Path(cell(0, 3)), with: fade(cell(0, 3)))
            var high = context
            high.addFilter(.alphaThreshold(min: 0.9, color: .red))
            high.fill(Path(cell(1, 3)), with: fade(cell(1, 3)))
            var coloured = context
            coloured.addFilter(.alphaThreshold(min: 0.5, color: .green))
            coloured.fill(Path(cell(2, 3)), with: fade(cell(2, 3), .white))
            var above = context
            above.addFilter(.alphaThreshold(min: 0.2, max: 0.6, color: .blue))
            above.fill(Path(cell(3, 3)), with: .color(.black))
            above.fill(Path(cell(3, 3).insetBy(dx: 15, dy: 10)), with: .color(.black.opacity(0.4)))
        }
        .probe("canvas")
    }

    /// `clip(to:style:options:)` with `.inverse`: the drawing is kept outside the path. Row 0:
    /// an ellipse, an even-odd ring, an inverse inside a plain clip, two inverse clips. Row 1:
    /// a clip made before a translation, a stroke at half opacity, a layer, a clip beside the
    /// drawing. Row 2: what `clipBoundingRect` reports (a mark's colour names the answer).
    public static let clipInverse = Fixture("canvas/clip-inverse", size: CGSize(width: 320, height: 180)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func ellipse(_ rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: 12, dy: 6)) }
            var hole = context
            hole.clip(to: ellipse(cell(0, 0)), options: .inverse)
            hole.fill(Path(cell(0, 0)), with: .color(.red))
            var ring = context
            var rings = Path(ellipseIn: cell(1, 0).insetBy(dx: 4, dy: 2))
            rings.addEllipse(in: cell(1, 0).insetBy(dx: 18, dy: 10))
            ring.clip(to: rings, style: FillStyle(eoFill: true), options: .inverse)
            ring.fill(Path(cell(1, 0)), with: .color(.blue))
            var both = context
            both.clip(to: ellipse(cell(2, 0)))
            both.clip(to: Path(cell(2, 0).insetBy(dx: 24, dy: 0)), options: .inverse)
            both.fill(Path(cell(2, 0)), with: .color(.purple))
            var twice = context
            twice.clip(to: Path(cell(3, 0).insetBy(dx: 24, dy: 0)), options: .inverse)
            twice.clip(to: Path(cell(3, 0).insetBy(dx: 0, dy: 14)), options: .inverse)
            twice.fill(Path(cell(3, 0)), with: .color(.orange))

            var moved = context
            moved.clip(to: ellipse(cell(0, 1)), options: .inverse)
            moved.translateBy(x: 10, y: 0)
            moved.fill(Path(cell(0, 1).insetBy(dx: 10, dy: 0)), with: .color(.green))
            var faded = context
            faded.opacity = 0.5
            faded.clip(to: Path(cell(1, 1).insetBy(dx: 20, dy: -10)), options: .inverse)
            faded.stroke(Path(cell(1, 1).insetBy(dx: 4, dy: 4)), with: .color(.black), lineWidth: 8)
            var layered = context
            layered.clip(to: ellipse(cell(2, 1)), options: .inverse)
            layered.opacity = 0.5
            layered.drawLayer { layer in
                layer.fill(Path(cell(2, 1).insetBy(dx: 0, dy: 8)), with: .color(.red))
                layer.fill(Path(cell(2, 1).insetBy(dx: 16, dy: 0)), with: .color(.blue))
            }
            var beside = context
            beside.clip(to: ellipse(cell(3, 2)), options: .inverse)
            beside.fill(Path(cell(3, 1)), with: .color(.blue))

            func near(_ a: CGRect, _ b: CGRect) -> Bool {
                abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.maxX - b.maxX) < 0.5 && abs(a.maxY - b.maxY) < 0.5
            }
            func mark(_ column: Int, _ color: Color) { context.fill(Path(cell(column, 2).insetBy(dx: 15, dy: 10)), with: .color(color)) }
            // An inverse clip alone: the path's box (green), the context's box before it (blue),
            // an empty or null box (orange), or something else (red).
            let before = context.clipBoundingRect
            var alone = context
            let box = cell(0, 2)
            alone.clip(to: Path(box), options: .inverse)
            let after = alone.clipBoundingRect
            mark(0, near(after, box) ? .green : near(after, before) || after == before ? .blue : after.isEmpty || after.isNull ? .orange : .red)
            // An inverse clip that overlaps a plain one: the plain clip's box (green), the
            // overlap (blue), the inverse path's box (orange), or something else (red).
            var mixed = context
            let outer = cell(1, 2), cut = cell(1, 2).offsetBy(dx: 20, dy: 0)
            mixed.clip(to: Path(outer))
            mixed.clip(to: Path(cut), options: .inverse)
            let reported = mixed.clipBoundingRect
            mark(1, near(reported, outer) ? .green : near(reported, outer.intersection(cut)) ? .blue : near(reported, cut) ? .orange : .red)
            // An inverse clip that covers the whole plain clip: nothing is left to draw in. The
            // plain clip's box (green), empty or null (blue), or something else (red).
            var covered = context
            covered.clip(to: Path(cell(2, 2)))
            covered.clip(to: Path(cell(2, 2).insetBy(dx: -5, dy: -5)), options: .inverse)
            let left = covered.clipBoundingRect
            mark(2, near(left, cell(2, 2)) ? .green : left.isEmpty || left.isNull ? .blue : .red)
            covered.fill(Path(cell(2, 2)), with: .color(.black))
        }
        .probe("canvas")
    }

    public static let all: [Fixture] = [basic, sizing, images, clipLayer, drawLayer, alphaThreshold, clipInverse]
}
