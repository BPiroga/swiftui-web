// Foundation's number format styles and `NumberFormatter` on wasm (decision 0017): `.number`,
// `.percent` and `.currency(code:)` for integers and floating-point values, with precision and
// grouping, and the parse strategies `TextField(_:value:format:)` uses. `_NumberFormatting` is
// the platform-neutral core, held to Foundation's output on macOS by `WebFoundationTests`:
// grouping in threes, up to six fraction digits with trailing zeros dropped (half-even
// rounding), two for a currency, en_US symbols.

/// Formats and parses numbers the way Foundation's en_US styles do.
public struct _NumberFormatting: Hashable, Sendable {
    public enum Style: Hashable, Sendable { case decimal, percent, currency(String) }

    public var style: Style
    /// The fraction digits shown: at least `minimumFractionDigits`, at most `maximumFractionDigits`
    /// (nil: Foundation's six for a decimal or percent, the currency's two).
    public var minimumFractionDigits = 0
    public var maximumFractionDigits: Int?
    public var usesGrouping = true
    /// Rounds the shown value to a multiple of the increment first (`rounded(rule:increment:)`;
    /// a percentage's increment is in percent).
    public var roundingIncrement: Double?
    public var roundingRule: FloatingPointRoundingRule = .toNearestOrEven
    /// Significant digits shown instead of fraction digits (`precision(.significantDigits(_:))`):
    /// at least the minimum, at most the maximum (nil: no limit). Nil: fraction digits apply.
    public var minimumSignificantDigits: Int?
    public var maximumSignificantDigits: Int?
    /// When a sign is shown (`sign(strategy:)`): a minus only (automatic), none, or a plus too,
    /// on zero as well unless `includingZero` is false.
    public enum SignDisplay: Hashable, Sendable { case automatic, never, always(includingZero: Bool) }
    public var signDisplay: SignDisplay = .automatic
    /// How the value is written (`notation(_:)`): plainly, shortened with a magnitude suffix
    /// ("1.2K"), or as a mantissa and power of ten ("1.234E3").
    public enum Notation: Hashable, Sendable { case automatic, compactName, scientific }
    public var notation: Notation = .automatic

    /// The locale the styles write in (nil: the browser's, read when they format).
    public var localeIdentifier: String?

    public init(style: Style = .decimal) { self.style = style }

    private var fractionRange: ClosedRange<Int> {
        switch style {
        case .currency(let code):
            let digits = Self.currencyDigits(code)
            let lower = maximumFractionDigits == nil ? digits : minimumFractionDigits
            return lower...max(lower, maximumFractionDigits ?? digits)
        default:
            // A minimum past the default six (an increment of 0.0000001 asks for seven) raises
            // the maximum with it, as ICU does.
            return minimumFractionDigits...max(minimumFractionDigits, maximumFractionDigits ?? 6)
        }
    }

    static func currencyDigits(_ code: String) -> Int { ["JPY", "KRW", "VND", "CLP", "ISK", "HUF"].contains(code.uppercased()) ? 0 : 2 }

    /// The symbol before the number for a currency, en_US style ("$", "€"; other codes are
    /// written out with a space).
    static func currencySymbol(_ code: String) -> String {
        switch code.uppercased() {
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "JPY": return "¥"
        case "CNY": return "CN¥"
        case "INR": return "₹"
        case "KRW": return "₩"
        case "CAD": return "CA$"
        case "AUD": return "A$"
        case "MXN": return "MX$"
        case "BRL": return "R$"
        default: return code.uppercased() + "\u{00A0}"
        }
    }

