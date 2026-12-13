// `Locale`'s decimal and grouping separators on wasm, as CLDR has them. They live here, beside
// `Locale`, rather than with WebFoundationFormats' tables, so a module that only needs them
// (MapKit's distance formatter) doesn't link the formatting module (a megabyte, compressed).
#if os(WASI)
extension Locale {
    /// The character the locale writes between a number's whole part and its fraction ("." for
    /// en_US, "," for de_DE and fr_FR), as CLDR has it: by language, with the regions that write
    /// numbers otherwise. Formatting here still writes en_US numbers; this answers the locale,
    /// for apps that read it (OldOS's calculator).
    public var decimalSeparator: String? { Locale._separators(languageCode, regionCode).decimal }

    /// The character the locale writes between groups of a number's whole part ("," for en_US,
    /// "." for de_DE, a narrow no-break space for fr_FR), as CLDR has it.
    public var groupingSeparator: String? { Locale._separators(languageCode, regionCode).grouping }

    static func _separators(_ language: String?, _ region: String?) -> (decimal: String, grouping: String) {
        let language = language?.lowercased() ?? "en"
        let regional = language + "-" + (region?.uppercased() ?? "")
        // A locale's language and region first, then its language alone: Austrian German groups
        // with a space, other German with a dot. Words, not a switch over string pairs, which
        // compiles to a long run of comparisons.
        for key in [regional, language] {
            for (index, words) in _separatorWords.enumerated() where _separatorListed(key, in: words) {
                return _separatorPairs[index]
            }
        }
        return (".", ",")
    }

    private static let _separatorPairs: [(decimal: String, grouping: String)] = [
        (".", "\u{2019}"), (",", "\u{00A0}"), (",", "\u{202F}"), (",", "."), (".", ","),
    ]

    /// The locales writing each of `_separatorPairs`, as "language-REGION" or "language".
    private static let _separatorWords: [String] = [
        "de-CH de-LI it-CH en-CH rm",
        "de-AT fr-CA en-ZA pt ru pl uk cs sk sv nb no nn fi hu bg et lv lt be kk hy sq uz ky",
        "fr",
        "pt-BR en-DE de es it nl da tr el ro hr sl id vi ca eu gl sr mk is az ka af bs",
        "es-MX es-US es-PE es-DO es-GT es-HN es-NI es-PA es-PR es-SV es-419",
    ]

    private static func _separatorListed(_ key: String, in words: String) -> Bool {
        var word: [UInt8] = []
        for byte in words.utf8 {
            if byte != 32 { word.append(byte); continue }
            if word.elementsEqual(key.utf8) { return true }
            word.removeAll(keepingCapacity: true)
        }
        return word.elementsEqual(key.utf8)
    }
}
#endif
