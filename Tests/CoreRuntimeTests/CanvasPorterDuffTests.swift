// A canvas context's Porter-Duff blend modes (`canvas/porter-duff`, Docs/elements/Canvas.md):
// the display list's modes they record, and the shape of a fill or stroke as the clip that
// confines the modes that change the canvas where the source is clear.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct CanvasPorterDuffTests {
    private func commands(_ renderer: @escaping (inout GraphicsContext, CGSize) -> Void) -> [String] {
        let runtime = Runtime()
        runtime.mount(Canvas(renderer: renderer).frame(width: 200, height: 100))
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    private let red = Color(red: 1, green: 0, blue: 0)
    private let circle = Path(ellipseIn: CGRect(x: 0, y: 0, width: 10, height: 10))

    @Test func everyOperatorHasItsOwnMode() {
        typealias Mode = GraphicsContext.BlendMode
        #expect(Mode.copy._displayMode == .copy && Mode.sourceIn._displayMode == .sourceIn && Mode.sourceOut._displayMode == .sourceOut)
        #expect(Mode.destinationIn._displayMode == .destinationIn && Mode.destinationAtop._displayMode == .destinationAtop && Mode.xor._displayMode == .xor)
        #expect(Mode.sourceAtop._displayMode == .sourceAtop && Mode.destinationOver._displayMode == .destinationOver)
        // The display list encodes a mode by its position: the new ones follow the old.
        #expect(WebGraphics.BlendMode.plusLighter._index == 20 && WebGraphics.BlendMode.copy._index == 21 && WebGraphics.BlendMode.xor._index == 26)
        let whole = WebGraphics.BlendMode.allCases.filter(\._changesDestinationUnderClearSource)
        #expect(whole == [.copy, .sourceIn, .sourceOut, .destinationIn, .destinationAtop])
    }

    /// Core Graphics composites a fill inside its shape only. The modes that would change the
    /// canvas where the source is clear are confined by the shape as a clip, the colour filling
    /// the shape's box inside it.
    @Test func aFillIsConfinedToItsShape() {
        for mode in [GraphicsContext.BlendMode.copy, .sourceIn, .sourceOut, .destinationIn, .destinationAtop] {
            let painted = commands { context, _ in
                var blended = context
                blended.blendMode = mode
                blended.fill(circle, with: .color(red))
            }
            let clip = painted.firstIndex { $0.hasPrefix("clipPath(") }
            let blend = painted.firstIndex { $0.hasPrefix("beginBlend(") }
            let fill = painted.firstIndex { $0.hasPrefix("fillRect(") }
            #expect(clip != nil && blend != nil && fill != nil && clip! < blend! && blend! < fill!, "\(mode): \(painted)")
            #expect(!painted.contains { $0.hasPrefix("fillPath(") }, "\(mode): \(painted)")
        }
        // The other modes leave the canvas alone where the source is clear: no clip.
        for mode in [GraphicsContext.BlendMode.xor, .sourceAtop, .destinationOver, .destinationOut, .multiply] {
            let painted = commands { context, _ in
                var blended = context
                blended.blendMode = mode
                blended.fill(circle, with: .color(red))
            }
            #expect(!painted.contains { $0.hasPrefix("clipPath(") } && painted.contains { $0.hasPrefix("fillPath(") }, "\(mode): \(painted)")
        }
    }

    /// The destination is the canvas's own drawing, as in SwiftUI: a canvas that blends with a
    /// mode reading the destination's alpha paints in a group, any other straight onto the page.
    @Test func aCanvasThatReadsItsDestinationPaintsInAGroup() {
        for mode in [GraphicsContext.BlendMode.sourceIn, .xor, .destinationOver, .destinationOut, .sourceAtop, .copy, .clear] {
            let painted = commands { context, _ in
                context.fill(circle, with: .color(red))
                var blended = context
                blended.blendMode = mode
                blended.fill(circle, with: .color(red))
            }
            let group = painted.firstIndex { $0 == "beginGroup(opacity: 1.0)" || $0 == "beginGroup(opacity: 1)" }
            let first = painted.firstIndex { $0.hasPrefix("fillPath(") }
            #expect(group != nil && first != nil && group! < first!, "\(mode): \(painted)")
        }
        let plain = commands { context, _ in
            var blended = context
            blended.blendMode = .multiply
            blended.fill(circle, with: .color(red))
        }
        #expect(!plain.contains { $0.hasPrefix("beginGroup(") }, "\(plain)")
    }

    /// `canvas/blend-effects`: the operation is finished first (filters, layer masks, the
    /// context's opacity) and blended with the canvas last, so the blend group is the outermost.
    @Test func theBlendGroupIsOutsideOpacityFiltersAndMasks() {
        let painted = commands { context, _ in
            var blended = context
            blended.blendMode = .multiply
            blended.opacity = 0.5
            blended.addFilter(.blur(radius: 3))
            blended.clipToLayer { $0.fill(circle, with: .color(.black)) }
            blended.clip(to: Path(CGRect(x: 0, y: 0, width: 8, height: 8)))
            blended.fill(circle, with: .color(red))
        }
        let clip = painted.firstIndex { $0.hasPrefix("clipPath(") }
        let blend = painted.firstIndex { $0.hasPrefix("beginBlend(multiply") }
        let group = painted.firstIndex { $0.hasPrefix("beginGroup(opacity: 0.5") }
        let mask = painted.firstIndex { $0.hasPrefix("beginMask(") }
        let filter = painted.firstIndex { $0.hasPrefix("beginFilter(blur") }
        #expect(clip != nil && blend != nil && group != nil && mask != nil && filter != nil, "\(painted)")
        if let clip, let blend, let group, let mask, let filter {
            #expect(clip < blend && blend < group && group < mask && mask < filter, "\(painted)")
        }
        #expect(painted.filter { $0.hasPrefix("beginBlend(") }.count == 1, "\(painted)")
    }

    /// A filtered operation is a picture of its own: under a filter a fill is not confined to
    /// its shape (a blur reaches past it).
    @Test func aFilteredFillIsNotConfinedToItsShape() {
        let painted = commands { context, _ in
            var blended = context
            blended.blendMode = .copy
            blended.addFilter(.blur(radius: 3))
            blended.fill(circle, with: .color(red))
        }
        #expect(!painted.contains { $0.hasPrefix("clipPath(") } && painted.contains { $0.hasPrefix("fillPath(") }, "\(painted)")
    }

    @Test func aStrokeIsConfinedToItsOutline() {
        let painted = commands { context, _ in
            var blended = context
            blended.blendMode = .copy
            blended.stroke(circle, with: .color(red), lineWidth: 2)
        }
        let clip = painted.firstIndex { $0.hasPrefix("clipPath(") }
        let blend = painted.firstIndex { $0.hasPrefix("beginBlend(copy") }
        #expect(clip != nil && blend != nil && clip! < blend!, "\(painted)")
        #expect(!painted.contains { $0.hasPrefix("strokePath(") }, "\(painted)")
    }

    /// `clear` erases under the whole shape whatever the colour's alpha: its source is opaque.
    @Test func clearErasesWithAnOpaqueSource() {
        let painted = commands { context, _ in
            var blended = context
            blended.blendMode = .clear
            blended.fill(circle, with: .color(red.opacity(0.5)))
        }
        #expect(painted.contains { $0.hasPrefix("beginBlend(destinationOut") }, "\(painted)")
        #expect(painted.contains { $0.hasPrefix("fillPath(") && $0.hasSuffix("#000000") }, "\(painted)")
    }
}
#endif
