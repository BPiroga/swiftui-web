// Live time formats (iOS 18): timers, stopwatches, offsets and natural date references that a
// `Text(.now, format:)` keeps current as the clock moves. Each formats a date (normally now)
// into an attributed string; the text re-resolves every second, as a timer date style does.
import WebFoundation

/// A collection of format styles for live-updating time information in text views.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
public enum SystemFormatStyle {}

/// A system format style that a text keeps current by formatting the clock's date.
package protocol _LiveDateFormatStyle: Hashable, Sendable {
    func _liveString(at date: Date) -> String
}

// MARK: - Shared formatting

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
package enum _LiveTimeFormatting {
    package static func seconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    /// Digits after the decimal point for a precision: none at a second or more, else enough
    /// for it (10 ms gives two), at most three.
    package static func fractionDigits(_ precision: Double) -> Int {
        guard precision > 0, precision < 1 else { return 0 }
        var digits = 0, step = precision
        while step < 0.999, digits < 3 {
            step *= 10
            digits += 1
        }
        return digits
    }

    /// The smallest field a clock pattern keeps when it shows at most `maxFields` fields, counted
    /// from hours when there are any, else from minutes: a clock always shows two. 0 is the
    /// fraction, 1 seconds, 2 minutes.
    package static func smallestField(_ value: Double, showsHours: Bool, fractionDigits digits: Int, maxFields: Int) -> Int {
        let hasHours = showsHours && max(0, value) >= 3600
        let fields = (hasHours ? 3 : 2) + (digits > 0 ? 1 : 0)
        let kept = min(fields, max(2, maxFields))
        let largest = hasHours ? 3 : 2
        return max(digits > 0 ? 0 : 1, largest - kept + 1)
    }

    /// "4:32", "1:23:45" or, with fractions, "0:05.23". Without `showsHours`, minutes run past 59.
    /// Past `maxFields`, the smallest fields are left off ("1:23" for 1:23:45.67 at two).
    package static func pattern(_ value: Double, showsHours: Bool, fractionDigits digits: Int, roundsUp: Bool = false, maxFields: Int = .max) -> String {
        let smallest = smallestField(value, showsHours: showsHours, fractionDigits: digits, maxFields: maxFields)
        if smallest > 0, digits > 0 {
            return pattern(value, showsHours: showsHours, fractionDigits: 0, roundsUp: roundsUp, maxFields: maxFields)
        }
        if smallest == 2 {
            let whole = Int((max(0, value) + 1e-9).rounded(.down))
            let hours = whole / 3600, minutes = (whole % 3600) / 60
            return "\(hours):\(minutes < 10 ? "0" : "")\(minutes)"
        }
        var scale = 1.0
        for _ in 0..<digits { scale *= 10 }
        var units = max(0, value) * scale
        units = roundsUp ? (units - 1e-9).rounded(.up) : (units + 1e-9).rounded(.down)
        let whole = Int(units / scale)
        let fraction = Int(units) - whole * Int(scale)
        let hours = showsHours ? whole / 3600 : 0
        let minutes = showsHours ? (whole % 3600) / 60 : whole / 60
        let seconds = whole % 60
        func two(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        var text = hours > 0 ? "\(hours):\(two(minutes)):\(two(seconds))" : "\(minutes):\(two(seconds))"
        if digits > 0 {
            var tail = String(fraction)
            while tail.count < digits { tail = "0" + tail }
            text += "." + tail
        }
        return text
    }

    /// The step a precision moves the output by: its own length, or a second when it is a
    /// second or more.
    package static func step(_ precision: Double) -> Double { precision > 0 && precision < 1 ? precision : 1 }

    /// The next date after `date` at which a value counted from `base` in `step`s changes.
    package static func boundary(after date: Date, base: Date, step: Double) -> Date {
        let offset = date.timeIntervalSince(base)
        return base.addingTimeInterval(((offset / step).rounded(.down) + 1) * step)
    }

    package static func boundary(before date: Date, base: Date, step: Double) -> Date {
        let offset = date.timeIntervalSince(base)
        return base.addingTimeInterval(((offset / step).rounded(.up) - 1) * step)
    }

    package static func unit(_ count: Int, _ name: String) -> String { "\(count) \(name)\(count == 1 ? "" : "s")" }

    package static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August",
                                     "September", "October", "November", "December"]
    package static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
}

