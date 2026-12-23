// Speech's custom language model data: built by hand and with its builders, templates spelled
// out over their classes, compared, coded, exported to a file and read back, and the error for
// a template naming a class that was never defined.
import Testing
import Speech
import WebFoundation

#if !os(WASI)
struct CustomLanguageModelDataTests {
    private func built() -> SFCustomLanguageModelData {
        SFCustomLanguageModelData(locale: Locale(identifier: "en_US"), identifier: "com.example.cards", version: "1.0") {
            SFCustomLanguageModelData.PhraseCount(phrase: "play the ace", count: 10)
            SFCustomLanguageModelData.CustomPronunciation(grapheme: "Winawer", phonemes: ["w", "I", "n", "aU", "@`"])
            SFCustomLanguageModelData.PhraseCountsFromTemplates(classes: ["rank": ["ace", "king"], "suit": ["hearts", "spades"]]) {
                SFCustomLanguageModelData.TemplatePhraseCountGenerator.Template("play the <rank> of <suit>", count: 8)
                SFCustomLanguageModelData.TemplatePhraseCountGenerator.Template("fold", count: 2)
            }
        }
    }

    @Test func templatesSpellEveryValueOfTheirClasses() async {
        let generator = SFCustomLanguageModelData.TemplatePhraseCountGenerator()
        generator.define(className: "rank", values: ["ace", "king"])
        generator.define(className: "suit", values: ["hearts", "spades"])
        generator.insert(template: "the <rank> of <suit>", count: 3)
        generator.insert(template: "a <joker>", count: 1)
        var phrases: [String] = []
        for await phrase in generator { phrases.append(phrase.phrase) }
        #expect(phrases == ["the ace of hearts", "the ace of spades", "the king of hearts", "the king of spades"])
        var iterator = SFCustomLanguageModelData.TemplatePhraseCountGenerator.Iterator(
            templates: [.init("the <rank> of <suit>", count: 3)], templateClasses: ["rank": ["ace"], "suit": ["hearts"]])
        #expect(await iterator.next() == SFCustomLanguageModelData.PhraseCount(phrase: "the ace of hearts", count: 3))
        // A template's count is shared across the phrases it spells, the remainder going one each
        // to the first phrases, so the total is the template's count.
        var shared = SFCustomLanguageModelData.TemplatePhraseCountGenerator.Iterator(
            templates: [.init("the <rank> of <suit>", count: 7)], templateClasses: ["rank": ["ace", "king"], "suit": ["hearts", "spades"]])
        var counts: [Int] = []
        while let phrase = await shared.next() { counts.append(phrase.count) }
        #expect(counts == [2, 2, 2, 1])
        var plain = SFCustomLanguageModelData.PhraseCountGenerator().makeAsyncIterator()
        #expect(await plain.next() == nil)
    }

    @Test func theBuilderAddsPhrasesPronunciationsAndGenerators() async throws {
        let data = built()
        #expect(data.locale == Locale(identifier: "en_US") && data.identifier == "com.example.cards" && data.version == "1.0")
        #expect(data == built() && data.hashValue == built().hashValue)
        #expect(data != SFCustomLanguageModelData(locale: Locale(identifier: "en_US"), identifier: "com.example.cards", version: "1.0"))
        // Coded and decoded, it is the same data, its generator still spelling its templates.
        let coded = try JSONEncoder().encode(data)
        let decoded = try JSONDecoder().decode(SFCustomLanguageModelData.self, from: coded)
        #expect(decoded == data)
        #expect(SFCustomLanguageModelData.PhraseCount(phrase: "fold", count: 2).description == "fold: 2")
        #expect(SFCustomLanguageModelData.supportedPhonemes(locale: Locale(identifier: "en_US")).contains("aU"))
        #expect(SFCustomLanguageModelData.supportedPhonemes(locale: Locale(identifier: "ja_JP")).isEmpty)
    }

    @Test func exportWritesEveryPhraseWithItsCountAndThePronunciations() async throws {
        // A name of its own: on a Mac shared by several users (the CI laptop), a fixed /tmp file
        // another user left behind can't be overwritten.
        let url = URL(fileURLWithPath: "/tmp/custom-lm-export-\(Int.random(in: 0..<1_000_000_000)).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try await built().export(to: url)
        struct Export: Decodable {
            let identifier: String
            let phraseCounts: [SFCustomLanguageModelData.PhraseCount]
            let pronunciations: [SFCustomLanguageModelData.CustomPronunciation]
        }
        let export = try JSONDecoder().decode(Export.self, from: Data(contentsOf: url))
        #expect(export.identifier == "com.example.cards")
        // The ace of hearts comes from the template; play the ace was given by hand.
        #expect(export.phraseCounts.map(\.description) == ["play the ace: 10", "play the ace of hearts: 2", "play the ace of spades: 2",
                                                         "play the king of hearts: 2", "play the king of spades: 2", "fold: 2"])
        #expect(export.pronunciations.map(\.description) == ["Winawer: w I n aU @`"])
        // A template naming an undefined class can't be exported.
        let broken = SFCustomLanguageModelData(locale: Locale(identifier: "en_US"), identifier: "broken", version: "1") {
            SFCustomLanguageModelData.PhraseCountsFromTemplates(classes: [:]) {
                SFCustomLanguageModelData.TemplatePhraseCountGenerator.Template("call <name>", count: 1)
            }
        }
        await #expect(throws: SFSpeechError.self) { try await broken.export(to: url) }
        do {
            try await broken.export(to: url)
        } catch {
            #expect(SFSpeechError.undefinedTemplateClassName ~= error)
        }
    }

    @Test func buildersTakeConditionsAndLoops() {
        let words = ["alpha", "bravo"]
        let short = true
        let data = SFCustomLanguageModelData(locale: Locale(identifier: "en_US"), identifier: "loops", version: "1") {
            for word in words {
                SFCustomLanguageModelData.PhraseCount(phrase: word, count: 1)
            }
            if short {
                SFCustomLanguageModelData.PhraseCount(phrase: "short", count: 1)
            } else {
                SFCustomLanguageModelData.PhraseCount(phrase: "long", count: 1)
            }
        }
        let other = SFCustomLanguageModelData(locale: Locale(identifier: "en_US"), identifier: "loops", version: "1")
        for phrase in ["alpha", "bravo", "short"] { other.insert(phraseCount: .init(phrase: phrase, count: 1)) }
        #expect(data == other)
    }
}
#endif
