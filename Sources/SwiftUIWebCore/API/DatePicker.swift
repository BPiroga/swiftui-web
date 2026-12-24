// DatePicker (Docs/elements/DatePicker.md): the macOS textual date field (two-digit component
// slots in a bezel, an optional mini stepper), the graphical calendar and clock; styles, the
// displayed components, ranges, and the time zone / calendar environment.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A control for selecting an absolute date.
public struct DatePicker<Label: View>: View {
    /// The components a date picker displays.
    public typealias Components = DatePickerComponents
    package let label: Label
    package let selection: Binding<Date>
    package let minimum: Date?
    package let maximum: Date?
    package let components: DatePickerComponents

    @Environment(\.datePickerStyle) private var style
    @Environment(\.labelsHidden) private var labelsHidden
    @Environment(\._formStyle) private var formStyle
    @Environment(\._inListRow) private var inListRow
    @Environment(\.platformProfile) private var platform

    /// The picker a style configuration describes.
    package init(_styleConfiguration configuration: DatePickerStyleConfiguration) where Label == DatePickerStyleConfiguration.Label {
        label = configuration.label
        selection = configuration.$selection
        minimum = configuration.minimumDate
        maximum = configuration.maximumDate
        components = configuration.displayedComponents
    }

    /// Creates a date picker with a custom label.
    public init(selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        minimum = nil
        maximum = nil
        components = displayedComponents
    }

    /// Creates a date picker that limits the selection to a range.
    public init(selection: Binding<Date>, in bounds: ClosedRange<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        minimum = bounds.lowerBound
        maximum = bounds.upperBound
        components = displayedComponents
    }

    public init(selection: Binding<Date>, in bounds: PartialRangeFrom<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        minimum = bounds.lowerBound
        maximum = nil
        components = displayedComponents
    }

    public init(selection: Binding<Date>, in bounds: PartialRangeThrough<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        minimum = nil
        maximum = bounds.upperBound
        components = displayedComponents
    }

    public var body: some View {
        if style._hasBody {
            // An app's style draws the picker from its configuration; a picker inside it draws
            // with the system style.
            style._bodyErased(DatePickerStyleConfiguration(label: .init(content: AnyView(label)), selection: selection,
                                                           minimumDate: minimum, maximumDate: maximum, displayedComponents: components))
                .environment(\.datePickerStyle, DefaultDatePickerStyle())
        } else {
            systemBody
        }
    }

    private var systemBody: some View {
        // Read the selection here so observation tracks the model it comes from.
        let date = selection.wrappedValue
        let binding = _DateBinding(selection, minimum: minimum, maximum: maximum)
        let content: AnyView
        if style._kind == .graphical {
            content = AnyView(_GraphicalDatePicker(date: date, binding: binding, components: components))
        } else if style._kind == .wheel, platform.isIOS {
            content = AnyView(_WheelDateHost(date: date, binding: binding, components: components))
        } else {
            // macOS's compact field opens the graphical picker in a popover on a press.
            content = AnyView(_DateFieldHost(date: date, binding: binding, components: components, stepper: style._kind != .field,
                                             opensPopover: style._kind == .compact && !platform.isIOS))
        }
        // A grouped form row (or any iOS list row) spans its width: the label leading, the field trailing.
        return _FormLabeledRow(label: labelsHidden ? nil : AnyView(_ControlLabel(label: label)), content: content,
                               mode: formStyle == .grouped || (platform.isIOS && inListRow) ? .groupedFull : .centered)
    }
}

extension DatePicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in bounds: ClosedRange<Date>,
                displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in bounds: ClosedRange<Date>,
                                   displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in bounds: PartialRangeFrom<Date>,
                displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in bounds: PartialRangeFrom<Date>,
                                   displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in bounds: PartialRangeThrough<Date>,
                displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in bounds: PartialRangeThrough<Date>,
                                   displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: bounds, displayedComponents: displayedComponents) { Text(title) }
    }
}

/// The components of a date that a date picker shows.
public struct DatePickerComponents: OptionSet, Sendable {
    public typealias Element = DatePickerComponents
    public typealias ArrayLiteralElement = DatePickerComponents
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// Displays hour and minute components based on the locale.
    public static let hourAndMinute = DatePickerComponents(rawValue: 1 << 0)
    /// Displays day, month, and year based on the locale.
    public static let date = DatePickerComponents(rawValue: 1 << 1)
}