// MARK: - Timer

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle {
    /// A countdown or count-up timer within an interval: "4:32", "1:23:45".
    public struct Timer: DiscreteFormatStyle, Codable, Hashable, Sendable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        package var interval: Range<Date>
        package var countsDown: Bool
        package var showsHours: Bool
        package var maxFieldCount: Int
        package var maxPrecision: Duration
        package var locale: Locale = .autoupdatingCurrent

        /// A timer that counts down from the interval's length to zero.
        public init(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            self.interval = interval
            countsDown = true
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        /// A timer that counts up from zero to the interval's length.
        public init(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3, maxPrecision: Duration = .seconds(1)) {
            self.interval = interval
            countsDown = false
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        private var precision: Double { _LiveTimeFormatting.seconds(maxPrecision) }

        package func string(_ input: Date) -> String {
            let clamped = min(max(input, interval.lowerBound), interval.upperBound)
            let value = countsDown ? interval.upperBound.timeIntervalSince(clamped) : clamped.timeIntervalSince(interval.lowerBound)
            return _LiveTimeFormatting.pattern(value, showsHours: showsHours, fractionDigits: _LiveTimeFormatting.fractionDigits(precision),
                                               roundsUp: countsDown)
        }

        public func format(_ value: Date) -> AttributedString { AttributedString(string(value)) }
        public func locale(_ locale: Locale) -> Timer { var copy = self; copy.locale = locale; return copy }

        public func discreteInput(before input: Date) -> Date? {
            guard input > interval.lowerBound else { return nil }
            let base = countsDown ? interval.upperBound : interval.lowerBound
            return max(_LiveTimeFormatting.boundary(before: input, base: base, step: _LiveTimeFormatting.step(precision)), interval.lowerBound)
        }

        public func discreteInput(after input: Date) -> Date? {
            guard input < interval.upperBound else { return nil }
            let base = countsDown ? interval.upperBound : interval.lowerBound
            return min(_LiveTimeFormatting.boundary(after: input, base: base, step: _LiveTimeFormatting.step(precision)), interval.upperBound)
        }

        public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
        public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }

        private enum Keys: String, CodingKey { case start, end, countsDown, showsHours, maxFieldCount, maxPrecision }
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            interval = try c.decode(Date.self, forKey: .start)..<c.decode(Date.self, forKey: .end)
            countsDown = try c.decode(Bool.self, forKey: .countsDown)
            showsHours = try c.decode(Bool.self, forKey: .showsHours)
            maxFieldCount = try c.decode(Int.self, forKey: .maxFieldCount)
            maxPrecision = .milliseconds(Int64((try c.decode(Double.self, forKey: .maxPrecision) * 1000).rounded()))
        }
        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(interval.lowerBound, forKey: .start)
            try c.encode(interval.upperBound, forKey: .end)
            try c.encode(countsDown, forKey: .countsDown)
            try c.encode(showsHours, forKey: .showsHours)
            try c.encode(maxFieldCount, forKey: .maxFieldCount)
            try c.encode(precision, forKey: .maxPrecision)
        }
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle.Timer: _LiveDateFormatStyle {
    package func _liveString(at date: Date) -> String { string(date) }
}

