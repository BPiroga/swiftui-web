// Phase 8 step 6, sw-button-looks: PrimitiveButtonStyle, control sizes, the destructive and
// disabled looks, the focus ring (Docs/elements/Button.md).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Counter { var taps = 0 }

/// A primitive style that runs the action on a tap of its own and repeats the label for a
/// destructive role.
private struct Tappable: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            if configuration.role == .destructive { configuration.label }
        }
        .onTapGesture { configuration.trigger() }
    }
}

/// A primitive style that draws the standard button plain, through `Button(configuration)`.
private struct PlainWrapping: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(.plain)
    }
}

/// An app's own `buttonStyle` for an optional primitive style, as Harbour declares one: it must
/// forward to SwiftUI's, not to itself, and leave `.buttonStyle(.bordered)` unambiguous.
private extension View {
    @ViewBuilder func buttonStyle(_ style: (some PrimitiveButtonStyle)?) -> some View {
        if let style { self.buttonStyle(style) } else { self }
    }
}

/// A view generic over a primitive style, as Umbrella's `ModifierButtonStyle` is.
private struct PrimitiveStyled<S: PrimitiveButtonStyle>: View {
    let style: S
    let action: @MainActor () -> Void
    var body: some View { Button("OK", action: action).buttonStyle(style) }
}