/// The selection with its range, type-erased (a class so field reflection ignores it): reads,
/// and writes clamped into the range.
@MainActor
package final class _DateBinding {
    package let get: () -> Date
    private let write: (Date) -> Void
    package let minimum: Date?
    package let maximum: Date?

    /// A multiple-date picker's days, which its calendar toggles instead of setting a date.
    package let days: _DaySelection?

    package init(_ binding: Binding<Date>, minimum: Date?, maximum: Date?) {
        get = { binding.wrappedValue }
        write = { binding.wrappedValue = $0 }
        self.minimum = minimum
        self.maximum = maximum
        days = nil
    }

    /// A multiple-date picker's binding: its date is the day the calendar opens on.
    package init(days: _DaySelection, anchor: Date, minimum: Date?, maximum: Date?) {
        get = { anchor }
        write = { _ in }
        self.minimum = minimum
        self.maximum = maximum
        self.days = days
    }

    package func set(_ date: Date) {
        var date = date
        if let minimum, date < minimum { date = minimum }
        if let maximum, date > maximum { date = maximum }
        write(date)
    }
}

// MARK: - Styles

public enum _DatePickerStyleKind: Sendable { case automatic, compact, field, stepperField, graphical, wheel }

/// A specification for the appearance and interaction of a date picker.
@MainActor @preconcurrency
public protocol DatePickerStyle {
    /// The system style this is; an app's style draws its own body instead.
    var _kind: _DatePickerStyleKind { get }
    /// The view that represents the body of a date picker.
    associatedtype Body: View = Never
    /// The properties of a date picker.
    typealias Configuration = DatePickerStyleConfiguration
    /// Creates a view that represents the body of a date picker.
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
    /// Whether this is one of the system styles, which the picker draws itself.
    var _isSystemStyle: Bool { get }
}

extension DatePickerStyle {
    public var _kind: _DatePickerStyleKind { .automatic }
    public var _isSystemStyle: Bool { false }
    /// Whether the style gives a body of its own (an app's style).
    package var _hasBody: Bool { !_isSystemStyle && Body.self != Never.self }
    package func _bodyErased(_ configuration: Configuration) -> AnyView { AnyView(makeBody(configuration: configuration)) }
}

extension DatePickerStyle where Body == Never {
    public func makeBody(configuration: Configuration) -> Never { fatalError("A system date picker style draws through its kind.") }
}

/// The properties of a date picker, as a date picker style's `makeBody` is handed them.
public struct DatePickerStyleConfiguration {
    /// A type-erased label of a date picker.
    public struct Label: View {
        package let content: AnyView
        public var body: some View { content }
    }

    /// A description of the date picker.
    public let label: Label
    /// The date value being displayed and selected.
    @Binding public var selection: Date
    /// The oldest selectable date.
    public var minimumDate: Date?
    /// The most recent selectable date.
    public var maximumDate: Date?
    /// The date components that the user is able to view and edit.
    public var displayedComponents: DatePickerComponents

    package init(label: Label, selection: Binding<Date>, minimumDate: Date?, maximumDate: Date?, displayedComponents: DatePickerComponents) {
        self.label = label
        _selection = selection
        self.minimumDate = minimumDate
        self.maximumDate = maximumDate
        self.displayedComponents = displayedComponents
    }
}

/// The standard date picker a system style's body draws, in that style.
public struct _SystemDatePickerStyleBody: View {
    let configuration: DatePickerStyleConfiguration
    let style: any DatePickerStyle
    public var body: some View {
        DatePicker(_styleConfiguration: configuration).environment(\.datePickerStyle, style)
    }
}

/// The default style for date pickers (the textual field with a stepper on macOS).
public struct DefaultDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .automatic }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

/// A date picker style that displays the components in a compact, textual format.
public struct CompactDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .compact }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

/// A date picker style that displays the components in an editable field.
public struct FieldDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .field }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

/// A date picker style that displays the components in an editable field, with adjoining
/// stepper that can increment and decrement the selected component.
public struct StepperFieldDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .stepperField }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

/// A date picker style that displays an interactive calendar or clock.
public struct GraphicalDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .graphical }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

/// iOS: the spinning columns (`WheelDateNode`); the field with a stepper on macOS.
public struct WheelDatePickerStyle: DatePickerStyle {
    public init() {}
    public var _kind: _DatePickerStyleKind { .wheel }
    public var _isSystemStyle: Bool { true }
    public typealias Body = _SystemDatePickerStyleBody
    /// The standard date picker, drawn in this style.
    public func makeBody(configuration: DatePickerStyleConfiguration) -> Body { Body(configuration: configuration, style: self) }
}