// MARK: - Stopwatch

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle {
    /// Elapsed time counting up from zero: "0:05.23".
    public struct Stopwatch: DiscreteFormatStyle, Codable, Hashable, Sendable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString

        package var startDate: Date
        package var showsHours: Bool
        package var maxFieldCount: Int
        package var maxPrecision: Duration
        package var locale: Locale = .autoupdatingCurrent

        /// A stopwatch counting up from zero at `startDate`.
        public init(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4, maxPrecision: Duration = .milliseconds(10)) {
            self.startDate = startDate
            self.showsHours = showsHours
            self.maxFieldCount = maxFieldCount
            self.maxPrecision = maxPrecision
        }

        private var precision: Double { _LiveTimeFormatting.seconds(maxPrecision) }

        package func string(_ input: Date) -> String {
            _LiveTimeFormatting.pattern(input.timeIntervalSince(startDate), showsHours: showsHours,
                                        fractionDigits: _LiveTimeFormatting.fractionDigits(precision), maxFields: maxFieldCount)
        }

        /// How far the output moves at `input`: a minute once seconds are left off, a second
        /// once the fraction is, else the precision's step.
        private func step(at input: Date) -> Double {
            let digits = _LiveTimeFormatting.fractionDigits(precision)
            switch _LiveTimeFormatting.smallestField(input.timeIntervalSince(startDate), showsHours: showsHours, fractionDigits: digits, maxFields: maxFieldCount) {
            case 2: return 60
            case 1: return 1
            default: return _LiveTimeFormatting.step(precision)
            }
        }

        public func format(_ value: Date) -> AttributedString { AttributedString(string(value)) }
        public func locale(_ locale: Locale) -> Stopwatch { var copy = self; copy.locale = locale; return copy }

        public func discreteInput(before input: Date) -> Date? {
            guard input > startDate else { return nil }
            return max(_LiveTimeFormatting.boundary(before: input, base: startDate, step: step(at: input)), startDate)
        }

        public func discreteInput(after input: Date) -> Date? {
            guard input >= startDate else { return startDate }
            return _LiveTimeFormatting.boundary(after: input, base: startDate, step: step(at: input))
        }

        public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
        public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }

        private enum Keys: String, CodingKey { case startDate, showsHours, maxFieldCount, maxPrecision }
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            startDate = try c.decode(Date.self, forKey: .startDate)
            showsHours = try c.decode(Bool.self, forKey: .showsHours)
            maxFieldCount = try c.decode(Int.self, forKey: .maxFieldCount)
            maxPrecision = .milliseconds(Int64((try c.decode(Double.self, forKey: .maxPrecision) * 1000).rounded()))
        }
        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(startDate, forKey: .startDate)
            try c.encode(showsHours, forKey: .showsHours)
            try c.encode(maxFieldCount, forKey: .maxFieldCount)
            try c.encode(precision, forKey: .maxPrecision)
        }
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle.Stopwatch: _LiveDateFormatStyle {
    package func _liveString(at date: Date) -> String { string(date) }
}

// MARK: - Date offset

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle {
    /// The offset between a date and an anchor: "3:46" when the fields are a time pattern's,
    /// else in calendar units ("3 months, 11 days").
    public struct DateOffset: DiscreteFormatStyle, Codable, Hashable, Sendable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString
        public typealias Field = Date.ComponentsFormatStyle.Field

        package var anchor: Date
        package var allowedFields: Set<Field>
        package var maxFieldCount: Int
        package var sign: NumberFormatStyleConfiguration.SignDisplayStrategy
        package var calendar: Calendar = .autoupdatingCurrent
        package var locale: Locale = .autoupdatingCurrent

        /// The offset of the formatted date from `anchor`.
        public init(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .week, .day, .hour, .minute, .second],
                    maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) {
            self.anchor = anchor
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.sign = sign
        }

        public func calendar(_ calendar: Calendar) -> DateOffset { var copy = self; copy.calendar = calendar; return copy }
        public func locale(_ locale: Locale) -> DateOffset { var copy = self; copy.locale = locale; return copy }

        /// Whether the fields make a time pattern: minutes and seconds, or hours, minutes and seconds.
        private var isTimePattern: Bool {
            allowedFields == [.minute, .second] || allowedFields == [.hour, .minute, .second]
        }

        private var ordered: [(Field, Calendar.Component, String)] {
            let all: [(Field, Calendar.Component, String)] = [(.year, .year, "year"), (.month, .month, "month"), (.week, .weekOfYear, "week"),
                                                              (.day, .day, "day"), (.hour, .hour, "hour"), (.minute, .minute, "minute"),
                                                              (.second, .second, "second")]
            return all.filter { allowedFields.contains($0.0) }
        }

        private func signPrefix(negative: Bool, zero: Bool) -> String {
            if sign == .never { return "" }
            if negative { return "-" }
            if sign == .always(includingZero: true) { return "+" }
            if sign == .always(includingZero: false) { return zero ? "" : "+" }
            return ""
        }

        package func string(_ input: Date) -> String {
            let offset = input.timeIntervalSince(anchor)
            let magnitude = abs(offset)
            if isTimePattern {
                let text = _LiveTimeFormatting.pattern(magnitude, showsHours: allowedFields.contains(.hour), fractionDigits: 0)
                return signPrefix(negative: offset <= -1, zero: magnitude < 1) + text
            }
            let (from, to) = offset < 0 ? (input, anchor) : (anchor, input)
            let fields = ordered
            let components = calendar.dateComponents(Set(fields.map(\.1)), from: from, to: to)
            var parts: [String] = []
            for (_, component, name) in fields {
                guard parts.count < max(maxFieldCount, 1) else { break }
                let value = abs(components.value(for: component) ?? 0)
                if value > 0 { parts.append(_LiveTimeFormatting.unit(value, name)) }
            }
            if parts.isEmpty, let smallest = fields.last { parts = [_LiveTimeFormatting.unit(0, smallest.2)] }
            return signPrefix(negative: offset <= -1, zero: parts.first?.hasPrefix("0 ") ?? true) + parts.joined(separator: ", ")
        }

        public func format(_ value: Date) -> AttributedString { AttributedString(string(value)) }

        /// The smallest unit shown, in seconds (a minute, an hour or a day for the larger units).
        private var step: Double {
            if allowedFields.contains(.second) { return 1 }
            if allowedFields.contains(.minute) { return 60 }
            if allowedFields.contains(.hour) { return 3600 }
            return 86400
        }

        public func discreteInput(before input: Date) -> Date? { _LiveTimeFormatting.boundary(before: input, base: anchor, step: step) }
        public func discreteInput(after input: Date) -> Date? { _LiveTimeFormatting.boundary(after: input, base: anchor, step: step) }
        public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
        public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }

        private enum Keys: String, CodingKey { case anchor, allowedFields, maxFieldCount, sign }
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            anchor = try c.decode(Date.self, forKey: .anchor)
            allowedFields = try c.decode(Set<Field>.self, forKey: .allowedFields)
            maxFieldCount = try c.decode(Int.self, forKey: .maxFieldCount)
            switch try c.decode(String.self, forKey: .sign) {
            case "never": sign = .never
            case "always": sign = .always(includingZero: true)
            case "alwaysNonZero": sign = .always(includingZero: false)
            default: sign = .automatic
            }
        }
        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(anchor, forKey: .anchor)
            try c.encode(allowedFields, forKey: .allowedFields)
            try c.encode(maxFieldCount, forKey: .maxFieldCount)
            let name = sign == .never ? "never" : sign == .always(includingZero: true) ? "always"
                : sign == .always(includingZero: false) ? "alwaysNonZero" : "automatic"
            try c.encode(name, forKey: .sign)
        }
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle.DateOffset: _LiveDateFormatStyle {
    package func _liveString(at date: Date) -> String { string(date) }
}