    public func format(_ value: Double) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "-∞" : "∞") }
        if style == .decimal {
            switch notation {
            case .automatic: break
            case .compactName, .scientific:
                let (digits, exponent) = Self.decimalDigits(abs(value))
                return formatNotation(digits: digits, exponent: exponent, negative: value < 0)
            }
        }
        if let increment = roundingIncrement, increment > 0 {
            let scale: Double = style == .percent ? 100 : 1
            // ICU divides in decimal, so 1.15 is exactly 23 steps of 0.05 (the binary quotient is
            // 22.999999999999996) while 1.999999999 is just under 2 steps of 1.
            let steps = Self.decimalSteps(value, of: increment, percent: style == .percent, rule: roundingRule)
                ?? ((value * scale) / increment).rounded(roundingRule)
            let shown = steps * increment
            var plain = self
            plain.roundingIncrement = nil
            // The rule was applied to the increment; the digits that are left round to nearest.
            plain.roundingRule = .toNearestOrEven
            // ICU shows as many fraction digits as the increment has, so 7 in quarters is "7.00".
            let (stepDigits, stepExponent) = Self.decimalDigits(increment)
            let stepFraction = max(0, stepDigits.count - stepExponent)
            plain.minimumFractionDigits = min(max(minimumFractionDigits, stepFraction), maximumFractionDigits ?? .max)
            return plain.format(shown / scale)
        }
        if let minimum = minimumSignificantDigits { return formatSignificant(value, minimum: minimum, maximum: maximumSignificantDigits) }
        // ICU rounds the shortest decimal representation (2.675 → "2.68"), not the binary value.
        var (digits, exponent) = Self.decimalDigits(abs(value))
        if case .percent = style { exponent += 2 }
        return formatFraction(digits: digits, exponent: exponent, negative: value < 0)
    }

    /// Decimal digits `0.d₁d₂… × 10^exponent` (already in percent for a percentage) at the
    /// style's fraction digits.
    private func formatFraction(digits: [UInt8], exponent: Int, negative isNegative: Bool) -> String {
        let range = fractionRange
        var integer: [UInt8] = exponent > 0 ? Array(digits.prefix(exponent)) : []
        while integer.count < max(0, exponent) { integer.append(0) }
        var fraction: [UInt8] = exponent < 0 ? Array(repeating: 0, count: -exponent) : []
        if exponent < digits.count { fraction += digits[max(0, exponent)...] }
        if fraction.count > range.upperBound {
            let next = fraction[range.upperBound]
            let restNonZero = fraction[(range.upperBound + 1)...].contains { $0 != 0 }
            fraction.removeSubrange(range.upperBound...)
            let lastKept = range.upperBound > 0 ? fraction[range.upperBound - 1] : (integer.last ?? 0)
            if Self.roundsUp(next: next, restNonZero: restNonZero, lastKept: lastKept, rule: roundingRule, negative: isNegative) {
                Self.increment(&integer, &fraction)
            }
        }
        while fraction.count > range.lowerBound, fraction.last == 0 { fraction.removeLast() }
        while fraction.count < range.lowerBound { fraction.append(0) }
        while integer.count > 1, integer.first == 0 { integer.removeFirst() }
        var integerPart = integer.isEmpty ? "0" : integer.map { String($0) }.joined()
        if usesGrouping { integerPart = Self.grouped(integerPart) }
        let negative = isNegative && (integer.contains { $0 != 0 } || fraction.contains { $0 != 0 })
        return assemble(integer: integerPart, fraction: fraction.map { String($0) }.joined(), negative: negative)
    }

    /// Whether no precision or rounding was asked for, so a notation's own default applies.
    private var hasDefaultPrecision: Bool {
        minimumFractionDigits == 0 && maximumFractionDigits == nil && minimumSignificantDigits == nil
            && maximumSignificantDigits == nil && roundingIncrement == nil
    }

    /// Decimal digits `0.d₁d₂… × 10^exponent` in the style's notation, worked on the digits so an
    /// integer past 2^53 keeps every one (issue 558).
    private func formatNotation(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        switch notation {
        case .automatic: return formatPlain(digits: digits, exponent: exponent, negative: negative)
        case .compactName: return formatCompact(digits: digits, exponent: exponent, negative: negative)
        case .scientific: return formatScientific(digits: digits, exponent: exponent, negative: negative)
        }
    }

    /// The digits at the style's precision, with no notation.
    private func formatPlain(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        var plain = self
        plain.notation = .automatic
        if let increment = roundingIncrement, increment > 0 {
            // An increment rounds a Double, as the plain style does.
            var text = digits.isEmpty ? "0" : "0." + digits.map { String($0) }.joined()
            text += "e" + String(exponent)
            return plain.format((Double(text) ?? 0) * (negative ? -1 : 1))
        }
        if let minimum = minimumSignificantDigits {
            return plain.formatSignificant(digits: digits, exponent: exponent, negative: negative, minimum: minimum, maximum: maximumSignificantDigits)
        }
        return plain.formatFraction(digits: digits, exponent: exponent, negative: negative)
    }

    /// The value in en_US compact notation: divided by the largest of a thousand, a million, a
    /// billion and a trillion it reaches, with K, M, B or T after it. Without a precision, ICU
    /// keeps two significant digits but never drops a whole digit ("1.2K", "12K", "123K"); a
    /// value that rounds up to a thousand of one unit is written in the next ("1M").
    private func formatCompact(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        let suffixes = ["", "K", "M", "B", "T"]
        // Whole digits: the exponent of a value at least 1 (1000 is 0.1 × 10^4).
        var index = digits.isEmpty ? 0 : min(suffixes.count - 1, max(0, (exponent - 1) / 3))
        while true {
            let scaled = exponent - 3 * index
            var shown = self
            if hasDefaultPrecision {
                if !digits.isEmpty, scaled >= 2 {
                    shown.maximumFractionDigits = 0
                } else {
                    shown.minimumSignificantDigits = 1
                    shown.maximumSignificantDigits = 2
                }
            }
            var text = shown.formatPlain(digits: digits, exponent: scaled, negative: negative)
            if index < suffixes.count - 1, Self.shownWholeDigits(text) > 3 { index += 1; continue }
            // ICU's compact form keeps the minus on a negative value that rounds to zero ("-0").
            if negative, !digits.isEmpty, signDisplay == .automatic, text.first != "-" { text = "-" + text }
            return text + suffixes[index]
        }
    }

    /// The value as a mantissa from 1 up to 10 and its power of ten, en_US style ("1.234E3",
    /// "1.5E-3", "0E0"); the mantissa follows the style's precision, six fraction digits at most
    /// by default, and is never grouped.
    private func formatScientific(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        var plain = self
        plain.usesGrouping = false
        guard !digits.isEmpty else { return plain.formatPlain(digits: [], exponent: 0, negative: false) + "E0" }
        var text = plain.formatPlain(digits: digits, exponent: 1, negative: negative)
        var power = exponent - 1
        if Self.shownWholeDigits(text) > 1 {
            // 9.9999999 rounds to "10": write it as the next power instead.
            power += 1
            text = plain.formatPlain(digits: digits, exponent: 0, negative: negative)
        }
        return text + "E" + String(power)
    }

    /// How many whole digits a formatted text shows (grouping, signs and suffixes ignored).
    private static func shownWholeDigits(_ text: String) -> Int {
        var count = 0
        for character in text {
            if character == "." { break }
            if character.isNumber { count += 1 }
        }
        return count
    }

    /// Whether dropping digits from `next` on (the rest non-zero or not) rounds the last kept
    /// digit up under the rule, for a value of that sign.
    private static func roundsUp(next: UInt8, restNonZero: Bool, lastKept: UInt8, rule: FloatingPointRoundingRule,
                                 negative: Bool) -> Bool {
        let dropped = next != 0 || restNonZero
        switch rule {
        case .toNearestOrAwayFromZero: return next >= 5
        case .up: return dropped && !negative
        case .down: return dropped && negative
        case .towardZero: return false
        case .awayFromZero: return dropped
        default: return next > 5 || (next == 5 && (restNonZero || lastKept % 2 == 1))
        }
    }

    /// The value at significant digits, as ICU writes it: rounded to at most `maximum` of them
    /// (whole digits too, so 12345 at three is "12,300"), then padded with fraction zeros to
    /// `minimum` (0.5 at three is "0.500"); no fraction limit of its own.
    private func formatSignificant(_ value: Double, minimum: Int, maximum: Int?) -> String {
        var (digits, exponent) = Self.decimalDigits(abs(value))
        if case .percent = style { exponent += 2 }
        return formatSignificant(digits: digits, exponent: exponent, negative: value < 0, minimum: minimum, maximum: maximum)
    }

    /// The same for decimal digits `0.d₁d₂… × 10^exponent` (no leading or trailing zeros; none
    /// for zero), so an integer keeps every digit (`Int64.max` at nineteen is exact, issue 231).
    private func formatSignificant(digits: [UInt8], exponent: Int, negative: Bool, minimum: Int, maximum: Int?) -> String {
        var digits = digits, exponent = exponent
        if let maximum, digits.count > max(maximum, 1) {
            let keep = max(maximum, 1)
            let next = digits[keep]
            let restNonZero = digits[(keep + 1)...].contains { $0 != 0 }
            let lastKept = digits[keep - 1]
            digits.removeSubrange(keep...)
            if Self.roundsUp(next: next, restNonZero: restNonZero, lastKept: lastKept, rule: roundingRule, negative: negative) {
                var index = digits.count - 1
                while index >= 0, digits[index] == 9 { digits[index] = 0; index -= 1 }
                if index >= 0 { digits[index] += 1 } else { digits.insert(1, at: 0); exponent += 1 }
            }
            while let last = digits.last, last == 0 { digits.removeLast() }
        }
        // Zero has no digits to place: it is "0" whatever the exponent (a percentage's included).
        if digits.isEmpty { exponent = 0 }
        var integer: [UInt8] = exponent > 0 ? Array(digits.prefix(exponent)) : []
        while integer.count < max(0, exponent) { integer.append(0) }
        var fraction: [UInt8] = []
        if !digits.isEmpty {
            if exponent < 0 { fraction = Array(repeating: 0, count: -exponent) }
            if exponent < digits.count { fraction += digits[max(0, exponent)...] }
        }
        // Zero shows one significant digit, its "0".
        var shown = digits.isEmpty ? 1 : (exponent > 0 ? integer.count + fraction.count : fraction.count + exponent)
        while shown < minimum { fraction.append(0); shown += 1 }
        var integerPart = integer.isEmpty ? "0" : integer.map { String($0) }.joined()
        if usesGrouping { integerPart = Self.grouped(integerPart) }
        return assemble(integer: integerPart, fraction: fraction.map { String($0) }.joined(), negative: negative && !digits.isEmpty)
    }

    /// How many whole increments `value` (in percent when `percent`) rounds to under the rule,
    /// worked in decimal from each number's shortest digits, as ICU does. Nil when the digits don't
    /// fit in 64-bit integers.
    static func decimalSteps(_ value: Double, of increment: Double, percent: Bool,
                             rule: FloatingPointRoundingRule) -> Double? {
        func whole(_ digits: [UInt8]) -> Int64? {
            var result: Int64 = 0
            for digit in digits {
                let (times, o1) = result.multipliedReportingOverflow(by: 10)
                let (plus, o2) = times.addingReportingOverflow(Int64(digit))
                if o1 || o2 { return nil }
                result = plus
            }
            return result
        }
        func scaled(_ number: Int64, _ power: Int) -> Int64? {
            var result = number
            for _ in 0..<power {
                let (times, overflow) = result.multipliedReportingOverflow(by: 10)
                if overflow { return nil }
                result = times
            }
            return result
        }
        let (valueDigits, valueExponent) = decimalDigits(abs(value))
        let (stepDigits, stepExponent) = decimalDigits(increment)
        if valueDigits.isEmpty { return 0 }
        guard !stepDigits.isEmpty, let v = whole(valueDigits), let i = whole(stepDigits) else { return nil }
        // value = v × 10^(valueExponent − its digit count), and likewise the increment.
        let power = (valueExponent - valueDigits.count + (percent ? 2 : 0)) - (stepExponent - stepDigits.count)
        guard let numerator = power >= 0 ? scaled(v, power) : v,
              let denominator = power >= 0 ? i : scaled(i, -power) else { return nil }
        var quotient = numerator / denominator
        let remainder = numerator % denominator
        let negative = value < 0
        if remainder != 0 {
            let twice = remainder.multipliedReportingOverflow(by: 2)
            let half = twice.overflow ? 1 : (twice.partialValue < denominator ? -1 : (twice.partialValue == denominator ? 0 : 1))
            switch rule {
            case .toNearestOrAwayFromZero: if half >= 0 { quotient += 1 }
            case .up: if !negative { quotient += 1 }
            case .down: if negative { quotient += 1 }
            case .towardZero: break
            case .awayFromZero: quotient += 1
            default: if half > 0 || (half == 0 && quotient % 2 == 1) { quotient += 1 }
            }
        }
        return negative ? -Double(quotient) : Double(quotient)
    }

    /// Adds one unit in the last fraction place, carrying into the whole part.
    private static func increment(_ integer: inout [UInt8], _ fraction: inout [UInt8]) {
        var index = fraction.count - 1
        while index >= 0 {
            if fraction[index] < 9 { fraction[index] += 1; return }
            fraction[index] = 0
            index -= 1
        }
        index = integer.count - 1
        while index >= 0 {
            if integer[index] < 9 { integer[index] += 1; return }
            integer[index] = 0
            index -= 1
        }
        integer.insert(1, at: 0)
    }

    /// The shortest decimal digits of a finite, non-negative value, as `0.d₁d₂… × 10^exponent`
    /// (from Swift's shortest round-trip description; no leading or trailing zeros).
    static func decimalDigits(_ value: Double) -> (digits: [UInt8], exponent: Int) {
        let description = "\(value)"
        var mantissa = Substring(description)
        var exponent10 = 0
        if let e = description.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mantissa = description[..<e]
            exponent10 = Int(description[description.index(after: e)...]) ?? 0
        }
        var digits: [UInt8] = []
        var pointPosition: Int?
        for character in mantissa {
            if character == "." { pointPosition = digits.count } else if let digit = character.wholeNumberValue { digits.append(UInt8(digit)) }
        }
        var exponent = (pointPosition ?? digits.count) + exponent10
        while let first = digits.first, first == 0 { digits.removeFirst(); exponent -= 1 }
        while let last = digits.last, last == 0 { digits.removeLast() }
        if digits.isEmpty { return ([], 0) }
        return (digits, exponent)
    }

    public func format<I: BinaryInteger>(_ value: I) -> String {
        if style == .decimal, notation != .automatic {
            // The integer's own digits, not a Double's 53 bits (issue 558).
            var digits = String(value.magnitude).compactMap { $0.wholeNumberValue.map(UInt8.init) }
            let exponent = digits == [0] ? 0 : digits.count
            while let last = digits.last, last == 0 { digits.removeLast() }
            return formatNotation(digits: digits, exponent: exponent, negative: value < 0)
        }
        if let minimum = minimumSignificantDigits, roundingIncrement == nil {
            // The integer's own digits, not a Double's 53 bits; an integer percentage is already
            // in percent (7 → "7%"), so it isn't scaled.
            var digits = String(value.magnitude).compactMap { $0.wholeNumberValue.map(UInt8.init) }
            let exponent = digits == [0] ? 0 : digits.count
            while let last = digits.last, last == 0 { digits.removeLast() }
            return formatSignificant(digits: digits, exponent: exponent, negative: value < 0, minimum: minimum, maximum: maximumSignificantDigits)
        }
        if let increment = roundingIncrement, increment > 0 {
            // An integer percentage is already in percent (7 → "7%"), so it isn't scaled by 100
            // the way the floating-point path scales 0.07.
            let shown = (Double(value) / increment).rounded(roundingRule) * increment
            var plain = self
            plain.roundingIncrement = nil
            if shown.rounded() == shown, abs(shown) < 9e15 { return plain.format(Int64(shown)) }
            if case .percent = style { return plain.format(shown / 100) }
            return plain.format(shown)
        }
        let magnitude = value.magnitude
        var integerPart = String(magnitude)
        if usesGrouping { integerPart = Self.grouped(integerPart) }
        let range = fractionRange
        let fraction = String(repeating: "0", count: range.lowerBound)
        return assemble(integer: integerPart, fraction: fraction, negative: value < 0)
    }

    private func assemble(integer: String, fraction: String, negative: Bool) -> String {
        var body = integer
        if !fraction.isEmpty { body += "." + fraction }
        let sign: String
        switch signDisplay {
        case .automatic: sign = negative ? "-" : ""
        case .never: sign = ""
        case .always(let includingZero):
            if negative { sign = "-" } else {
                // Zero is what is shown: every digit of it a 0 ("0.00" after rounding).
                var zero = true
                for character in body where character != "0" && character != "." && character != "," { zero = false; break }
                sign = zero && !includingZero ? "" : "+"
            }
        }
        switch style {
        case .decimal: return sign + body
        case .percent: return sign + body + "%"
        case .currency(let code): return sign + Self.currencySymbol(code) + body
        }
    }

    /// The number in `text`: grouping, a currency symbol, a percent sign and spaces are ignored;
    /// nil when nothing parses (Foundation's strategies reject `abc` and accept `12.7`).
    public func parse(_ text: String) -> Double? {
        var cleaned = ""
        var sawPercent = false
        for character in text {
            if character.isNumber || character == "." || character == "-" { cleaned.append(character) }
            else if character == "%" { sawPercent = true }
        }
        guard !cleaned.isEmpty, let value = Double(cleaned) else { return nil }
        if case .percent = style { return value / 100 }
        return sawPercent ? value / 100 : value
    }

    // MARK: Digits

    private static func grouped(_ digits: String) -> String {
        guard digits.count > 3 else { return digits }
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { result.append(",") }
            result.append(character)
        }
        return result
    }
}

