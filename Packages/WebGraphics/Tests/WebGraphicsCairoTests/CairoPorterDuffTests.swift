// The Cairo painter's Porter-Duff blend groups (a canvas context's copy, sourceIn, sourceOut,
// destinationIn, destinationAtop and xor): cairo's operators, confined to the group's bounds.
#if canImport(CCairo)
import Testing
import Foundation
import WebGraphics
import WebGraphicsCairo

@Suite @MainActor struct CairoPorterDuffTests {
    /// The Porter-Duff operators a canvas context has: a blend group in a mode that changes the
    /// destination where the group is clear composites over its bounds, and no further.
    @Test func porterDuffGroupsCompositeOverTheirBounds() {
        func paint(_ mode: BlendMode) -> OpaquePointer {
            var list = DisplayList()
            // The destination: blue over the left 60. The source: red over x 40 to 80, in a
            // group whose bounds are x 30 to 90, y 20 to 80.
            list.append(.fillRect(CGRect(x: 0, y: 0, width: 60, height: 100), RGBA(r: 0, g: 0, b: 255)))
            list.append(.beginBlend(mode, bounds: CGRect(x: 30, y: 20, width: 60, height: 60)))
            list.append(.fillRect(CGRect(x: 40, y: 20, width: 40, height: 60), RGBA(r: 255, g: 0, b: 0, a: 0.5)))
            list.append(.endGroup)
            return CairoPainter().image(of: list, size: CGSize(width: 100, height: 100), scale: 1).surface
        }
        // Sample points: blue under the source (50, 50), source alone (70, 50), blue inside the
        // bounds beside the source (35, 50), blue outside the bounds (10, 50) and (50, 10).
        func alphas(_ surface: OpaquePointer) -> [Double] {
            let points: [(Int, Int)] = [(50, 50), (70, 50), (35, 50), (10, 50), (50, 10)]
            return points.map { point in (CairoPainter.pixel(of: surface, x: point.0, y: point.1).alpha * 100).rounded() / 100 }
        }
        #expect(alphas(paint(.copy)) == [0.5, 0.5, 0, 1, 1])
        #expect(alphas(paint(.sourceIn)) == [0.5, 0, 0, 1, 1])
        #expect(alphas(paint(.sourceOut)) == [0, 0.5, 0, 1, 1])
        #expect(alphas(paint(.destinationIn)) == [0.5, 0, 0, 1, 1])
        #expect(alphas(paint(.destinationAtop)) == [0.5, 0.5, 0, 1, 1])
        #expect(alphas(paint(.xor)) == [0.5, 0.5, 1, 1, 1])
        let copied = CairoPainter.pixel(of: paint(.copy), x: 50, y: 50), kept = CairoPainter.pixel(of: paint(.destinationIn), x: 50, y: 50)
        #expect(copied.red == 1 && copied.blue == 0 && kept.red == 0 && kept.blue == 1, "\(copied) \(kept)")
    }
}
#endif
