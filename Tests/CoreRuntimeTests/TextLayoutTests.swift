// Phase 2 Text completeness: the greedy layouter (wrapping, character wrapping, line limit and
// truncation, line spacing, mixed fonts), the recorded-metrics key convention and concatenation.
import Testing
import SwiftUI
import SwiftUIWebHeadless

/// A synthetic measurer: every character is 10 points wide, the ellipsis 5, in every font;
/// 13 pt fonts have a 16 pt line (baseline 13), 26 pt fonts a 38 pt line (baseline 29).
private func layouter() -> TextLayouter {
    TextLayouter(
        measure: { text, _ in text.reduce(0) { $0 + ($1 == "\u{2026}" ? 5 : 10) } },
        metrics: { font in
            font.size > 13
                ? SystemFontMetrics(lineHeight: 38, baseline: 29, spacingBelow: 0, spacingAbove: 0, textToText: 0)
                : SystemFontMetrics(lineHeight: 16, baseline: 13, spacingBelow: 0, spacingAbove: 0, textToText: 0)
        })
}

private let small = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
private let large = ResolvedFont(family: "system", size: 26, weight: .regular, italic: false, textStyle: .largeTitle)

@Suite struct TextLayoutTests {
    private func lay(_ s: String, width: CGFloat?, options: TextLayoutOptions = .default) -> TextLayout {
        layouter().layout([StyledRun(s, font: small)], options: options, width: width)
    }
    private func texts(_ layout: TextLayout) -> [String] { layout.lines.map { $0.fragments.map(\.text).joined() } }

    @Test func singleLineWhenItFits() {
        let l = lay("Hello world", width: nil)
        #expect(l.size == CGSize(width: 110, height: 16))
        #expect(l.firstBaseline == 13 && l.lastBaseline == 13)
        #expect(texts(l) == ["Hello world"])
        #expect(lay("Hello world", width: 110).lines.count == 1)
    }

    @Test func wrapsAfterSpacesCountingTheTrailingSpace() {
        // "Hello " is 60 wide, "Hello world" 110: at 100 the first line is "Hello " (reported 60).
        let l = lay("Hello world", width: 100)
        #expect(texts(l) == ["Hello", "world"])
        #expect(l.lines[0].width == 60 && l.lines[0].inkWidth == 50)
        #expect(l.size == CGSize(width: 60, height: 32))
        #expect(l.lines[1].baseline == 29)
        // At 55 the trailing space hangs beyond the proposal; the line reports the proposal.
        #expect(texts(lay("Hello world", width: 55)) == ["Hello", "world"])
        #expect(lay("Hello world", width: 55).lines[0].width == 55)
    }

    @Test func wordsWiderThanTheProposalWrapByCharacter() {
        let l = lay("Hello", width: 25)
        #expect(texts(l) == ["He", "ll", "o"])
        #expect(l.size.width == 20)
        // A zero proposal gives one character per line and reports no width.
        let zero = lay("Hello", width: 0)
        #expect(zero.lines.count == 5 && zero.size.width == 0 && zero.size.height == 80)
        // Spaces hang off the preceding character instead of taking lines of their own.
        #expect(lay("ab cd", width: 0).lines.count == 4)
    }

    @Test func twoLineParagraphsAvoidALoneLastWord() {
        // Greedy would give "aaaa bbbb cc" / "dd" (120 vs 20); moving "cc" down evens the lines out.
        let pushed = lay("aaaa bbbb cc dd", width: 125)
        #expect(texts(pushed) == ["aaaa bbbb", "cc dd"])
        #expect(pushed.lines[0].width == 100)   // "aaaa bbbb " including the hanging space
        // Greedy "aaaa bb" / "cccccccc" (70 vs 80) is already more even than "aaaa" / "bb cccccccc" (40 vs 110).
        #expect(texts(lay("aaaa bb cccccccc", width: 100)) == ["aaaa bb", "cccccccc"])
        // The pushed-down line must still fit: "cc dddddddddd" (130) does not at 125.
        #expect(texts(lay("aaaa bbbb cc dddddddddd", width: 125)) == ["aaaa bbbb cc", "dddddddddd"])
        // Only two-line paragraphs: with three lines the lone word stays.
        #expect(texts(lay("aaaa bbbb cc dd ee ff gg hhhh", width: 125)) == ["aaaa bbbb cc", "dd ee ff gg", "hhhh"])
        // Each hard-break paragraph is balanced on its own.
        #expect(texts(lay("x\naaaa bbbb cc dd", width: 125)) == ["x", "aaaa bbbb", "cc dd"])
    }

