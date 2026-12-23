import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

/// Rendering modes on the stand-in glyphs, as measured on macOS 27 (`symbol/rendering-modes`,
/// Fixtures/Goldens/symbol/layers.txt): which colour each of a glyph's two parts takes.
@MainActor
@Suite struct SymbolRenderingModeTests {
    /// The colours of the fills and strokes a view draws, in order, without repeats; a colour
    /// drawn inside an opacity group is written with the group's opacity.
    private func colours<V: View>(_ view: V) -> [String] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        var seen: [String] = []
        var group: String?
        for command in runtime.render(scale: 2).commands.map(\.description) {
            if command.hasPrefix("beginGroup") { group = command.contains("0.25") ? "@0.25" : command.contains("0.5") ? "@0.5" : "@?" }
            if command.hasPrefix("endGroup") { group = nil }
            guard command.hasPrefix("fillPath") || command.hasPrefix("strokePath"), let hash = command.lastIndex(of: "#") else { continue }
            let colour = String(command[hash...].prefix { !$0.isWhitespace && $0 != ")" }) + (group ?? "")
            if seen.last != colour { seen.append(colour) }
        }
        return seen
    }

    private let red = "#FF383C", blue = "#0088FF", green = "#34C759", yellow = "#FFCC00"

    @Test func monochromeKeepsOneColourAndAWhiteCutout() {
        #expect(colours(Image(systemName: "xmark.circle.fill").foregroundStyle(Color.red)) == [red, "#FFFFFF"])
        #expect(colours(Image(systemName: "xmark.circle").foregroundStyle(Color.red).symbolRenderingMode(.monochrome)) == [red])
    }

    @Test func hierarchicalFadesTheContainer() {
        // A filled container is the 25 % layer, its glyph the 100 % one.
        let filled = colours(Image(systemName: "xmark.circle.fill").foregroundStyle(Color.red).symbolRenderingMode(.hierarchical))
        #expect(filled == ["#FF383C@0.25", red], "\(filled)")
        // An outlined container is the 50 % layer.
        let outlined = colours(Image(systemName: "xmark.circle").foregroundStyle(Color.red).symbolRenderingMode(.hierarchical))
        #expect(outlined == ["#FF383C@0.5", red], "\(outlined)")
        // One layer: nothing fades, and a glyph cut out of it stays cut out.
        #expect(colours(Image(systemName: "star.fill").foregroundStyle(Color.red).symbolRenderingMode(.hierarchical)) == [red])
        #expect(colours(Image(systemName: "clock.fill").foregroundStyle(Color.red).symbolRenderingMode(.hierarchical)) == [red, "#FFFFFF"])
        // A thin glyph is a layer too (3 % of the symbol's ink in the measurement).
        let thin = colours(Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.red).symbolRenderingMode(.hierarchical))
        #expect(thin == ["#FF383C@0.25", red], "\(thin)")
    }

    @Test func paletteColoursTheLayersInOrder() {
        // The glyph takes the first colour; a filled container the third, or the last one given.
        let two = colours(Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(Color.red, Color.blue))
        #expect(two == [blue, red], "\(two)")
        let three = colours(Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(Color.red, Color.blue, Color.green))
        #expect(three == [green, red], "\(three)")
        // An outlined container is the second layer whatever the count.
        let outlined = colours(Image(systemName: "xmark.circle").symbolRenderingMode(.palette).foregroundStyle(Color.red, Color.blue, Color.green))
        #expect(outlined == [blue, red], "\(outlined)")
        // One layer keeps the first colour.
        #expect(colours(Image(systemName: "star.fill").symbolRenderingMode(.palette).foregroundStyle(Color.red, Color.blue)) == [red])
    }

    @Test func twoForegroundStylesAreThePaletteMode() {
        #expect(colours(Image(systemName: "xmark.circle.fill").foregroundStyle(Color.red, Color.blue)) == [blue, red])
        // A mode on the view or the image wins over that; a single style inside clears the palette.
        #expect(colours(Image(systemName: "xmark.circle.fill").symbolRenderingMode(.monochrome).foregroundStyle(Color.red, Color.blue)) == [red, "#FFFFFF"])
        #expect(colours(Image(systemName: "xmark.circle.fill").foregroundStyle(Color.green).foregroundStyle(Color.red, Color.blue)) == [green, "#FFFFFF"])
    }

    @Test func multicolorGivesSymbolsTheirOwnColours() {
        func multi(_ name: String) -> [String] { colours(Image(systemName: name).foregroundStyle(Color.purple).symbolRenderingMode(.multicolor)) }
        #expect(multi("xmark.circle.fill") == [red, "#FFFFFF"])
        #expect(multi("checkmark.circle.fill") == [blue, "#FFFFFF"])
        #expect(multi("plus.circle.fill") == [green, "#FFFFFF"])
        #expect(multi("exclamationmark.triangle.fill") == [yellow, "#FFFFFF"])
        #expect(multi("star.fill") == [yellow])
        #expect(multi("heart.fill") == [red])
        #expect(multi("xmark.circle") == [red])
        // A container with no colour of its own keeps the foreground, with a white glyph.
        let purple = colours(Image(systemName: "star.fill").foregroundStyle(Color.purple))
        #expect(multi("checkmark.square.fill") == purple + ["#FFFFFF"])
        #expect(multi("pencil") == purple)
    }

    /// square-star lists its star first: the container is the part that holds the other, so the
    /// square is filled and the star drawn in it (SwiftUI's `star.square.fill`).
    @Test func theContainerIsThePartThatHoldsTheOther() {
        let runtime = Runtime()
        runtime.mount(Image(systemName: "star.square.fill").font(.largeTitle).foregroundStyle(Color.red))
        runtime.layout(in: CGSize(width: 200, height: 100))
        let list = runtime.render(scale: 2)
        var filled: CGRect?, knockedOut: CGRect?
        for command in list.commands {
            if case .fillPath(let path, _, _) = command { filled = path.boundingRect }
            if case .strokePath(let path, _, let colour) = command, colour == RGBA(red: 1, green: 1, blue: 1, alpha: 1) { knockedOut = path.boundingRect }
        }
        #expect(filled != nil && knockedOut != nil)
        if let filled, let knockedOut {
            // By the edges, not `CGRect.contains(_:)`, which rounds differently off Apple platforms.
            #expect(filled.minX <= knockedOut.minX && filled.minY <= knockedOut.minY && filled.maxX >= knockedOut.maxX && filled.maxY >= knockedOut.maxY
                    && filled.width > knockedOut.width + 4, "\(filled) \(knockedOut)")
        }
    }

    @Test func theImagesOwnModeWinsOverTheEnvironments() {
        let own = colours(Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).foregroundStyle(Color.red).symbolRenderingMode(.monochrome))
        #expect(own == ["#FF383C@0.25", red], "\(own)")
    }

    @Test func theTableFollowsTheMeasurement() {
        #expect(SystemSymbolLayers.layers(named: "xmark.circle.fill", mode: 2) == SymbolLayers(parts: .container(level: 25), multicolor: "red"))
        #expect(SystemSymbolLayers.layers(named: "xmark.circle", mode: 0) == SymbolLayers(parts: .container(level: 50), multicolor: "red"))
        #expect(SystemSymbolLayers.layers(named: "exclamationmark.circle.fill", mode: 2).parts == .container(level: 25))
        #expect(SystemSymbolLayers.layers(named: "clock.fill", mode: 2).parts == .cutout(level: 100))
        #expect(SystemSymbolLayers.layers(named: "pencil", mode: 0) == SymbolLayers(parts: .single, multicolor: nil))
    }
}
#endif
