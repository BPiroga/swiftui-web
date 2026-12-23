// A colour's accessibility name in a localized text is worded in the text's locale (reviewer
// issue #910): "\(accessibilityName: color)" reads "azul oscuro" under Spanish, not "dark blue".
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct LocalizedColorNameTests {
    private let navy = Color.Resolved(red: 0, green: 0, blue: 0.3)

    private func shown(_ key: LocalizedStringKey, in identifier: String) -> String {
        let context = _TextContext(timeZone: TimeZone(identifier: "UTC")!, calendar: Calendar(identifier: .gregorian), locale: Locale(identifier: identifier))
        return Text(key).parts(context: context).map(\.string).joined()
    }

    @Test func namesFollowTheLocalesLanguage() {
        #expect(navy._accessibilityName(in: Locale(identifier: "en_US")) == "dark blue")
        #expect(navy._accessibilityName(in: Locale(identifier: "es_ES")) == "azul oscuro")
        #expect(navy._accessibilityName(in: Locale(identifier: "fr_FR")) == "bleu foncé")
        #expect(navy._accessibilityName(in: Locale(identifier: "de")) == "dunkelblau")
        #expect(navy._accessibilityName(in: Locale(identifier: "ja_JP")) == "濃い青")
        #expect(navy._accessibilityName(in: Locale(identifier: "zh-Hans")) == "深蓝色")
        let pale = Color.Resolved(red: 0.85, green: 0.85, blue: 0.85)
        #expect(pale._accessibilityName(in: Locale(identifier: "it_IT")) == "grigio chiaro")
        #expect(Color.Resolved(red: 1, green: 0, blue: 0)._accessibilityName(in: Locale(identifier: "pt_BR")) == "vermelho")
        // A language without its own words keeps English's.
        #expect(navy._accessibilityName(in: Locale(identifier: "sv_SE")) == "dark blue")
    }

    @Test func anInterpolatedColourIsWordedWhereTheTextShows() {
        let key: LocalizedStringKey = "Shade: \(accessibilityName: Color(red: 0, green: 0, blue: 0.3))"
        #expect(shown(key, in: "es_ES") == "Shade: azul oscuro")
        #expect(shown(key, in: "fr_FR") == "Shade: bleu foncé")
        #expect(shown(key, in: "en_US") == "Shade: dark blue")
        // The name is its own part, not an English fragment baked into the literal.
        #expect(!shown(key, in: "de_DE").contains("dark"))
    }
}
