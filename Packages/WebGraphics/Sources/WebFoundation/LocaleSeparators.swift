// `Locale`'s decimal and grouping separators on wasm, as CLDR has them. They live here, beside
// `Locale`, rather than with WebFoundationFormats' tables, so a module that only needs them
// (MapKit's distance formatter) doesn't link the formatting module (a megabyte, compressed).
#if os(WASI)
extension Locale {
    /// The character the locale writes between a number's whole part and its fraction ("." for
    /// en_US, "," for de_DE and fr_FR), as CLDR has it: by language, with the regions that write
    /// numbers otherwise. The number styles write it too.
    public var decimalSeparator: String? { _LocaleNumbers.separators(languageCode, regionCode).decimal }

    /// The character the locale writes between groups of a number's whole part ("," for en_US,
    /// "." for de_DE, a narrow no-break space for fr_FR), as CLDR has it.
    public var groupingSeparator: String? { _LocaleNumbers.separators(languageCode, regionCode).grouping }
}
#endif

/// The separators by language and region, platform-neutral so that the tests can hold them.
package enum _LocaleNumbers {
    package static func separators(_ language: String?, _ region: String?) -> (decimal: String, grouping: String) {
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

    /// `text`, a number as en_US writes it, as the locale writes it: its separators, the space
    /// before a percent sign, a currency after the amount ("1 234,5 %", "12,50 €" for fr_FR).
    package static func localized(_ text: String, style: _NumberFormatting.Style, language: String?, region: String?) -> String {
        let language = language?.lowercased() ?? "en"
        if language == "en", region == nil || region?.uppercased() == "US" { return text }
        let (decimal, grouping) = separators(language, region)
        var body = ""
        for character in text {
            switch character {
            case ".": body += decimal
            case ",": body += grouping
            default: body.append(character)
            }
        }
        let space = grouping == "\u{202F}" ? "\u{202F}" : "\u{00A0}"
        switch style {
        case .decimal: return body
        case .percent:
            // Spanish, German, the Nordic, Slavic and Baltic languages and French part the sign.
            guard _separatorListed(language, in: "fr es de da sv nb no nn fi cs sk pl ru uk be bg hr sl sr lt lv et ro hu ca gl eu is mk hy kk") , body.last == "%" else { return body }
            return String(body.dropLast()) + space + "%"
        case .currency(let code):
            guard language != "en", !_separatorListed(language, in: "ja zh ko th hi nl"), !(language == "pt" && region?.uppercased() == "BR"), region?.uppercased() != "CH" else { return body }
            let symbol = _NumberFormatting.currencySymbol(code)
            var amount = body, sign = ""
            if let first = amount.first, first == "-" || first == "+" { sign = String(first); amount.removeFirst() }
            guard amount.hasPrefix(symbol) else { return body }
            amount.removeFirst(symbol.count)
            return sign + amount + "\u{00A0}" + (symbol.last == "\u{00A0}" ? String(symbol.dropLast()) : symbol)
        }
    }

    /// The number text as en_US writes it, for the parser.
    package static func canonical(_ text: String, language: String?, region: String?) -> String {
        let (decimal, grouping) = separators(language, region)
        guard decimal != "." else { return text }
        var result = ""
        for character in text {
            if String(character) == decimal { result.append(".") } else if String(character) != grouping { result.append(character) }
        }
        return result
    }

    /// The word joining the last two items of a list (nil: English, with its serial comma).
    package static func conjunction(or: Bool, language: String?) -> String? {
        switch language?.lowercased() {
        case "fr": return or ? "ou" : "et"
        case "es": return or ? "o" : "y"
        case "de": return or ? "oder" : "und"
        case "it": return or ? "o" : "e"
        case "pt": return or ? "ou" : "e"
        case "nl": return or ? "of" : "en"
        default: return nil
        }
    }
}