#if os(WASI)
import FoundationEssentials

/// A type that converts a given data type into a representation in another type, such as a string.
public protocol FormatStyle: Hashable, Sendable {
    associatedtype FormatInput
    associatedtype FormatOutput
    func format(_ value: FormatInput) -> FormatOutput
    func locale(_ locale: Locale) -> Self
}

extension FormatStyle {
    public func locale(_ locale: Locale) -> Self { self }
}

/// A type that parses an input into an output, the inverse of a format style.
public protocol ParseStrategy: Hashable, Sendable {
    associatedtype ParseInput
    associatedtype ParseOutput
    func parse(_ value: ParseInput) throws -> ParseOutput
}

/// A format style that can parse the strings it produces.
public protocol ParseableFormatStyle: FormatStyle {
    associatedtype Strategy: ParseStrategy where Strategy.ParseInput == FormatOutput, Strategy.ParseOutput == FormatInput
    var parseStrategy: Strategy { get }
}

/// The error a parse strategy throws for text it cannot read.
public struct FormatParseError: Error, Sendable {
    public let text: String
}

/// Configuration for the number format styles.
public enum NumberFormatStyleConfiguration {
    /// The number of fraction digits a style shows.
    public struct Precision: Hashable, Sendable {
        package var minimum: Int
        package var maximum: Int?
        /// Significant digits instead of fraction digits (nil: fraction digits).
        package var minimumSignificant: Int? = nil
        package var maximumSignificant: Int? = nil