// MARK: - Date reference

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle {
    /// A date in the most natural phrasing for how far it is from the formatted date: "in 2
    /// hours", "3 days ago" within the threshold, else "Monday, June 3" or "June 2019".
    public struct DateReference: DiscreteFormatStyle, Codable, Hashable, Sendable {
        public typealias FormatInput = Date
        public typealias FormatOutput = AttributedString
        public typealias Field = Date.RelativeFormatStyle.Field

        package var date: Date
        package var allowedFields: Set<Field>
        package var maxFieldCount: Int
        package var thresholdField: Field
        package var calendar: Calendar = .autoupdatingCurrent
        package var locale: Locale = .autoupdatingCurrent

        /// A reference to `date`, phrased from the formatted date.
        public init(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
                    maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day) {
            self.date = date
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.thresholdField = thresholdField
        }

        public func calendar(_ calendar: Calendar) -> DateReference { var copy = self; copy.calendar = calendar; return copy }
        public func locale(_ locale: Locale) -> DateReference { var copy = self; copy.locale = locale; return copy }

        private static let units: [(Field, Double, String)] = [(.year, 31_557_600, "year"), (.month, 2_629_800, "month"), (.week, 604_800, "week"),
                                                               (.day, 86_400, "day"), (.hour, 3_600, "hour"), (.minute, 60, "minute"),
                                                               (.second, 1, "second")]

        /// How far a date may be for the relative phrasing: up to the unit above the threshold.
        private var thresholdSpan: Double {
            switch thresholdField {
            case .second: return 60
            case .minute: return 3_600
            case .hour: return 86_400
            case .day, .week: return 2_629_800
            case .month: return 31_557_600
            default: return .infinity
            }
        }

        package func string(_ input: Date) -> String {
            let distance = date.timeIntervalSince(input)
            let magnitude = abs(distance)
            if magnitude < thresholdSpan {
                let units = Self.units.filter { allowedFields.contains($0.0) }
                guard let unit = units.first(where: { magnitude >= $0.1 }) else { return "now" }
                let count = Int(magnitude / unit.1)
                let text = _LiveTimeFormatting.unit(count, unit.2)
                return distance >= 0 ? "in " + text : text + " ago"
            }
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            let now = calendar.dateComponents([.year], from: input)
            let month = _LiveTimeFormatting.monthNames[max(0, min(11, (parts.month ?? 1) - 1))]
            if parts.year == now.year {
                let weekday = _LiveTimeFormatting.weekdayNames[max(0, min(6, (parts.weekday ?? 1) - 1))]
                return "\(weekday), \(month) \(parts.day ?? 1)"
            }
            return "\(month) \(parts.year ?? 0)"
        }

        public func format(_ value: Date) -> AttributedString { AttributedString(string(value)) }

        /// The smallest unit shown, in seconds.
        private var step: Double {
            Self.units.last { allowedFields.contains($0.0) }?.1 ?? 60
        }

        public func discreteInput(before input: Date) -> Date? { _LiveTimeFormatting.boundary(before: input, base: date, step: step) }
        public func discreteInput(after input: Date) -> Date? { _LiveTimeFormatting.boundary(after: input, base: date, step: step) }
        public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
        public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }

        private enum Keys: String, CodingKey { case date, allowedFields, maxFieldCount, thresholdField }
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            date = try c.decode(Date.self, forKey: .date)
            allowedFields = try c.decode(Set<Field>.self, forKey: .allowedFields)
            maxFieldCount = try c.decode(Int.self, forKey: .maxFieldCount)
            thresholdField = try c.decode(Field.self, forKey: .thresholdField)
        }
        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(date, forKey: .date)
            try c.encode(allowedFields, forKey: .allowedFields)
            try c.encode(maxFieldCount, forKey: .maxFieldCount)
            try c.encode(thresholdField, forKey: .thresholdField)
        }
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension SystemFormatStyle.DateReference: _LiveDateFormatStyle {
    package func _liveString(at date: Date) -> String { string(date) }
}

