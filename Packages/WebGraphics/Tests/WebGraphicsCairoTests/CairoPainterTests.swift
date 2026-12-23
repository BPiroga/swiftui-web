// The Cairo painter (pf-linux): a display list rasterised into an image surface comes out with
// the right pixels — fills, rounded corners, paths, strokes, gradients, clips, transforms,
// opacity groups, blend modes, masks and text.
#if canImport(CCairo)
import Testing
import Foundation
import WebGraphics
import WebGraphicsCairo

@Suite @MainActor struct CairoPainterTests {
    private func pixel(_ surface: OpaquePointer, _ x: Int, _ y: Int) -> (Int, Int, Int, Double) {
        let p = CairoPainter.pixel(of: surface, x: x, y: y)
        return (Int((p.red * 255).rounded()), Int((p.green * 255).rounded()), Int((p.blue * 255).rounded()), p.alpha)
    }

    @Test func fillsClipsAndGroups() {
        var list = DisplayList()
        list.append(.fillRect(CGRect(x: 0, y: 0, width: 100, height: 100), RGBA(r: 255, g: 255, b: 255)))
        list.append(.fillRect(CGRect(x: 10, y: 10, width: 30, height: 30), RGBA(r: 255, g: 0, b: 0)))
        list.append(.fillRRect(CGRect(x: 50, y: 10, width: 40, height: 40), cornerRadius: 20, RGBA(r: 0, g: 0, b: 255)))
        list.append(.save)
        list.append(.clipRect(CGRect(x: 0, y: 60, width: 20, height: 40)))
        list.append(.fillRect(CGRect(x: 0, y: 60, width: 100, height: 40), RGBA(r: 0, g: 255, b: 0)))
        list.append(.restore)
        list.append(.beginGroup(opacity: 0.5))
        list.append(.fillRect(CGRect(x: 60, y: 60, width: 30, height: 30), RGBA(r: 0, g: 0, b: 0)))
        list.append(.endGroup)
        let painter = CairoPainter()
        let (surface, width, height) = painter.image(of: list, size: CGSize(width: 100, height: 100), scale: 1)
        #expect(width == 100 && height == 100)
        #expect(pixel(surface, 20, 20) == (255, 0, 0, 1))
        // The rounded rect's corner is outside the circle; its centre is blue.
        #expect(pixel(surface, 70, 30) == (0, 0, 255, 1) && pixel(surface, 51, 11) == (255, 255, 255, 1))
        // The clip keeps the green inside 20 wide.
        #expect(pixel(surface, 10, 80) == (0, 255, 0, 1) && pixel(surface, 40, 80) == (255, 255, 255, 1))
        // Half-opaque black over white is mid grey.
        let grey = pixel(surface, 75, 75)
        #expect(abs(grey.0 - 128) <= 1 && grey.3 == 1, "\(grey)")
        #expect(CairoPainter.writePNG(surface, to: NSTemporaryDirectory() + "cairo-fills.png"))
    }