        public static func fractionLength(_ length: Int) -> Precision { Precision(minimum: length, maximum: length) }
        public static func fractionLength<R: RangeExpression>(_ limits: R) -> Precision where R.Bound == Int {
            let range = limits.relative(to: 0..<100)
            return Precision(minimum: range.lowerBound, maximum: range.upperBound - 1)
        }
        /// Exactly `digits` significant digits (0.5 at three is "0.500", 12345 is "12,300").
        public static func significantDigits(_ digits: Int) -> Precision {
            Precision(minimum: 0, maximum: nil, minimumSignificant: digits, maximumSignificant: digits)
        }
        /// Between the range's bounds of significant digits (an open upper bound: no limit).
        public static func significantDigits<R: RangeExpression>(_ limits: R) -> Precision where R.Bound == Int {
            let range = limits.relative(to: 1..<1000)
            return Precision(minimum: 0, maximum: nil, minimumSignificant: range.lowerBound,
                             maximumSignificant: range.upperBound >= 1000 ? nil : range.upperBound - 1)
        }
    }

    /// When the sign is shown (`sign(strategy:)`).
    public struct SignDisplayStrategy: Hashable, Sendable {
        package let display: _NumberFormatting.SignDisplay
        /// A minus sign on negative values only.
        public static var automatic: SignDisplayStrategy { SignDisplayStrategy(display: .automatic) }
        /// No sign, even on negative values.
        public static var never: SignDisplayStrategy { SignDisplayStrategy(display: .never) }
        /// A plus sign on positive values too, and on zero unless `includingZero` is false.
        public static func always(includingZero: Bool = true) -> SignDisplayStrategy {
            SignDisplayStrategy(display: .always(includingZero: includingZero))
        }
    }

