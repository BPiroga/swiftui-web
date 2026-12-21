// `Locale.preferredLocales` (iOS 26): the browser's preferred languages as locales, which
// Mlem's TranslateAction reads for the language to translate into.
#if os(WASI)
import Testing
import WebFoundation

@Suite struct PreferredLocalesTests {
    @Test func preferredLocalesFollowThePreferredLanguages() throws {
        let languages = Locale.preferredLanguages, locales = Locale.preferredLocales
        #expect(locales.count == languages.count && !locales.isEmpty)
        for (locale, language) in zip(locales, languages) {
            #expect(locale.identifier == String(language.map { $0 == "-" ? "_" : $0 }))
            #expect(locale.languageCode == Locale(identifier: language).languageCode)
        }
    }
}
#endif
