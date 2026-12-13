// MultiDatePicker: a month calendar whose days toggle in and out of a set of date components
// (year, month and day in the environment's time zone, as iOS gives them). Chevrons move
// between months; days outside the picker's bounds are dimmed and can't be chosen.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A control for picking multiple dates.
public struct MultiDatePicker<Label: View>: View {
    @Binding private var selection: Set<DateComponents>
    nonisolated(unsafe) private let label: Label
    private let lower: Date?
    /// The first moment past the bounds (exclusive).
    private let upper: Date?
    @State private var monthOffset = 0
    @Environment(\._gregorian) private var calendar

    nonisolated private init(selection: Binding<Set<DateComponents>>, lower: Date?, upper: Date?, label: Label) {
        _selection = selection
        self.lower = lower
        self.upper = upper
        self.label = label
    }

    /// Creates a picker that chooses any dates.
    nonisolated public init(selection: Binding<Set<DateComponents>>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: nil, upper: nil, label: label())
    }

    /// Creates a picker that chooses dates in a range.
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: Range<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: bounds.lowerBound, upper: bounds.upperBound, label: label())
    }

    /// Creates a picker that chooses dates on or after a date.
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: bounds.lowerBound, upper: nil, label: label())
    }

    /// Creates a picker that chooses dates before a date.
    nonisolated public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: nil, upper: bounds.upperBound, label: label())
    }

    public var body: some View {
        let month = shownMonth
        let title = _DateMath.monthNames[month.month - 1]
        VStack(spacing: 8) {
            HStack {
                Text("\(title) \(String(month.year))").font(.headline)
                Spacer()
                Button { monthOffset -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(Text("Previous Month"))
                    .buttonStyle(.borderless)
                Button { monthOffset += 1 } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(Text("Next Month"))
                    .buttonStyle(.borderless)
            }
            HStack(spacing: 0) {
                ForEach(_DateMath.weekdayAbbreviations, id: \.self) { name in
                    Text(name.uppercased()).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(Self.weeks(year: month.year, month: month.month, calendar: calendar)) { week in
                HStack(spacing: 0) {
                    ForEach(week.days) { cell in
                        dayView(cell, monthTitle: title, year: month.year, month: month.month)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func dayView(_ cell: _MultiDateCell, monthTitle: String, year: Int, month: Int) -> some View {
        if cell.day > 0 {
            let chosen = isSelected(year: year, month: month, day: cell.day)
            let allowed = isAllowed(year: year, month: month, day: cell.day)
            Button { toggle(year: year, month: month, day: cell.day) } label: {
                Text("\(cell.day)")
                    .font(.body.weight(chosen ? .semibold : .regular))
                    .foregroundStyle(chosen ? Color.white : (allowed ? Color.primary : Color.secondary))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(chosen ? Color.accentColor : Color.clear))
            }
            .accessibilityLabel(Text("\(monthTitle) \(cell.day)"))
            .accessibilityAddTraits(chosen ? .isSelected : [])
            .buttonStyle(.plain)
            .disabled(!allowed)
            .frame(maxWidth: .infinity)
        } else {
            Color.clear.frame(height: 32).frame(maxWidth: .infinity)
        }
    }

    /// The month shown: today's (kept inside the bounds), moved by the chevrons.
    private var shownMonth: (year: Int, month: Int) {
        var anchor = Date()
        if let upper, anchor >= upper { anchor = upper.addingTimeInterval(-1) }
        if let lower, anchor < lower { anchor = lower }
        let moved = _DateMath.adding(.month, monthOffset, to: anchor, calendar: calendar)
        let parts = _DateMath.parts(of: moved, calendar: calendar)
        return (parts.year, parts.month)
    }

    private func isSelected(year: Int, month: Int, day: Int) -> Bool {
        selection.contains { $0.year == year && $0.month == month && $0.day == day }
    }

    private func isAllowed(year: Int, month: Int, day: Int) -> Bool {
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return false }
        let end = _DateMath.adding(.day, 1, to: start, calendar: calendar)
        if let lower, end <= lower { return false }
        if let upper, start >= upper { return false }
        return true
    }

    private func toggle(year: Int, month: Int, day: Int) {
        let matching = selection.filter { $0.year == year && $0.month == month && $0.day == day }
        if matching.isEmpty {
            var components = DateComponents(calendar: calendar, year: year, month: month, day: day)
            if let start = calendar.date(from: components) { components.era = calendar.component(.era, from: start) }
            selection.insert(components)
        } else {
            selection.subtract(matching)
        }
    }

    /// The month's weeks, Sunday first, with blanks (day 0) before the first day and after the last.
    private static func weeks(year: Int, month: Int, calendar: Calendar) -> [_MultiDateWeek] {
        let grid = _DateMath.grid(year: year, month: month, calendar: calendar)
        var weeks: [_MultiDateWeek] = []
        var index = 0
        for row in grid {
            var days: [_MultiDateCell] = []
            for cell in row {
                days.append(_MultiDateCell(id: index, day: cell.inMonth ? cell.day : 0))
                index += 1
            }
            // A last row of only the next month's days is left out.
            if days.contains(where: { $0.day > 0 }) { weeks.append(_MultiDateWeek(id: weeks.count, days: days)) }
        }
        return weeks
    }
}

struct _MultiDateCell: Identifiable {
    let id: Int
    let day: Int
}

struct _MultiDateWeek: Identifiable {
    let id: Int
    let days: [_MultiDateCell]
}

extension MultiDatePicker where Label == Text {
    /// Creates a picker titled by a localized string key that chooses any dates.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>) {
        self.init(selection: selection) { Text(titleKey) }
    }

    /// Creates a picker titled by a localized string key that chooses dates in a range.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    /// Creates a picker titled by a localized string key that chooses dates on or after a date.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    /// Creates a picker titled by a localized string key that chooses dates before a date.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    /// Creates a picker titled by a string that chooses any dates.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>) {
        self.init(selection: selection) { Text(title) }
    }

    /// Creates a picker titled by a string that chooses dates in a range.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }

    /// Creates a picker titled by a string that chooses dates on or after a date.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }

    /// Creates a picker titled by a string that chooses dates before a date.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }
}