    /// How a number is written (`notation(_:)`).
    public struct Notation: Hashable, Sendable {
        package let notation: _NumberFormatting.Notation
        /// Plainly ("1,234").
        public static var automatic: Notation { Notation(notation: .automatic) }
        /// Shortened with a magnitude suffix ("1.2K", "3.4M").
        public static var compactName: Notation { Notation(notation: .compactName) }
        /// As a mantissa and power of ten ("1.234E3").
        public static var scientific: Notation { Notation(notation: .scientific) }
    }

    /// Whether thousands are grouped.
    public struct Grouping: Hashable, Sendable {
        package let groups: Bool
        public static let automatic = Grouping(groups: true)
        public static let never = Grouping(groups: false)
    }
}

extension _NumberFormatting {
    private var locale: Locale { localeIdentifier.map(Locale.init(identifier:)) ?? .current }
    /// A text of `format` as the locale writes it.
    package func localized(_ text: String) -> String {
        let locale = locale
        return _LocaleNumbers.localized(text, style: style, language: locale.languageCode, region: locale.regionCode)
    }
    package func parseLocalized(_ text: String) -> Double? {
        let locale = locale
        return parse(_LocaleNumbers.canonical(text, language: locale.languageCode, region: locale.regionCode))
    }

    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> _NumberFormatting {
        var copy = self
        copy.minimumFractionDigits = precision.minimum
        copy.maximumFractionDigits = precision.maximum
        copy.minimumSignificantDigits = precision.minimumSignificant
        copy.maximumSignificantDigits = precision.maximumSignificant
        return copy
    }

    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> _NumberFormatting {
        var copy = self
        copy.usesGrouping = grouping.groups
        return copy
    }

    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> _NumberFormatting {
        var copy = self
        copy.signDisplay = strategy.display
        return copy
    }

