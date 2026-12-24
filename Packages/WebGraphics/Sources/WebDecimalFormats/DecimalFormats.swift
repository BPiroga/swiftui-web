// `Decimal`'s formatting on wasm (decision 0017): `Decimal.FormatStyle` with its `Percent` and
// `Currency` styles, `.formatted()` and the `.number`, `.percent` and `.currency(code:)`
// shorthands. Written as the locale does, like the other styles; the English is held to Foundation's output on macOS and
// Linux by the root package's FrameworkTests.
//
// A module of its own because naming `Decimal` links Foundation's Decimal and what it reaches
// (3.4 MB, AttributedString and the collections among them) into every bundle that links the
// module. `import Foundation` (Packages/Shadows) re-exports it only when the app enables the
// DecimalFormatting trait, which Tools/Traits/traits.py asks of an app that names Decimal and so
// already ships it (decision 0024).
#if os(WASI)
import WebFoundation

extension Decimal {
    /// The decimal as a `Double`, through its exact text.
    fileprivate var _double: Double { Double(description) ?? 0 }

    /// A structure that converts between decimal values and their textual representations.
    public struct FormatStyle: WebFoundation.FormatStyle, Hashable, Sendable {
        var core = _NumberFormatting()
        public init() {}
        public init(locale: Locale) { core.localeIdentifier = locale.identifier }
        public func format(_ value: Decimal) -> String { core.localized(core.format(value._double)) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }

        /// The decimal as a percentage (0.25 → "25%").
        public struct Percent: WebFoundation.FormatStyle, Hashable, Sendable {
            var core = _NumberFormatting(style: .percent)
            public init() {}
            public init(locale: Locale) { core.localeIdentifier = locale.identifier }
            public func format(_ value: Decimal) -> String { core.localized(core.format(value._double)) }
            public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
            public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
            public func locale(_ locale: Locale) -> Self { var copy = self; copy.core.localeIdentifier = locale.identifier; return copy }
        }

        /// The decimal as an amount of a currency (12.5 → "$12.50").
        public struct Currency: WebFoundation.FormatStyle, Hashable, Sendable {
            var core: _NumberFormatting
            /// The ISO 4217 code of the currency the style shows amounts in.
            public let currencyCode: String
            /// The locale the style formats for.
            public var locale: Locale
            public init(code: String, locale: Locale = .current) {
                core = _NumberFormatting(style: .currency(code))
                core.localeIdentifier = locale.identifier
                currencyCode = code
                self.locale = locale
            }
            public func format(_ value: Decimal) -> String { core.localized(core.format(value._double)) }
            public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
            public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
            public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; copy.core.localeIdentifier = locale.identifier; return copy }
        }
    }

    /// The decimal formatted by `style`.
    public func formatted<S: WebFoundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Decimal { style.format(self) }
    /// The decimal formatted the default way ("1,234.5").
    public func formatted() -> String { FormatStyle().format(self) }
}

extension FormatStyle where Self == Decimal.FormatStyle {
    public static var number: Decimal.FormatStyle { Decimal.FormatStyle() }
}
extension FormatStyle where Self == Decimal.FormatStyle.Percent {
    public static var percent: Decimal.FormatStyle.Percent { Decimal.FormatStyle.Percent() }
}
extension FormatStyle where Self == Decimal.FormatStyle.Currency {
    public static func currency(code: String) -> Decimal.FormatStyle.Currency { Decimal.FormatStyle.Currency(code: code) }
}


/// `NSDecimalNumber(decimal: price)` and back: the number holds the decimal's double.
extension NSNumber {
    public convenience init(decimal dcm: Decimal) { self.init(value: dcm._double) }
    /// The decimal the double's shortest spelling names (4.75, not 4.7499999…).
    public var decimalValue: Decimal {
        let value = NSDecimalNumber._snap(doubleValue)
        return Decimal(string: String(value)) ?? Decimal(value)
    }
}

