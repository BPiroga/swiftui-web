// MultiDatePicker: a month calendar whose days toggle in and out of a set of date components
// (year, month and day in the environment's time zone, as iOS gives them). The arrows move
// between months; days outside the picker's bounds are dimmed and can't be chosen.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A control for picking multiple dates.
///
/// It draws the graphical date picker's month calendar (`CalendarNode`), whose days toggle in
/// and out of the selection instead of replacing it, rather than a calendar of its own.
public struct MultiDatePicker<Label: View>: View {
    @Binding private var selection: Set<DateComponents>
    nonisolated(unsafe) private let label: Label
    private let lower: Date?
    /// The first moment past the bounds (exclusive).
    private let upper: Date?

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
        _CalendarHost(date: anchor, binding: _DateBinding(days: _DaySelection($selection), anchor: anchor, minimum: lower, maximum: maximum))
    }

    /// The last moment inside the bounds.
    private var maximum: Date? { upper?.addingTimeInterval(-1) }

    /// The day the calendar opens on: today, kept inside the bounds.
    private var anchor: Date {
        var anchor = Date()
        if let maximum, anchor > maximum { anchor = maximum }
        if let lower, anchor < lower { anchor = lower }
        return anchor
    }
}

/// The days a `MultiDatePicker` has chosen, which its calendar toggles.
package final class _DaySelection {
    private let selection: Binding<Set<DateComponents>>

    package init(_ selection: Binding<Set<DateComponents>>) { self.selection = selection }

    package var count: Int { selection.wrappedValue.count }

    package func contains(year: Int, month: Int, day: Int) -> Bool {
        selection.wrappedValue.contains { $0.year == year && $0.month == month && $0.day == day }
    }

    /// Adds the day (with its calendar and era, as iOS does), or removes it when it's chosen.
    package func toggle(year: Int, month: Int, day: Int, calendar: Calendar) {
        var chosen = selection.wrappedValue
        let before = chosen.count
        for components in chosen where components.year == year && components.month == month && components.day == day {
            chosen.remove(components)
        }
        if chosen.count == before {
            var components = DateComponents(calendar: calendar, year: year, month: month, day: day)
            if let start = calendar.date(from: components) { components.era = calendar.component(.era, from: start) }
            chosen.insert(components)
        }
        selection.wrappedValue = chosen
    }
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