    public func rounded(rule: FloatingPointRoundingRule, increment: Double?) -> _NumberFormatting {
        var copy = self
        copy.roundingRule = rule
        copy.roundingIncrement = increment
        return copy
    }
}

/// A structure that converts between integer values and their textual representations.
public struct IntegerFormatStyle<Value: BinaryInteger>: ParseableFormatStyle {
    public var core = _NumberFormatting()
    public init() {}
    public init(locale: Locale) { core.localeIdentifier = locale.identifier }
    public func format(_ value: Value) -> String { core.localized(core.format(value)) }
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
    public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
    public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }

    /// The integer as a percentage (7 → "7%").
    public struct Percent: ParseableFormatStyle {
        public var core = _NumberFormatting(style: .percent)
        public init() {}
        public func format(_ value: Value) -> String { core.localized(core.format(value)) }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
        public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }
    }

    /// The integer as an amount of a currency (1234 → "$1,234.00").
    public struct Currency: ParseableFormatStyle {
        public var core: _NumberFormatting
        public init(code: String) { core = _NumberFormatting(style: .currency(code)) }
        public func format(_ value: Value) -> String { core.localized(core.format(value)) }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
        public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }
    }
}

/// A structure that converts between floating-point values and their textual representations.
public struct FloatingPointFormatStyle<Value: BinaryFloatingPoint>: ParseableFormatStyle {
    public var core = _NumberFormatting()
    public init() {}
    public init(locale: Locale) { core.localeIdentifier = locale.identifier }
    public func format(_ value: Value) -> String { core.localized(core.format(Double(value))) }
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
    public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
    public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }

    /// The value as a percentage (0.25 → "25%").
    public struct Percent: ParseableFormatStyle {
        public var core = _NumberFormatting(style: .percent)
        public init() {}
        public func format(_ value: Value) -> String { core.localized(core.format(Double(value))) }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
        public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }
    }

    /// The value as an amount of a currency (12.5 → "$12.50").
    public struct Currency: ParseableFormatStyle {
        public var core: _NumberFormatting
        public init(code: String) { core = _NumberFormatting(style: .currency(code)) }
        public func format(_ value: Value) -> String { core.localized(core.format(Double(value))) }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
        public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }
    }
}

/// Parses the text of an integer format style (a fraction is truncated, as Foundation does).
public struct IntegerParseStrategy<Format: FormatStyle>: ParseStrategy where Format.FormatInput: BinaryInteger {
    package let core: _NumberFormatting
    public func parse(_ value: String) throws -> Format.FormatInput {
        guard let number = core.parseLocalized(value), let result = Format.FormatInput(exactly: number.rounded(.towardZero)) else { throw FormatParseError(text: value) }
        return result
    }
}

/// Parses the text of a floating-point format style.
public struct FloatingPointParseStrategy<Format: FormatStyle>: ParseStrategy where Format.FormatInput: BinaryFloatingPoint {
    package let core: _NumberFormatting
    public func parse(_ value: String) throws -> Format.FormatInput {
        guard let number = core.parseLocalized(value) else { throw FormatParseError(text: value) }
        return Format.FormatInput(number)
    }
}