/// `price as NSNumber` (`Double(truncating: price as NSNumber)`) and, with the runtime,
/// `product.price as Decimal`: the decimal number holds the decimal's double. The bridge is to
/// `NSDecimalNumber`, which with the runtime is a subclass of `NSNumber` and else `NSNumber` itself.
/// Back, the number reads as its shortest decimal (`decimalValue`), so 4.99 stays 4.99 and not the
/// double's binary expansion.
extension Decimal: @retroactive _ObjectiveCBridgeable {
    public typealias _ObjectiveCType = NSDecimalNumber
    public func _bridgeToObjectiveC() -> NSDecimalNumber { NSDecimalNumber(value: _double) }
    public static func _forceBridgeFromObjectiveC(_ source: NSDecimalNumber, result: inout Decimal?) {
        result = source.decimalValue
    }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSDecimalNumber, result: inout Decimal?) -> Bool {
        result = source.decimalValue
        return true
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSDecimalNumber?) -> Decimal {
        source?.decimalValue ?? 0
    }
}
extension Decimal {
    /// A decimal read from text with `locale`'s decimal separator (`Decimal(string: "12,5",
    /// locale: german)`), as Foundation's reads it; a nil locale reads a point.
    @_disfavoredOverload
    public init?(string: String, locale: WebFoundation.Locale?) {
        guard let separator = locale?.decimalSeparator, separator != ".", let mark = separator.first else {
            self.init(string: string)
            return
        }
        var text = ""
        for character in string {
            if character == mark { text.append(".") } else if character != "." { text.append(character) } else { return nil }
        }
        self.init(string: text)
    }
}

/// Rounds `number` to `scale` digits after the point (before it, for a negative scale) with
/// `roundingMode`, on the decimal's own digits, so no digit is lost to a double on the way.
public func NSDecimalRound(_ result: UnsafeMutablePointer<Decimal>, _ number: UnsafePointer<Decimal>, _ scale: Int, _ roundingMode: NSDecimalNumber.RoundingMode) {
    result.pointee = Decimal._rounded(number.pointee, scale: scale, mode: roundingMode)
}

extension Decimal {
    /// `value` rounded to `scale` fraction digits, worked on its decimal spelling.
    static func _rounded(_ value: Decimal, scale: Int, mode: NSDecimalNumber.RoundingMode) -> Decimal {
        guard !value.isNaN, !value.isZero else { return value }
        var text = value.description
        let negative = text.first == "-"
        if negative { text.removeFirst() }
        // The digits, and how many of them come before the point.
        var digits: [UInt8] = []
        var whole = 0
        var sawPoint = false
        for character in text {
            if character == "." { sawPoint = true; continue }
            guard let digit = character.wholeNumberValue else {
                // A spelling with an exponent: round through the double, as before.
                let rounded = NSDecimalNumber._round(value._double, scale: scale, mode: mode)
                return Decimal(string: String(rounded)) ?? Decimal(rounded)
            }
            digits.append(UInt8(digit))
            if !sawPoint { whole += 1 }
        }
        var keep = whole + scale
        if keep >= digits.count { return value }
        if keep < 0 {
            digits.insert(contentsOf: repeatElement(0, count: -keep), at: 0)
            keep = 0
        }
        var kept = Array(digits[..<keep])
        let rest = digits[keep...]
        let restIsZero = rest.allSatisfy { $0 == 0 }
        let first = rest.first ?? 0
        let tailBeyondFirstIsZero = rest.dropFirst().allSatisfy { $0 == 0 }
        let awayFromZero: Bool
        switch mode {
        case .plain: awayFromZero = first >= 5
        case .bankers: awayFromZero = first > 5 || (first == 5 && (!tailBeyondFirstIsZero || (kept.last ?? 0) % 2 == 1))
        case .down: awayFromZero = negative && !restIsZero
        case .up: awayFromZero = !negative && !restIsZero
        }
        if awayFromZero {
            var index = kept.count - 1
            while index >= 0 {
                if kept[index] == 9 { kept[index] = 0; index -= 1 } else { kept[index] += 1; break }
            }
            if index < 0 { kept.insert(1, at: 0) }
        }
        var spelled = kept.isEmpty ? "0" : ""
        for digit in kept { spelled.append(Character(Unicode.Scalar(digit + 48))) }
        guard let significand = Decimal(string: spelled) else { return value }
        if significand.isZero { return 0 }
        return Decimal(sign: negative ? .minus : .plus, exponent: -scale, significand: significand)
    }
}
#endif