    @Test func pathsStrokesGradientsAndText() {
        var list = DisplayList()
        list.append(.fillRect(CGRect(x: 0, y: 0, width: 120, height: 80), RGBA(r: 255, g: 255, b: 255)))
        var triangle = Path()
        triangle.move(to: CGPoint(x: 10, y: 70))
        triangle.addLine(to: CGPoint(x: 50, y: 10))
        triangle.addLine(to: CGPoint(x: 90, y: 70))
        triangle.closeSubpath()
        list.append(.fillPath(triangle, RGBA(r: 0, g: 128, b: 0)))
        var line = Path()
        line.move(to: CGPoint(x: 0, y: 75))
        line.addLine(to: CGPoint(x: 120, y: 75))
        list.append(.strokePath(line, style: StrokeStyle(lineWidth: 4), RGBA(r: 0, g: 0, b: 0)))
        let gradient = DisplayGradient(kind: .linear(start: CGPoint(x: 100, y: 0), end: CGPoint(x: 120, y: 0)),
                                       stops: [DisplayGradient.Stop(location: 0, color: RGBA(r: 255, g: 0, b: 0)), DisplayGradient.Stop(location: 1, color: RGBA(r: 0, g: 0, b: 255))])
        list.append(.fillGradient(Path(CGRect(x: 100, y: 0, width: 20, height: 20)), gradient))
        list.append(.drawText("Hi", DisplayFont(ResolvedFont(family: "system", size: 20, weight: FontWeight(700), italic: false, textStyle: nil)), origin: CGPoint(x: 95, y: 60), RGBA(r: 0, g: 0, b: 0)))
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 120, height: 80), scale: 2)
        // At scale 2 the pixel grid doubles.
        #expect(pixel(surface, 100, 100) == (0, 128, 0, 1), "inside the triangle")
        #expect(pixel(surface, 20, 40) == (255, 255, 255, 1), "outside it")
        #expect(pixel(surface, 60, 150) == (0, 0, 0, 1), "on the stroke")
        let left = pixel(surface, 201, 10), right = pixel(surface, 238, 10)
        #expect(left.0 > 200 && left.2 < 60 && right.2 > 200 && right.0 < 60, "the gradient runs red to blue: \(left) \(right)")
        // The text put ink somewhere in its box.
        var ink = 0
        for y in 80..<120 { for x in 190..<240 where pixel(surface, x, y).0 < 128 { ink += 1 } }
        #expect(ink > 20, "text drawn: \(ink) dark pixels")
    }

    @Test func blendModesAndMasks() {
        var list = DisplayList()
        list.append(.fillRect(CGRect(x: 0, y: 0, width: 60, height: 60), RGBA(r: 200, g: 200, b: 200)))
        list.append(.beginBlend(.multiply, bounds: CGRect(x: 0, y: 0, width: 60, height: 60)))
        list.append(.fillRect(CGRect(x: 0, y: 0, width: 30, height: 60), RGBA(r: 128, g: 128, b: 128)))
        list.append(.endGroup)
        list.append(.beginMask(bounds: CGRect(x: 30, y: 0, width: 30, height: 60)))
        list.append(.fillRect(CGRect(x: 30, y: 0, width: 30, height: 30), RGBA(r: 0, g: 0, b: 0)))
        list.append(.beginMasked)
        list.append(.fillRect(CGRect(x: 30, y: 0, width: 30, height: 60), RGBA(r: 255, g: 0, b: 0)))
        list.append(.endGroup)
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 60, height: 60), scale: 1)
        let multiplied = pixel(surface, 10, 10)
        #expect(abs(multiplied.0 - 100) <= 2, "200 × 128 / 255: \(multiplied)")
        #expect(pixel(surface, 45, 10) == (255, 0, 0, 1), "inside the mask")
        #expect(pixel(surface, 45, 50) == (200, 200, 200, 1), "outside the mask")
    }

    /// A colour matrix filters its group's pixels inside the group's box: at scale 2 and under
    /// a clip, where the group's surface starts at the clip's corner.
    @Test func colourMatrixFilters() {
        var list = DisplayList()
        list.append(.save)
        list.append(.clipRect(CGRect(x: 20, y: 20, width: 60, height: 60)))
        // Red and green swapped, blue and alpha kept.
        let swap = ColorMatrix([0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0])
        list.append(.beginFilter(.colorMatrix(swap), bounds: CGRect(x: 20, y: 20, width: 40, height: 40)))
        list.append(.fillRect(CGRect(x: 10, y: 10, width: 80, height: 80), RGBA(r: 255, g: 0, b: 0)))
        list.append(.endGroup)
        list.append(.restore)
        // A threshold as a canvas records one: the colour where the alpha is over a half.
        let cut = ColorMatrix([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 128, -63])
        for (x, alpha) in [(0.0, 0.3), (10.0, 0.7)] {
            list.append(.beginFilter(.colorMatrix(cut), bounds: CGRect(x: x, y: 90, width: 10, height: 10)))
            list.append(.fillRect(CGRect(x: x, y: 90, width: 10, height: 10), RGBA(r: 255, g: 0, b: 0, a: alpha)))
            list.append(.endGroup)
        }
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 100, height: 100), scale: 2)
        #expect(pixel(surface, 80, 80) == (0, 255, 0, 1), "inside the filter's box: red became green")
        #expect(pixel(surface, 118, 118) == (0, 255, 0, 1), "just inside the box's far corner")
        #expect(pixel(surface, 140, 140) == (255, 0, 0, 1), "inside the clip, outside the box: as drawn")
        #expect(pixel(surface, 30, 30).3 == 0, "outside the clip")
        #expect(pixel(surface, 10, 190).3 == 0, "under the threshold: nothing")
        #expect(pixel(surface, 30, 190) == (0, 0, 255, 1), "over it: the colour, opaque")
    }

    /// A blur spreads its group about three sigma and keeps what it had: the middle of a
    /// square stays solid, its edge is half covered, and an opaque blur keeps the square's alpha.
    @Test func blurFilters() {
        var list = DisplayList()
        list.append(.beginFilter(.blur(radius: 4, opaque: false), bounds: CGRect(x: 30, y: 30, width: 40, height: 40)))
        list.append(.fillRect(CGRect(x: 30, y: 30, width: 40, height: 40), RGBA(r: 0, g: 0, b: 0)))
        list.append(.endGroup)
        list.append(.beginFilter(.blur(radius: 4, opaque: true), bounds: CGRect(x: 100, y: 30, width: 40, height: 40)))
        list.append(.fillRect(CGRect(x: 100, y: 30, width: 20, height: 40), RGBA(r: 255, g: 0, b: 0)))
        list.append(.fillRect(CGRect(x: 120, y: 30, width: 20, height: 40), RGBA(r: 0, g: 0, b: 255)))
        list.append(.endGroup)
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 160, height: 100), scale: 1)
        #expect(pixel(surface, 50, 50).3 > 0.99, "the middle stays solid")
        let edge = pixel(surface, 30, 50).3, near = pixel(surface, 26, 50).3, far = pixel(surface, 14, 50).3
        #expect(abs(edge - 0.5) < 0.08, "the edge is half covered: \(edge)")
        // A Gaussian of sigma 4 leaves about 16 % one sigma out and nothing visible past three.
        #expect(abs(near - 0.16) < 0.06 && far < 0.01, "\(near) \(far)")
        #expect(pixel(surface, 8, 50).3 == 0, "past the group's box and its reach")
        // The opaque blur: alpha as drawn, the colours mixed across the seam.
        let seam = pixel(surface, 120, 50), outside = pixel(surface, 98, 50)
        #expect(seam.3 == 1 && seam.0 > 90 && seam.0 < 165 && seam.2 > 90 && seam.2 < 165, "\(seam)")
        #expect(outside.3 == 0 && pixel(surface, 101, 50) == (255, 0, 0, 1), "\(outside)")
    }

    /// The gooey look: a threshold around a blur joins two squares that almost touch.
    @Test func thresholdOverBlurJoinsShapes() {
        var list = DisplayList()
        let cut = ColorMatrix([0, 0, 0, 0, 1, 0, 0, 0, 0, 0.5, 0, 0, 0, 0, 0, 0, 0, 0, 128, -63])
        list.append(.beginFilter(.colorMatrix(cut), bounds: CGRect(x: 8, y: 8, width: 84, height: 44)))
        list.append(.beginFilter(.blur(radius: 4, opaque: false), bounds: CGRect(x: 20, y: 20, width: 60, height: 20)))
        list.append(.fillRect(CGRect(x: 20, y: 20, width: 28, height: 20), RGBA(r: 0, g: 0, b: 0)))
        list.append(.fillRect(CGRect(x: 52, y: 20, width: 28, height: 20), RGBA(r: 0, g: 0, b: 0)))
        list.append(.endGroup)
        list.append(.endGroup)
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 100, height: 60), scale: 1)
        #expect(pixel(surface, 50, 30) == (255, 128, 0, 1), "the gap between the squares is filled")
        #expect(pixel(surface, 50, 14).3 == 0 && pixel(surface, 14, 30).3 == 0, "the halo is cut away")
        #expect(pixel(surface, 30, 30) == (255, 128, 0, 1))
    }

    /// An inverse `clipToLayer` as a canvas records it: the mask is a cover with the layer
    /// erased from it (`destinationOut`), here at half opacity.
    @Test func inverseLayerMask() {
        var list = DisplayList()
        let box = CGRect(x: 0, y: 0, width: 60, height: 60)
        list.append(.fillRect(box, RGBA(r: 255, g: 255, b: 255)))
        list.append(.beginMask(bounds: box))
        list.append(.fillRect(box.insetBy(dx: -1, dy: -1), RGBA(r: 0, g: 0, b: 0)))
        list.append(.beginBlend(.destinationOut, bounds: box.insetBy(dx: -1, dy: -1)))
        list.append(.fillRect(CGRect(x: 0, y: 0, width: 20, height: 60), RGBA(r: 0, g: 0, b: 0)))
        list.append(.beginGroup(opacity: 0.5))
        list.append(.fillRect(CGRect(x: 20, y: 0, width: 20, height: 60), RGBA(r: 0, g: 0, b: 0)))
        list.append(.endGroup)
        list.append(.endGroup)
        list.append(.beginMasked)
        list.append(.fillRect(box, RGBA(r: 255, g: 0, b: 0)))
        list.append(.endGroup)
        let painter = CairoPainter()
        let (surface, _, _) = painter.image(of: list, size: CGSize(width: 60, height: 60), scale: 1)
        #expect(pixel(surface, 10, 30) == (255, 255, 255, 1), "under the layer: nothing drawn")
        let half = pixel(surface, 30, 30)
        #expect(half.0 == 255 && abs(half.1 - 128) <= 2 && abs(half.2 - 128) <= 2, "under the half layer: half the red \(half)")
        #expect(pixel(surface, 50, 30) == (255, 0, 0, 1), "beside the layer: all of it")
    }
}
#endif

#if canImport(CCairo)
@Suite @MainActor struct CairoTextEngineTests {
    @Test func measuresAndWraps() {
        let engine = CairoTextEngine()
        let font = ResolvedFont(family: "system", size: 17, weight: FontWeight(400), italic: false, textStyle: nil)
        let one = engine.layout("Hello", font: font, width: nil)
        #expect(one.lines.count == 1 && one.size.width > 20 && one.size.width < 80, "\(one.size)")
        let wrapped = engine.layout("Hello wrapping world of text", font: font, width: 90)
        #expect(wrapped.lines.count >= 2 && wrapped.size.width <= 90)
        #expect(engine.metrics(for: font).lineHeight > 15)
    }
}
#endif