    @Test func pitchIsTheLargerOfBasePitchAndUnroundedHeightPlusSpacing() {
        // A body-like font: single line 18.5, pitch 19, unrounded 18.333.
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        let engine = TextLayouter(
            measure: { text, _ in CGFloat(text.count) * 10 },
            metrics: { _ in SystemFontMetrics(lineHeight: 18.5, baseline: 14, spacingBelow: 0, spacingAbove: 0, textToText: 0,
                                             linePitch: 19, unroundedLineHeight: 18 + 1.0 / 3) })
        let plain = engine.layout([StyledRun("aaaa bbbb", font: body)], options: .default, width: 60)
        #expect(plain.size.height == 37.5 && plain.lastBaseline == 33)        // 18.5 + 19, 14 + 19
        let spaced = engine.layout([StyledRun("aaaa bbbb", font: body)], options: TextLayoutOptions(lineSpacing: 4), width: 60)
        #expect(abs(spaced.size.height - (18.5 + 18 + 1.0 / 3 + 4)) < 1e-9)  // spacing adds to the unrounded height
        let barely = engine.layout([StyledRun("aaaa bbbb", font: body)], options: TextLayoutOptions(lineSpacing: 0.5), width: 60)
        #expect(barely.size.height == 37.5)                                     // 18.833 < 19: the base pitch wins
        #expect(SystemFontMetrics(lineHeight: 16, baseline: 13, spacingBelow: 0, spacingAbove: 0, textToText: 0).pitch(lineSpacing: 0.25) == 16.25)
    }

    @Test func newlinesForceBreaks() {
        let l = lay("a b\ncd", width: nil)
        #expect(texts(l) == ["a b", "cd"])
        #expect(l.lines[0].width == 30)
    }