// `.number` hangs off the plain style, `.percent` and `.currency` off their own styles, as in
// Foundation: one declaration each, so `format: .percent` is unambiguous.
extension FormatStyle where Self == IntegerFormatStyle<Int> {
    public static var number: IntegerFormatStyle<Int> { IntegerFormatStyle() }
}
extension FormatStyle where Self == IntegerFormatStyle<Int>.Percent {
    public static var percent: IntegerFormatStyle<Int>.Percent { IntegerFormatStyle<Int>.Percent() }
}
extension FormatStyle where Self == IntegerFormatStyle<Int>.Currency {
    public static func currency(code: String) -> IntegerFormatStyle<Int>.Currency { IntegerFormatStyle<Int>.Currency(code: code) }
}
extension FormatStyle where Self == IntegerFormatStyle<Int64> {
    public static var number: IntegerFormatStyle<Int64> { IntegerFormatStyle() }
}
extension FormatStyle where Self == IntegerFormatStyle<UInt> {
    public static var number: IntegerFormatStyle<UInt> { IntegerFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double> {
    public static var number: FloatingPointFormatStyle<Double> { FloatingPointFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Percent {
    public static var percent: FloatingPointFormatStyle<Double>.Percent { FloatingPointFormatStyle<Double>.Percent() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Currency {
    public static func currency(code: String) -> FloatingPointFormatStyle<Double>.Currency { FloatingPointFormatStyle<Double>.Currency(code: code) }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float> {
    public static var number: FloatingPointFormatStyle<Float> { FloatingPointFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float>.Percent {
    public static var percent: FloatingPointFormatStyle<Float>.Percent { FloatingPointFormatStyle<Float>.Percent() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float>.Currency {
    public static func currency(code: String) -> FloatingPointFormatStyle<Float>.Currency { FloatingPointFormatStyle<Float>.Currency(code: code) }
}

extension BinaryInteger {
    /// The integer formatted by `style` (`1234.formatted(.number)`).
    public func formatted<F: FormatStyle>(_ style: F) -> F.FormatOutput where F.FormatInput == Self { style.format(self) }
    /// The integer formatted the default way ("1,234").
    public func formatted() -> String { IntegerFormatStyle<Self>().format(self) }
}

extension BinaryFloatingPoint {
    public func formatted<F: FormatStyle>(_ style: F) -> F.FormatOutput where F.FormatInput == Self { style.format(self) }
    /// The value formatted the default way ("3.14159", up to six fraction digits).
    public func formatted() -> String { FloatingPointFormatStyle<Self>().format(self) }
}

// MARK: - Formatter

/// Foundation's `Formatter` on wasm: string conversions of arbitrary values, overridable. An
/// `NSObject`, as Apple's is, so formatters hash and compare by identity (a struct holding one
/// stays `Hashable`, as SwiftDate's `DateInRegion` is).
open class Formatter: NSObject {
    public override init() { super.init() }
    /// The string for `obj`, nil when the formatter cannot represent it.
    open func string(for obj: Any?) -> String? { nil }
    /// The string shown while editing (the same by default).
    open func editingString(for obj: Any) -> String? { string(for: obj) }
    /// The value read from `string`, nil when it does not parse.
    open func value(from string: String) -> Any? { nil }
}

/// Foundation's `NumberFormatter` on wasm: the none, decimal, percent, currency and ordinal styles.
open class NumberFormatter: Formatter, @unchecked Sendable {
    public enum Style: Int, Sendable { case none = 0, decimal, currency, percent, scientific, spellOut, ordinal }

    open var numberStyle: Style = .none
    open var minimumFractionDigits = 0
    open var maximumFractionDigits = 0
    open var usesGroupingSeparator = false
    open var currencyCode = "USD"
    private var _currencySymbol: String?
    /// The symbol for `currencyCode`, as en_US writes it ("$", "€", "CA$"; a code with no symbol
    /// of its own is the code). Setting it keeps the symbol given; currency strings still format
    /// with the code's own symbol.
    open var currencySymbol: String! {
        get {
            if let _currencySymbol { return _currencySymbol }
            let symbol = _NumberFormatting.currencySymbol(currencyCode)
            return symbol.last == "\u{00A0}" ? String(symbol.dropLast()) : symbol
        }
        set { _currencySymbol = newValue }
    }
    private var _internationalCurrencySymbol: String?
    /// The ISO 4217 code for the currency ("USD").
    open var internationalCurrencySymbol: String! {
        get { _internationalCurrencySymbol ?? currencyCode.uppercased() }
        set { _internationalCurrencySymbol = newValue }
    }
    /// Whether a number with no fraction digits still shows its decimal point ("12.").
    open var alwaysShowsDecimalSeparator = false
    /// Whether `number(from:)` accepts a fraction; false reads only whole numbers.
    open var allowsFloats = true
    /// The fewest integer digits shown, padded with leading zeros ("007" for 3); 0 or 1 adds none.
    open var minimumIntegerDigits = 0
    /// Text after a number that is zero or more ("K" in "12K").
    open var positiveSuffix: String! = ""
    /// Text after a negative number.
    open var negativeSuffix: String! = ""
    /// The locale the formatter is for. Kept, not applied: numbers format as en_US
    /// (decision 0017).
    open lazy var locale: Locale = .current

    private var core: _NumberFormatting {
        var core: _NumberFormatting
        switch numberStyle {
        case .none, .scientific, .spellOut:
            core = _NumberFormatting(style: .decimal)
            core.usesGrouping = usesGroupingSeparator
            core.maximumFractionDigits = maximumFractionDigits
        case .decimal:
            core = _NumberFormatting(style: .decimal)
            core.maximumFractionDigits = max(maximumFractionDigits, 3)
        case .ordinal:
            core = _NumberFormatting(style: .decimal)
            core.maximumFractionDigits = 0
        case .percent:
            core = _NumberFormatting(style: .percent)
            core.maximumFractionDigits = maximumFractionDigits
        case .currency:
            core = _NumberFormatting(style: .currency(currencyCode))
            if maximumFractionDigits > 0 { core.maximumFractionDigits = maximumFractionDigits }
        }
        core.minimumFractionDigits = minimumFractionDigits
        return core
    }

    public override init() { super.init() }

    /// The string for a number of any integer or floating-point type.
    open override func string(for obj: Any?) -> String? {
        switch obj {
        case let value as Double: return format(value)
        case let value as Float: return format(Double(value))
        case let value as Int: return format(value)
        case let value as Int64: return format(value)
        case let value as UInt: return format(value)
        case let value as Int32: return format(value)
        case let value as NSNumber: return string(from: value)
        default: return nil
        }
    }

    @_disfavoredOverload
    public func string(from value: Double) -> String? { format(value) }

    /// The string for a number (Foundation's only `string(from:)`).
    public func string(from number: NSNumber) -> String? { format(number.doubleValue) }

    private func format(_ value: Double) -> String { decorate(styled(value), negative: value < 0) }

    private func format<I: BinaryInteger>(_ value: I) -> String { decorate(styled(value), negative: value < 0) }

    /// `text` with the integer digits padded, the decimal separator kept and the sign's suffix.
    private func decorate(_ text: String, negative: Bool) -> String {
        var out = text
        if minimumIntegerDigits > 1, let first = out.firstIndex(where: \.isNumber) {
            let integer = out[first...].prefix { $0.isNumber || $0 == "," }
            let digits = integer.filter(\.isNumber).count
            if digits < minimumIntegerDigits {
                out.insert(contentsOf: String(repeating: "0", count: minimumIntegerDigits - digits), at: first)
            }
        }
        if alwaysShowsDecimalSeparator, !out.contains("."), let last = out.lastIndex(where: \.isNumber) {
            out.insert(".", at: out.index(after: last))
        }
        return out + ((negative ? negativeSuffix : positiveSuffix) ?? "")
    }

    private func styled(_ value: Double) -> String {
        guard numberStyle == .ordinal else { return core.format(value) }
        let rounded = value.rounded(.toNearestOrEven)
        guard let whole = Int(exactly: rounded) else { return core.format(value) }
        return styled(whole)
    }

    private func styled<I: BinaryInteger>(_ value: I) -> String {
        guard numberStyle == .ordinal else { return core.format(value) }
        // English suffixes: 1st, 2nd, 3rd, then th, with 11th to 13th in every hundred.
        let lastTwo = Int(value.magnitude % 100)
        let suffix: String
        switch (lastTwo / 10 == 1 ? 0 : lastTwo % 10) {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
        return core.format(value) + suffix
    }

    /// The number in `string`, nil when it does not parse.
    public func number(from string: String) -> Double? {
        #if canImport(ObjectiveC)
        // Through `getObjectValue`, as Foundation's, so a subclass's own reading applies.
        var object: AnyObject?
        try? getObjectValue(&object, for: string, range: nil)
        return (object as? NSNumber)?.doubleValue
        #else
        parse(string)
        #endif
    }

    open override func value(from string: String) -> Any? { parse(string) }

    private func parse(_ string: String) -> Double? {
        var text = string
        for suffix in [positiveSuffix ?? "", negativeSuffix ?? ""] where !suffix.isEmpty && text.hasSuffix(suffix) {
            text.removeLast(suffix.count)
            break
        }
        guard let value = core.parse(text) else { return nil }
        return allowsFloats || value.rounded(.towardZero) == value ? value : nil
    }

    #if canImport(ObjectiveC)
    /// Reads the number in `string` into `obj` (an `NSNumber`); subclasses override it to read
    /// their own forms, as Foundation's does. Throws nothing here: a string that does not
    /// parse leaves `obj` nil.
    open func getObjectValue(_ obj: AutoreleasingUnsafeMutablePointer<AnyObject?>?, for string: String,
                             range rangep: UnsafeMutablePointer<NSRange>?) throws {
        obj?.pointee = parse(string).map { NSNumber(value: $0) }
    }
    #endif
}

/// A format style whose output changes only at discrete inputs, so a view showing it can
/// schedule its next update (`SystemFormatStyle`'s timers and offsets).
public protocol DiscreteFormatStyle: FormatStyle {
    /// The latest input before `input` whose output differs from `input`'s.
    func discreteInput(before input: FormatInput) -> FormatInput?
    /// The earliest input after `input` whose output differs from `input`'s.
    func discreteInput(after input: FormatInput) -> FormatInput?
    /// The input just before `input`.
    func input(before input: FormatInput) -> FormatInput?
    /// The input just after `input`.
    func input(after input: FormatInput) -> FormatInput?
}

extension DiscreteFormatStyle where FormatInput == Date {
    public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
    public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }
}
#endif

// MARK: - ListFormatter (decision 0021)

#if os(WASI)
/// Foundation's `ListFormatter`: items joined as English prose ("a, b, and c", the serial
/// comma as Foundation's en_US) or with the locale's word ("a, b et c").
open class ListFormatter: Formatter, @unchecked Sendable {
    public var locale: Locale = .current
    public var itemFormatter: Formatter?

    public override init() { super.init() }

    /// The items joined with the locale's conjunction.
    open class func localizedString(byJoining strings: [String]) -> String {
        ListFormatter().string(from: strings) ?? ""
    }

    open func string(from items: [Any]) -> String? {
        let strings = items.map { item -> String in
            if let formatter = itemFormatter, let text = formatter.string(for: item) { return text }
            return "\(item)"
        }
        let word = _LocaleNumbers.conjunction(or: false, language: locale.languageCode)
        switch strings.count {
        case 0: return ""
        case 1: return strings[0]
        case 2 where word == nil: return "\(strings[0]) and \(strings[1])"
        case _ where word != nil: return strings.dropLast().joined(separator: ", ") + " \(word!) " + strings[strings.count - 1]
        default: return strings.dropLast().joined(separator: ", ") + ", and " + strings[strings.count - 1]
        }
    }

    open override func string(for obj: Any?) -> String? {
        guard let items = obj as? [Any] else { return nil }
        return string(from: items)
    }
}
#endif