@Suite @MainActor struct ButtonLooksTests {
    private static let size13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    private static let size9 = ResolvedFont(family: "system", size: 9, weight: .regular, italic: false, textStyle: nil)
    private static let size11 = ResolvedFont(family: "system", size: 11, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (font, height) in [(Self.size13, 16.0), (Self.size9, 11.0), (Self.size11, 14.0)] {
            for word in ["OK", "Delete", "Mini", "Small", "Large"] {
                entries[RecordedTextEngine.key(font: font, width: nil, string: word)] = .init(width: 40, height: height, firstBaseline: height - 3, lastBaseline: height - 3)
            }
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 200))
        return runtime
    }

    @Test func primitiveStyleOwnsTheInteraction() {
        let counter = Counter()
        let runtime = runtime(Button("Delete", role: .destructive) { counter.taps += 1 }.buttonStyle(Tappable())._probe("button"))
        // No button host: the style's tap gesture runs `trigger`, and the role reaches the style.
        #expect(runtime.root.descendants(where: { $0.nodeDescription == "Button" }).isEmpty)
        #expect(runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText(\"Delete\"") }.count == 2)
        let frame = runtime.probeFrames["button"]!
        runtime.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
        runtime.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
        #expect(counter.taps == 1)
    }

    @Test func standardStylesServeAsPrimitiveStyles() {
        let counter = Counter()
        let runtime = runtime(VStack(spacing: 8) {
            PrimitiveStyled(style: .bordered) { counter.taps += 1 }._probe("bordered")
            PrimitiveStyled(style: .borderedProminent) { counter.taps += 1 }._probe("prominent")
            PrimitiveStyled(style: .plain) { counter.taps += 1 }._probe("plain")
            // The concrete types are primitive styles too, as SwiftUI's are.
            PrimitiveStyled(style: BorderedButtonStyle()) { counter.taps += 1 }._probe("explicit")
            PrimitiveStyled(style: PlainButtonStyle()) {}._probe("explicitPlain")
            Button("OK") { counter.taps += 1 }.buttonStyle(PlainWrapping())._probe("wrapped")
            Button("OK") {}.buttonStyle(.bordered)._probe("direct")
            Button("OK") { counter.taps += 1 }.buttonStyle(Optional(PlainWrapping()))._probe("optional")
        })
        // `.bordered` through a generic primitive style draws the bordered bezel, the same as
        // `.buttonStyle(.bordered)`; `.plain` and `Button(configuration)` draw the bare label.
        #expect(runtime.probeFrames["bordered"]?.height == 24 && runtime.probeFrames["bordered"]?.width == 64)
        #expect(runtime.probeFrames["explicit"]?.size == runtime.probeFrames["bordered"]?.size)
        #expect(runtime.probeFrames["prominent"]?.size == runtime.probeFrames["bordered"]?.size)
        #expect(runtime.probeFrames["direct"]?.size == runtime.probeFrames["bordered"]?.size)
        #expect(runtime.probeFrames["plain"]?.height == 16 && runtime.probeFrames["plain"]?.width == 40)
        #expect(runtime.probeFrames["wrapped"]?.size == runtime.probeFrames["plain"]?.size)
        #expect(runtime.probeFrames["explicitPlain"]?.size == runtime.probeFrames["plain"]?.size)
        #expect(runtime.probeFrames["optional"]?.size == runtime.probeFrames["plain"]?.size)
        for name in ["bordered", "plain", "wrapped", "optional", "explicit"] {
            let frame = runtime.probeFrames[name]!
            runtime.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
            runtime.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
        }
        #expect(counter.taps == 5)
    }

    /// button/looks (macOS 27.0.1): 13, 20, 24, 28 and 36 pt bezels around 9, 11 and 13 pt labels
    /// padded 8, 10, 12, 14 and 18; corners 4, 5 and 6, then capsules.
    @Test func controlSizesChangeTheBezel() {
        let runtime = runtime(VStack(spacing: 8) {
            Button("Mini") {}.controlSize(.mini)._probe("mini")
            Button("Small") {}.controlSize(.small)._probe("small")
            Button("OK") {}._probe("regular")
            Button("Large") {}.controlSize(.large)._probe("large")
            Button("OK") {}.controlSize(.extraLarge)._probe("extra")
        })
        // Every label here measures 40 wide; the mini one's line is 11 tall, the small one's 14.
        #expect(runtime.probeFrames["mini"]?.size == CGSize(width: 40 + 16, height: 13))
        #expect(runtime.probeFrames["small"]?.size == CGSize(width: 40 + 20, height: 20))
        #expect(runtime.probeFrames["regular"]?.size == CGSize(width: 40 + 24, height: 24))
        #expect(runtime.probeFrames["large"]?.size == CGSize(width: 40 + 28, height: 28))
        #expect(runtime.probeFrames["extra"]?.size == CGSize(width: 40 + 36, height: 36))
        let all = runtime.render(scale: 2).commands.map(\.description)
        let bezels = all.filter { $0.hasPrefix("fill") }
        #expect(bezels.count == 5, "\(all)")
        if bezels.count == 5 {
            #expect(bezels[0].contains(" r=4 ") && bezels[1].contains(" r=5 ") && bezels[2].contains(" r=6 "), "\(bezels)")
            // The large and extra large bezels are capsules (paths).
            #expect(bezels[3].hasPrefix("fillPath(") && bezels[4].hasPrefix("fillPath("), "\(bezels)")
        }
    }

    /// button/looks: in the harness's window a destructive role changes nothing on macOS; the
    /// disabled labels are dimmed.
    @Test func destructiveAndDisabledLooks() {
        let runtime = runtime(VStack(spacing: 8) {
            Button("Delete", role: .destructive) {}._probe("destructive")
            Button("Delete", role: .destructive) {}.buttonStyle(.borderedProminent)._probe("prominent")
            Button("OK") {}.disabled(true)._probe("disabled")
            Button("OK") {}.buttonStyle(.plain).disabled(true)._probe("plain")
            Button("OK") {}.buttonStyle(.borderedProminent).disabled(true)._probe("disabledProminent")
            Button("Delete", role: .destructive) {}.buttonStyle(.borderless)._probe("borderless")
        })
        let commands = runtime.render(scale: 2).commands.map(\.description)
        let texts = commands.filter { $0.hasPrefix("drawText(") }
        #expect(texts.count == 6)
        // No red anywhere: the bordered label is the label colour, the prominent fill the accent.
        #expect(!commands.contains { $0.contains("#FF393B") }, "\(commands)")
        #expect(texts[1].hasSuffix("#FFFFFF)"))
        #expect(commands.contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#0088FF") }, "\(commands)")
        // Disabled: the bordered label at a third of the 85 % label, the plain one at 50 %, the
        // prominent one white at 50 % over the accent at 69 %.
        #expect(texts[2].contains("#000000@0.2833"), "\(texts[2])")
        #expect(commands.contains("beginGroup(opacity: 0.5)"))
        #expect(texts[4].hasSuffix("#FFFFFF@0.5)"), "\(texts[4])")
        #expect(commands.contains { $0.hasPrefix("fill") && $0.contains("#0088FF@0.69") }, "\(commands.filter { $0.hasPrefix("fill") })")
        // Borderless: the ink at half strength.
        #expect(texts[5].contains("#000000@0.5019"), "\(texts[5])")
    }

    @Test func focusDrawsARing() {
        let runtime = runtime(Button("OK") {}._probe("button"))
        let before = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("strokePath") }.count
        #expect(runtime.moveFocus(forward: true))
        let after = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("strokePath") }.count
        #expect(after == before + 1)
    }
}
#endif