    @Test func lineLimitTruncatesTheLastLine() {
        let s = "one two three four"   // 180 wide
        let tail = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1))
        #expect(texts(tail) == ["one two t…"])   // 9 chars (90) + 5 = 95 ≤ 100
        #expect(tail.size == CGSize(width: 95, height: 16))
        let head = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1, truncationMode: .head))
        #expect(texts(head) == ["…hree four"])
        let middle = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1, truncationMode: .middle))
        #expect(texts(middle) == ["one t…four"])
        #expect(texts(lay(s, width: 100, options: TextLayoutOptions(lineLimit: 2))) == ["one two", "three four"])   // fits exactly
        let two = lay(s, width: 95, options: TextLayoutOptions(lineLimit: 2))
        #expect(texts(two) == ["one two", "three fou…"])
        // A limit above the line count changes nothing; reservesSpace pads the height.
        #expect(lay(s, width: 100, options: TextLayoutOptions(lineLimit: 5)).lines.count == 2)
        let reserved = lay("one", width: 100, options: TextLayoutOptions(lineLimit: 3, minimumLines: 3))
        #expect(reserved.size == CGSize(width: 30, height: 48) && reserved.lines.count == 3)
        #expect(reserved.lastBaseline == 13)   // reserved lines do not move the last baseline
        // Spaces next to the ellipsis are dropped: "one two " + "…" would fit in 85, but the space goes.
        #expect(texts(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1))) == ["one two…"])
        #expect(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1)).size.width == 75)
        #expect(texts(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1, truncationMode: .head))) == ["…wo three"])   // "…" + "wo three" = 85
    }

    @Test func lineSpacingAddsToThePitch() {
        let l = lay("Hello world", width: 100, options: TextLayoutOptions(lineSpacing: 4))
        #expect(l.size.height == 36)   // 16 + 4 + 16
        #expect(l.lines[1].baseline == 33)   // 13 + (16 + 4)
    }

    /// `_lineHeightMultiple` (Mlem's name labels): each line is that multiple of its natural
    /// height, the difference taken off its top, so the baseline moves by it; line spacing
    /// still adds to the pitch.
    @Test func lineHeightMultipleScalesEachLineFromTheTop() {
        var tight = TextLayoutOptions()
        tight.lineHeightMultiple = 0.75
        let l = lay("Hello world", width: 100, options: tight)
        #expect(l.size.height == 24)   // two 12 pt lines (16 × 0.75)
        #expect(l.lines.map(\.baseline) == [9, 21])   // 13 − 4, then a 12 pt pitch below
        let one = lay("Hello", width: nil, options: tight)
        #expect(one.size == CGSize(width: 50, height: 12) && one.firstBaseline == 9)
        var loose = TextLayoutOptions(lineSpacing: 4)
        loose.lineHeightMultiple = 1.5
        let spaced = lay("Hello world", width: 100, options: loose)
        #expect(spaced.size.height == 52 && spaced.lines.map(\.baseline) == [21, 49])   // 24 + 4 + 24
        // The multiple is part of a recording's key.
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: tight, width: nil) == "style:body|;m0.75|Hi")
    }

    @Test @MainActor func lineHeightMultipleReachesTheLayoutOptions() {
        let runtime = Runtime()
        runtime.mount(Text("x").environment(\._lineHeightMultiple, 0.8))
        runtime.layout(in: CGSize(width: 100, height: 100))
        var node: ViewNode? = runtime.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        let text = try! #require(node as? TextNode)
        #expect(text.environment.textLayoutOptions.lineHeightMultiple == 0.8)
    }

    @Test func mixedFontsShareOneLineWithTheTallestMetrics() {
        let l = layouter().layout([StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: nil)
        #expect(l.lines.count == 1 && l.size == CGSize(width: 90, height: 38) && l.firstBaseline == 29)
        #expect(l.lines[0].fragments.map(\.text) == ["Big ", "small"])
        #expect(l.lines[0].fragments.map(\.x) == [0, 40])
        // Wrapping across a run boundary keeps the fragments in their fonts.
        let wrapped = layouter().layout([StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: 60)
        #expect(texts(wrapped) == ["Big", "small"])
        #expect(wrapped.lines[1].fragments.first?.run == 1)
        #expect(wrapped.size.height == 54)   // a large line (38), then a small one (16)
    }

    @Test func recordedKeysFollowTheHarnessConvention() {
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: .default, width: nil) == "style:body||Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: .default, width: 150) == "style:body|150.0|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 2, lineSpacing: 4), width: 150) == "style:body|150.0;l2;s4.0|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 1, truncationMode: .head), width: nil) == "style:body|;l1;thead|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 2, minimumLines: 2), width: nil) == "style:body|;l2;r2|Hi")
        // Runs in the same font merge (colour boundaries do not matter); different fonts make a rich key.
        #expect(TextMetricsKey.make(runs: [StyledRun("Hel", font: body), StyledRun("lo", font: body)], options: .default, width: nil) == "style:body||Hello")
        #expect(TextMetricsKey.make(runs: [StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: nil)
                == "rich:style:largeTitle=4,system:13:400:default=5||Big small")
    }

    @Test func concatenationResolvesPartModifiers() {
        let text = (Text("a").bold() + Text("b").foregroundColor(.red) + (Text("c") + Text("d").italic()).font(.title)).font(.body)
        let parts = text.parts()
        #expect(parts.map(\.string) == ["a", "b", "c", "d"])
        #expect(parts[0].modifiers.bold && parts[0].modifiers.font == .body)
        #expect(parts[1].modifiers.foregroundColor == .red && !parts[1].modifiers.bold)
        #expect(parts[2].modifiers.font == .title && parts[3].modifiers.font == .title && parts[3].modifiers.italic)
    }

    @Test @MainActor func environmentModifiersReachTheNode() {
        let runtime = Runtime()
        runtime.mount(Text("x").lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle).lineSpacing(3))
        runtime.layout(in: CGSize(width: 100, height: 100))
        var node: ViewNode? = runtime.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        let text = try! #require(node as? TextNode)
        #expect(text.environment.textLayoutOptions == TextLayoutOptions(lineLimit: 2, truncationMode: .middle, lineSpacing: 3))
        #expect(text.environment.multilineTextAlignment == .center)
        let runtime2 = Runtime()
        runtime2.mount(Text("x").lineLimit(2, reservesSpace: true))
        runtime2.layout(in: CGSize(width: 100, height: 100))
        node = runtime2.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        #expect((node as? TextNode)?.environment.textLayoutOptions == TextLayoutOptions(lineLimit: 2, minimumLines: 2))
        let runtime3 = Runtime()
        runtime3.mount(VStack { Text("x").lineLimit(1...3); Text("y").lineLimit(2...); Text("z").lineLimit(...4) })
        runtime3.layout(in: CGSize(width: 100, height: 100))
        var texts: [TextNode] = []
        func collect(_ n: ViewNode) { if let t = n as? TextNode { texts.append(t) }; n.structuralChildren.forEach(collect) }
        collect(runtime3.root)
        #expect(texts.map(\.environment.textLayoutOptions) == [
            TextLayoutOptions(lineLimit: 3, minimumLines: 1), TextLayoutOptions(minimumLines: 2), TextLayoutOptions(lineLimit: 4)])
    }

    // MARK: Fitting (minimumScaleFactor, allowsTightening)

    /// Widths scale with the font size in the synthetic measurer: 10 per character at 13 pt.
    private func scaling() -> TextLayouter {
        TextLayouter(
            measure: { text, font in text.reduce(0) { $0 + ($1 == "\u{2026}" ? 5 : 10) } * font.size / 13 },
            metrics: { font in SystemFontMetrics(lineHeight: (16 * font.size / 13).rounded(), baseline: (13 * font.size / 13).rounded(), spacingBelow: 0, spacingAbove: 0, textToText: 0) })
    }

    @Test func shrinksToTheLargestFittingScale() {
        // 110 wide at 13 pt into 80: the search settles just under 80/110.
        let l = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5), width: 80)
        #expect(!l.isTruncated && l.tightening == 0)
        #expect(l.scale > 0.7 && l.scale <= 80.0 / 110)
        #expect(l.size.width <= 80 && l.size.width > 77)
        #expect(l.size.height == (16 * l.scale).rounded())
        // Text that fits is not scaled; text that cannot fit at the minimum is truncated there.
        #expect(scaling().layout([StyledRun("Hello", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5), width: 80).scale == 1)
        let cut = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.8), width: 60)
        #expect(cut.scale == 0.8 && cut.isTruncated)
    }

    @Test func tightensJustEnoughElseTruncatesTightened() {
        // 110 wide into 109: a point over 11 characters is within the maximum (13 / 72 ≈ 0.18).
        let fit = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, allowsTightening: true), width: 109)
        #expect(!fit.isTruncated && fit.size.width == 109 && abs(fit.tightening + 1.0 / 11) < 1e-9)
        // Too far over: truncated at the maximum tightening, holding more than the plain line.
        let cut = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, allowsTightening: true), width: 60)
        #expect(cut.isTruncated && cut.tightening == -13 * TextLayouter.maximumTightening)
        // Tightening is tried before scaling.
        let both = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5, allowsTightening: true), width: 109)
        #expect(both.scale == 1 && both.tightening < 0)
        // Beyond what tightening can do, scaling takes over.
        let shrunk = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5, allowsTightening: true), width: 80)
        #expect(shrunk.scale < 1 && !shrunk.isTruncated && shrunk.tightening == 0)
    }
}
