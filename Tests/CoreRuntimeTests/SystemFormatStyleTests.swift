// The live time formats: timers and stopwatches as clock patterns, offsets as patterns or
// calendar units, natural references, the dates they change at, and a text that keeps them
// current.
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct SystemFormatStyleTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func timersCountWithinTheirInterval() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let interval = start..<start.addingTimeInterval(3_725)
        let down = SystemFormatStyle.Timer(countingDownIn: interval)
        #expect(String(down.format(start).characters) == "1:02:05")
        #expect(String(down.format(start.addingTimeInterval(3_700.5)).characters) == "0:25")
        #expect(String(down.format(start.addingTimeInterval(9_999)).characters) == "0:00")
        let up = SystemFormatStyle.Timer(countingUpIn: interval, showsHours: false)
        #expect(String(up.format(start.addingTimeInterval(3_700)).characters) == "61:40")
        #expect(down.discreteInput(after: start.addingTimeInterval(10.2)) == start.addingTimeInterval(11))
        #expect(down.discreteInput(after: interval.upperBound) == nil)
        let named: SystemFormatStyle.Timer = .timer(countingUpIn: interval, maxPrecision: .milliseconds(100))
        #expect(String(named.format(start.addingTimeInterval(5.27)).characters) == "0:05.2")
    }

    @Test func stopwatchesShowHundredths() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let watch: SystemFormatStyle.Stopwatch = .stopwatch(startingAt: start)
        #expect(String(watch.format(start.addingTimeInterval(65.234)).characters) == "1:05.23")
        #expect(String(watch.format(start.addingTimeInterval(-3)).characters) == "0:00.00")
        #expect(watch.discreteInput(after: start.addingTimeInterval(1.001))! > start.addingTimeInterval(1.001))
    }

    @Test func stopwatchesLeaveOffFieldsPastTheirCount() {
        guard #available(macOS 15, iOS 18, *) else { return }
        func text(_ fields: Int, _ seconds: Double) -> String {
            String(SystemFormatStyle.Stopwatch(startingAt: start, maxFieldCount: fields).format(start.addingTimeInterval(seconds)).characters)
        }
        #expect(text(4, 5025.67) == "1:23:45.67")
        #expect(text(3, 5025.67) == "1:23:45")
        #expect(text(2, 5025.67) == "1:23")
        // Under an hour the fields count from minutes; a clock keeps two.
        #expect(text(2, 65.23) == "1:05")
        #expect(text(3, 65.23) == "1:05.23")
        #expect(text(1, 65.23) == "1:05")
        // The output changes a minute at a time once seconds are left off.
        let watch = SystemFormatStyle.Stopwatch(startingAt: start, maxFieldCount: 2)
        #expect(watch.discreteInput(after: start.addingTimeInterval(3610)) == start.addingTimeInterval(3660))
    }

    @Test func offsetsUsePatternsOrUnits() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let pattern = SystemFormatStyle.DateOffset(to: start, allowedFields: [.minute, .second])
        #expect(String(pattern.format(start.addingTimeInterval(226)).characters) == "3:46")
        #expect(String(pattern.format(start.addingTimeInterval(-226)).characters) == "-3:46")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let units = SystemFormatStyle.DateOffset(to: start, allowedFields: [.day, .hour, .minute]).calendar(calendar)
        #expect(String(units.format(start.addingTimeInterval(2 * 86_400 + 3 * 3_600 + 60)).characters) == "2 days, 3 hours")
        let signed: SystemFormatStyle.DateOffset = .offset(to: start, allowedFields: [.hour, .minute, .second], sign: .always())
        #expect(String(signed.format(start.addingTimeInterval(3_661)).characters) == "+1:01:01")
    }

    @Test func referencesAreRelativeNearbyAndAbsoluteFarAway() {
        guard #available(macOS 15, iOS 18, *) else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let soon = SystemFormatStyle.DateReference(to: start.addingTimeInterval(7_300)).calendar(calendar)
        #expect(String(soon.format(start).characters) == "in 2 hours")
        let past = SystemFormatStyle.DateReference(to: start.addingTimeInterval(-3 * 86_400)).calendar(calendar)
        #expect(String(past.format(start).characters) == "3 days ago")
        // 2001-01-01 is a Monday; 2001-03-05 is too, more than a month on.
        let far = SystemFormatStyle.DateReference(to: start.addingTimeInterval(63 * 86_400)).calendar(calendar)
        #expect(String(far.format(start).characters) == "Monday, March 5")
        let otherYear: SystemFormatStyle.DateReference = .reference(to: start.addingTimeInterval(400 * 86_400))
        #expect(String(otherYear.calendar(calendar).format(start).characters) == "February 2002")
    }

    @Test func aTextKeepsALiveFormatCurrent() throws {
        guard #available(macOS 15, iOS 18, *) else { return }
        let now = Date()
        let text = Text(now, format: .timer(countingDownIn: now..<now.addingTimeInterval(600)))
        #expect(text.isLive)
        #expect(text.resolvedString.hasPrefix("9:") || text.resolvedString == "10:00", "\(text.resolvedString)")
        let plain = Text(start, format: SystemFormatStyle.Stopwatch(startingAt: start))
        #expect(plain.isLive)
        let encoded = try JSONEncoder().encode(SystemFormatStyle.Timer(countingUpIn: start..<start.addingTimeInterval(60)))
        let decoded = try JSONDecoder().decode(SystemFormatStyle.Timer.self, from: encoded)
        #expect(decoded == SystemFormatStyle.Timer(countingUpIn: start..<start.addingTimeInterval(60)))
    }
}