extension DatePickerStyle where Self == DefaultDatePickerStyle {
    public static var automatic: DefaultDatePickerStyle { DefaultDatePickerStyle() }
}
extension DatePickerStyle where Self == CompactDatePickerStyle {
    public static var compact: CompactDatePickerStyle { CompactDatePickerStyle() }
}
extension DatePickerStyle where Self == FieldDatePickerStyle {
    public static var field: FieldDatePickerStyle { FieldDatePickerStyle() }
}
extension DatePickerStyle where Self == StepperFieldDatePickerStyle {
    public static var stepperField: StepperFieldDatePickerStyle { StepperFieldDatePickerStyle() }
}
extension DatePickerStyle where Self == GraphicalDatePickerStyle {
    public static var graphical: GraphicalDatePickerStyle { GraphicalDatePickerStyle() }
}
extension DatePickerStyle where Self == WheelDatePickerStyle {
    public static var wheel: WheelDatePickerStyle { WheelDatePickerStyle() }
}

package struct DatePickerStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: any DatePickerStyle = MainActor.assumeIsolated { DefaultDatePickerStyle() }
}

package struct TimeZoneKey: EnvironmentKey {
    package static let defaultValue = TimeZone.current
}

package struct CalendarKey: EnvironmentKey {
    package static let defaultValue = Calendar.current
}

package struct LocaleKey: EnvironmentKey {
    // Read each time: the host reports the browser's language once it has started.
    package static var defaultValue: Locale { .current }
}

extension EnvironmentValues {
    package var datePickerStyle: any DatePickerStyle {
        get { self[DatePickerStyleKey.self] }
        set { self[DatePickerStyleKey.self] = newValue }
    }

    /// The current time zone that views should use when handling dates.
    public var timeZone: TimeZone {
        get { self[TimeZoneKey.self] }
        set { self[TimeZoneKey.self] = newValue }
    }

    /// The current calendar that views should use when handling dates.
    public var calendar: Calendar {
        get { self[CalendarKey.self] }
        set { self[CalendarKey.self] = newValue }
    }

    /// The current locale that views should use (the dates and numbers they format follow it).
    public var locale: Locale {
        get { self[LocaleKey.self] }
        set { self[LocaleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for date pickers within this view.
    nonisolated public func datePickerStyle<S: DatePickerStyle>(_ style: S) -> some View {
        environment(\.datePickerStyle, style)
    }
}

// MARK: - Primitives

/// The textual field: the components in a bezel, with a mini stepper unless `stepper` is false
/// (`DateFieldNode`).
public struct _DateFieldHost: View {
    package let date: Date
    package let binding: _DateBinding
    package let components: DatePickerComponents
    package let stepper: Bool
    /// The compact style: a press opens the graphical picker in a popover instead of selecting a component.
    package let opensPopover: Bool

    package init(date: Date, binding: _DateBinding, components: DatePickerComponents, stepper: Bool, opensPopover: Bool = false) {
        self.date = date
        self.binding = binding
        self.components = components
        self.stepper = stepper
        self.opensPopover = opensPopover
    }

    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_DateFieldHost>) -> TypedNode<_DateFieldHost> {
        DateFieldNode(context)
    }
}

/// The graphical style: the month calendar for the date, the clock for the time (both side by
/// side when both components are shown).
package struct _GraphicalDatePicker {
    package let date: Date
    package let binding: _DateBinding
    package let components: DatePickerComponents
}

extension _GraphicalDatePicker: View {
    package var body: some View {
        HStack(spacing: PlatformMetrics.graphicalDateTimeSpacing) {
            if components.contains(.date) { _CalendarHost(date: date, binding: binding) }
            if components.contains(.hourAndMinute) { _ClockHost(date: date, binding: binding) }
        }
    }
}

/// The month calendar (`CalendarNode`).
public struct _CalendarHost: View {
    package let date: Date
    package let binding: _DateBinding
    package init(date: Date, binding: _DateBinding) {
        self.date = date
        self.binding = binding
    }
    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_CalendarHost>) -> TypedNode<_CalendarHost> {
        CalendarNode(context)
    }
}

/// iOS's wheel picker (`WheelDateNode`): the month, day and year columns, or the hour, minute
/// and period columns.
public struct _WheelDateHost: View {
    package let date: Date
    package let binding: _DateBinding
    package let components: DatePickerComponents
    package init(date: Date, binding: _DateBinding, components: DatePickerComponents) {
        self.date = date
        self.binding = binding
        self.components = components
    }
    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_WheelDateHost>) -> TypedNode<_WheelDateHost> {
        WheelDateNode(context)
    }
}

/// The analogue clock (`ClockNode`).
public struct _ClockHost: View {
    package let date: Date
    package let binding: _DateBinding
    package init(date: Date, binding: _DateBinding) {
        self.date = date
        self.binding = binding
    }
    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_ClockHost>) -> TypedNode<_ClockHost> {
        ClockNode(context)
    }
}
