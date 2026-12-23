// GraphicsContext's own blend modes, projection and shader filters, the newer shadings, a
// resolved text's shading and last baseline, clipping to a drawn layer, and ColorMatrix's named
// entries (Docs/elements/Canvas.md).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct GraphicsContextSurfaceTests {
    private func commands(_ renderer: @escaping (inout GraphicsContext, CGSize) -> Void) -> [String] {
        let runtime = Runtime()
        let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
        var entries: [String: RecordedTextEngine.Entry] = [:]
        entries[RecordedTextEngine.key(font: system13, width: nil, string: "Hi")] = .init(width: 14, height: 16, firstBaseline: 13, lastBaseline: 13)
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(Canvas(renderer: renderer).frame(width: 200, height: 100))
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    private let red = Color(red: 1, green: 0, blue: 0)
    private let square = Path(CGRect(x: 0, y: 0, width: 10, height: 10))

    @Test func blendModesCompositeAsTheDisplayListsModes() {
        #expect(GraphicsContext.BlendMode.multiply.rawValue == 1)
        #expect(GraphicsContext.BlendMode(rawValue: 27) == .plusLighter)
        #expect(GraphicsContext.BlendMode.clear._displayMode == .destinationOut)
        #expect(GraphicsContext.BlendMode.xor._displayMode == .xor)
        #expect(GraphicsContext.BlendMode(rawValue: 99)._displayMode == nil)
        let painted = commands { context, _ in
            var screened = context
            screened.blendMode = .screen
            screened.fill(square, with: .color(red))
            var copied = context
            copied.blendMode = .copy
            copied.fill(square, with: .color(red))
        }
        #expect(painted.filter { $0.hasPrefix("beginBlend(") }.count == 2)
        #expect(painted.contains { $0.hasPrefix("beginBlend(screen") } && painted.contains { $0.hasPrefix("beginBlend(copy") })
    }

    @Test func projectionFiltersMoveEachOperation() {
        let painted = commands { context, _ in
            var moved = context
            moved.addFilter(.projectionTransform(ProjectionTransform(CGAffineTransform(translationX: 30, y: 5))))
            moved.fill(square, with: .color(red))
            var shaded = context
            shaded.addFilter(.colorShader(ShaderLibrary.tint()))
            shaded.addFilter(.layerShader(ShaderLibrary.ripple(), maxSampleOffset: .zero))
            shaded.fill(Path(CGRect(x: 50, y: 50, width: 5, height: 5)), with: .color(red))
        }
        let concat = painted.firstIndex { $0 == "concat(1, 0, 0, 1, 30, 5)" }
        let fill = painted.firstIndex { $0 == "fillPath(5 elements) #FF0000" }
        #expect(concat != nil && fill != nil && concat! < fill!, "\(painted)")
        // Shader filters leave the drawing as it is.
        #expect(painted.filter { $0 == "fillPath(5 elements) #FF0000" }.count == 2, "\(painted)")
    }

    @Test func newerShadings() {
        let painted = commands { context, _ in
            context.fill(square, with: .palette([.color(red), .color(.blue)]))
            context.fill(Path(CGRect(x: 20, y: 0, width: 10, height: 10)), with: .backdrop)
            context.fill(Path(CGRect(x: 40, y: 0, width: 10, height: 10)), with: .shader(ShaderLibrary.noise(), bounds: .zero))
        }
        // The palette's first shading; the blue never draws.
        #expect(painted.filter { $0 == "fillPath(5 elements) #FF0000" }.count == 1, "\(painted)")
        #expect(!painted.contains { $0.hasSuffix("#0088FF") }, "\(painted)")
    }

    @Test func resolvedTextShadingReplacesRunColours() {
        var baselines: (CGFloat, CGFloat) = (0, 0)
        let painted = commands { context, _ in
            var text = context.resolve(Text("Hi").foregroundColor(.blue))
            if case .foreground = text.shading.kind {} else { Issue.record("a resolved text starts with the foreground shading") }
            text.shading = .color(red)
            context.draw(text, at: CGPoint(x: 50, y: 50))
            let size = CGSize(width: 100, height: 100)
            baselines = (text.firstBaseline(in: size), text.lastBaseline(in: size))
        }
        #expect(painted.contains { $0.hasPrefix("drawText(\"Hi\"") && $0.hasSuffix("#FF0000)") }, "\(painted)")
        #expect(baselines.1 >= baselines.0)
    }

    @Test func clipToLayerMasksWhatFollows() {
        let painted = commands { context, _ in
            context.clipToLayer(opacity: 0.5) { layer in
                layer.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 40, height: 40)), with: .color(.black))
            }
            context.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 40)), with: .color(red))
        }
        let mask = painted.firstIndex { $0.hasPrefix("beginMask") }
        let masked = painted.firstIndex { $0 == "beginMasked" }
        let fill = painted.firstIndex { $0 == "fillPath(5 elements) #FF0000" }
        #expect(mask != nil && masked != nil && fill != nil && mask! < masked! && masked! < fill!, "\(painted)")
        #expect(painted.contains { $0 == "beginGroup(opacity: 0.5)" })
        // The layer itself isn't drawn outside the mask.
        #expect(painted.filter { $0.hasPrefix("fillPath(") && $0.hasSuffix("#000000") }.count == 1, "\(painted)")
    }

    private struct LayerFailed: Error {}

    @Test func aLayerThatThrowsLeavesNothingBehind() {
        var caught = false
        let painted = commands { context, _ in
            do {
                try context.clipToLayer { layer in
                    layer.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 40)), with: .color(Color(red: 1, green: 0, blue: 0)))
                    throw LayerFailed()
                }
            } catch {
                caught = error is LayerFailed
            }
            context.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 40)), with: .color(Color(red: 0, green: 0, blue: 1)))
        }
        #expect(caught)
        #expect(!painted.contains { $0.hasSuffix("#FF0000") }, "\(painted)")
        #expect(!painted.contains { $0.hasPrefix("beginMask") }, "\(painted)")
        #expect(painted.contains { $0.hasPrefix("fillPath(") && $0.hasSuffix("#0000FF") }, "\(painted)")
    }

    @Test func colorMatrixNamedEntries() {
        var matrix = ColorMatrix()
        #expect(matrix.r1 == 1 && matrix.g2 == 1 && matrix.b3 == 1 && matrix.a4 == 1 && matrix.r5 == 0)
        matrix.r5 = 0.5
        matrix.a1 = 0.25
        #expect(matrix.values[4] == 0.5 && matrix.values[15] == 0.25)
        let options: GraphicsContext.BlurOptions = [.opaque, .dithersResult]
        #expect(options.contains(.dithersResult))
    }
}
#endif