// MARK: - FormatStyle names

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension FormatStyle where Self == SystemFormatStyle.Timer {
    /// A timer that counts down within the interval.
    public static func timer(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                             maxPrecision: Duration = .seconds(1)) -> SystemFormatStyle.Timer {
        SystemFormatStyle.Timer(countingDownIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }

    /// A timer that counts up within the interval.
    public static func timer(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                             maxPrecision: Duration = .seconds(1)) -> SystemFormatStyle.Timer {
        SystemFormatStyle.Timer(countingUpIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension FormatStyle where Self == SystemFormatStyle.Stopwatch {
    /// A stopwatch counting up from `startDate`.
    public static func stopwatch(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4,
                                 maxPrecision: Duration = .milliseconds(10)) -> SystemFormatStyle.Stopwatch {
        SystemFormatStyle.Stopwatch(startingAt: startDate, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension FormatStyle where Self == SystemFormatStyle.DateOffset {
    /// The offset of the date from `anchor`.
    public static func offset(to anchor: Date, allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .week, .day, .hour, .minute, .second],
                              maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic) -> SystemFormatStyle.DateOffset {
        SystemFormatStyle.DateOffset(to: anchor, allowedFields: allowedFields, maxFieldCount: maxFieldCount, sign: sign)
    }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
extension FormatStyle where Self == SystemFormatStyle.DateReference {
    /// A natural reference to `date`.
    public static func reference(to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
                                 maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day) -> SystemFormatStyle.DateReference {
        SystemFormatStyle.DateReference(to: date, allowedFields: allowedFields, maxFieldCount: maxFieldCount, thresholdField: thresholdField)
    }
}

// MARK: - Text

/// A text that formats the clock's date with a system format style each time it resolves. A
/// class, so `Text.Storage` keeps its size: a wider payload grows every `Text` value and the
/// stack a large app's view tree needs (Ember overflowed its 4 MiB wasm stack).
package final class _LiveFormattedText: Equatable, @unchecked Sendable {
    package let key: AnyHashable
    package let render: @Sendable (Date) -> String
    package init(key: AnyHashable, render: @escaping @Sendable (Date) -> String) {
        self.key = key
        self.render = render
    }
    package static func == (lhs: _LiveFormattedText, rhs: _LiveFormattedText) -> Bool { lhs === rhs || lhs.key == rhs.key }
}

extension Text {
    /// Creates a text view that displays a value formatted to an attributed string. A system
    /// format style (a timer, stopwatch, offset or date reference) keeps the text current with
    /// the clock.
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
        if let live = format as? any _LiveDateFormatStyle, input is Date {
            self.init(storage: .live(Self.liveText(live)))
        } else {
            self.init(format.format(input))
        }
    }

    private static func liveText<L: _LiveDateFormatStyle>(_ style: L) -> _LiveFormattedText {
        _LiveFormattedText(key: AnyHashable(style)) { date in style._liveString(at: date) }
    }
}
