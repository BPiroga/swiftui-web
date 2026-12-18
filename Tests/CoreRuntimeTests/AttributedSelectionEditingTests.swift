// Editing an attributed string through a rich text selection (AttributedTextFormatting.swift):
// replacing the selected characters, changing the selected runs' attributes, reading them back,
// and a selection made from a range set.
import Testing
import Foundation
import SwiftUI
import SwiftUIWebCore

private enum ShadeAttribute: AttributedStringKey {
    typealias Value = Int
    static let name = "Test.Shade"
}

#if !os(WASI)
@Suite struct AttributedSelectionEditingTests {
    private func shaded(_ text: String, _ shade: Int) -> AttributedString {
        var container = AttributeContainer()
        container[ShadeAttribute.self] = shade
        return AttributedString(text, attributes: container)
    }

    private func range(_ text: AttributedString, _ offsets: Range<Int>) -> Range<AttributedString.Index> {
        let characters = text.characters
        return characters.index(characters.startIndex, offsetBy: offsets.lowerBound)..<characters.index(characters.startIndex, offsetBy: offsets.upperBound)
    }

    @Test func replacingASelectionLeavesTheCaretAfterTheNewText() {
        var text = shaded("hello", 1) + shaded(" world", 2)
        var selection = AttributedTextSelection(range: range(text, 0..<5))
        text.replaceSelection(&selection, with: shaded("goodbye", 3))
        #expect(String(text.characters) == "goodbye world")
        #expect(text.runs.first?.attributes[ShadeAttribute.self] == 3)
        guard case .insertionPoint(let caret) = selection.indices(in: text) else {
            Issue.record("expected an insertion point")
            return
        }
        #expect(text.characters.distance(from: text.startIndex, to: caret) == 7)
    }

    @Test func replacingWithCharactersKeepsTheSelectedRunsAttributes() {
        var text = shaded("ab", 1) + shaded("cd", 2)
        var selection = AttributedTextSelection(range: range(text, 2..<4))
        text.replaceSelection(&selection, withCharacters: "xyz")
        #expect(String(text.characters) == "abxyz")
        #expect(text.runs.map { $0.attributes[ShadeAttribute.self] } == [1, 2])
    }

    @Test func typedCharactersAtAnInsertionPointTakeTheTypingAttributes() {
        var text = shaded("ab", 1)
        var typing = AttributeContainer()
        typing[ShadeAttribute.self] = 5
        var selection = AttributedTextSelection(insertionPoint: text.endIndex, typingAttributes: typing)
        text.replaceSelection(&selection, withCharacters: "!")
        #expect(String(text.characters) == "ab!")
        #expect(text.runs.map { $0.attributes[ShadeAttribute.self] } == [1, 5])
    }

    @Test func transformingAttributesChangesEachSelectedRun() {
        var text = shaded("ab", 1) + shaded("cd", 2) + shaded("ef", 3)
        var selection = AttributedTextSelection(range: range(text, 1..<5))
        text.transformAttributes(in: &selection) { container in
            container[ShadeAttribute.self] = (container[ShadeAttribute.self] ?? 0) * 10
        }
        #expect(String(text.characters) == "abcdef")
        #expect(text.runs.map { $0.attributes[ShadeAttribute.self] } == [1, 10, 20, 30, 3])
    }

    @Test func aSelectionReportsTheAttributesOfTheRunsItCovers() {
        let text = shaded("ab", 1) + shaded("cd", 2)
        let selection = AttributedTextSelection(range: range(text, 1..<3))
        let shades = Array(selection.attributes(in: text)[ShadeAttribute.self])
        #expect(shades == [1, 2])
        #expect(Array(selection.attributes(in: text)).count == 2)
        #expect(selection.affinity(in: text) == .automatic)
        var typing = AttributeContainer()
        typing[ShadeAttribute.self] = 7
        let caret = AttributedTextSelection(insertionPoint: text.startIndex, typingAttributes: typing)
        #expect(Array(caret.attributes(in: text)[ShadeAttribute.self]) == [7])
    }

    @Test func aRangeSetSelectsItsWholeSpan() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let text = shaded("abcdef", 1)
        var set = RangeSet<AttributedString.Index>()
        set.insert(contentsOf: range(text, 1..<2))
        set.insert(contentsOf: range(text, 3..<5))
        let selection = AttributedTextSelection(ranges: set)
        #expect(selection.indices(in: text) == .ranges([range(text, 1..<5)]))
        #expect(AttributedTextSelection(ranges: RangeSet()) == AttributedTextSelection())
    }
}
#endif
