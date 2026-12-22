// EventKit on the web: a page cannot reach the person's calendars, so the event store answers
// every access request as a person who declined it would (not granted, no error) and reports the
// access as denied. The entity types are values an app fills and hands to the store, so the code
// that writes an event compiles and runs; saving without access throws, as it does on a device.
// Apple's frameworks re-export Foundation: a file importing only this module names Date.
@_exported import WebFoundation
#if os(WASI)
import WebCoreData   // NSPredicate, which Apple's Foundation declares
#endif
#if canImport(CoreGraphics) && !os(WASI)
import CoreGraphics
#else
import WebGraphics   // CGColor, a calendar's colour
#endif
import CoreLocation  // CLLocation, a structured location's place

extension Notification.Name {
    /// Posted when the store's calendars or events change. A page's store holds none, so it is
    /// never posted; an app observes it to refresh.
    public static let EKEventStoreChanged = Notification.Name("EKEventStoreChangedNotification")
}

/// The base of EventKit's stored objects: whether one has unsaved changes, and putting it back to
/// what the store holds. A page's store holds nothing, so every object is new and unsaved: it has
/// changes until the app saves it (which a page's store refuses), and resetting or rolling it back
/// leaves its values as they are, since there is no saved state to return to.
open class EKObject: NSObject, @unchecked Sendable {
    public override init() { super.init() }
    /// Whether the object holds changes the store has not saved: always, as nothing is saved here.
    open var hasChanges: Bool { true }
    /// Whether the object has never been saved: always, as the store saves nothing.
    open var isNew: Bool { true }
    /// Puts the object back to its saved state; with none saved, its values stay.
    open func reset() {}
    /// Rolls the object back to its values when it was fetched; one made by the app keeps them.
    open func rollback() {}
    /// Merges the store's latest values into the object; false, as the store does not hold it.
    open func refresh() -> Bool { false }
}

/// The kinds of entity an event store holds.
public enum EKEntityType: UInt, Sendable {
    case event = 0
    case reminder = 1
}

/// Whether the app may reach the store's entities of a type.
public enum EKAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case restricted = 1
    case denied = 2
    case fullAccess = 3
    case writeOnly = 4
    @available(*, deprecated, renamed: "fullAccess")
    public static var authorized: EKAuthorizationStatus { .fullAccess }
}

/// Which occurrences of a recurring event a change applies to.
public enum EKSpan: Int, Sendable {
    case thisEvent = 0
    case futureEvents = 1
}

/// The completion an access request calls: whether access was granted, and an error.
public typealias EKEventStoreRequestAccessCompletionHandler = @Sendable (Bool, (any Error)?) -> Void

/// The errors an event store throws.
public struct EKError: Error, Sendable, Equatable {
    public enum Code: Int, Sendable {
        case eventNotMutable = 0
        case noCalendar = 1
        case noStartDate = 2
        case noEndDate = 3
        case datesInverted = 4
        case internalFailure = 5
        case calendarReadOnly = 6
        case durationGreaterThanRecurrence = 7
        case alarmGreaterThanRecurrence = 8
        case startDateTooFarInFuture = 9
        case startDateCollidesWithOtherOccurrence = 10
        case objectBelongsToDifferentStore = 11
        case invitesCannotBeMoved = 12
        case invalidSpan = 13
        case calendarHasNoSource = 14
        case calendarSourceCannotBeModified = 15
        case calendarIsImmutable = 16
        case sourceDoesNotAllowCalendarAddDelete = 17
        case recurringReminderRequiresDueDate = 18
        case structuredLocationsNotSupported = 19
        case reminderLocationsNotSupported = 20
        case alarmProximityNotSupported = 21
        case calendarDoesNotAllowEvents = 22
        case calendarDoesNotAllowReminders = 23
        case sourceDoesNotAllowReminders = 24
        case sourceDoesNotAllowEvents = 25
        case priorityIsInvalid = 26
        case invalidEntityType = 27
        case procedureAlarmsNotMutable = 28
        case eventStoreNotAuthorized = 29
        case osNotSupported = 30
        case invalidInviteReplyCalendar = 31
        case notificationsCollectionFlagNotSet = 32
        case sourceMismatch = 33
        case notificationCollectionMismatch = 34
        case notificationSavedWithoutCollection = 35
        case reminderAlarmContainsEmailOrUrl = 36
    }
    public let code: Code
    public init(_ code: Code) { self.code = code }
    public static var eventStoreNotAuthorized: Code { .eventStoreNotAuthorized }
    public static var noCalendar: Code { .noCalendar }
    public static var noStartDate: Code { .noStartDate }
    public static var noEndDate: Code { .noEndDate }
    public static var datesInverted: Code { .datesInverted }
    public static var calendarReadOnly: Code { .calendarReadOnly }
    public static var invalidSpan: Code { .invalidSpan }
    public static var errorDomain: String { "EKErrorDomain" }
}

/// The kinds of account a calendar lives in.
public enum EKSourceType: Int, Sendable {
    case local = 0, exchange, calDAV, mobileMe, subscribed, birthdays
}

/// The kinds of calendar.
public enum EKCalendarType: Int, Sendable {
    case local = 0, calDAV, exchange, subscription, birthday
}

/// An account that holds calendars (iCloud, Exchange, the device). A page reaches none, so the
/// store lists no sources; an app reads the source of a calendar it was given.
public final class EKSource: @unchecked Sendable {
    public let sourceIdentifier: String
    public let title: String
    public let sourceType: EKSourceType
    public var isDelegate: Bool { false }
    init(title: String, sourceType: EKSourceType) {
        self.title = title
        self.sourceType = sourceType
        sourceIdentifier = UUID().uuidString
    }
    /// The source's calendars of a type: none a page can reach.
    public func calendars(for entityType: EKEntityType) -> Set<EKCalendar> { [] }
}

/// A calendar: a named collection of events.
public final class EKCalendar: @unchecked Sendable, Hashable {
    public var title: String
    public let calendarIdentifier: String
    /// The entity types the calendar holds, as a set: events, reminders or both.
    public var allowedEntityTypes: EKEntityMask { allowedEntityType == .event ? .event : .reminder }
    /// The availabilities the calendar's events may have.
    public var supportedEventAvailabilities: EKCalendarEventAvailabilityMask { [.busy, .free] }
    let allowedEntityType: EKEntityType
    /// The account the calendar lives in; a new calendar needs one before it can be saved.
    public var source: EKSource!
    /// The colour the calendar's events are drawn in.
    public var cgColor: CGColor!
    public var type: EKCalendarType { .local }
    public var allowsContentModifications: Bool { false }
    public var isSubscribed: Bool { false }
    public var isImmutable: Bool { false }

    init(title: String, entityType: EKEntityType = .event) {
        self.title = title
        allowedEntityType = entityType
        calendarIdentifier = UUID().uuidString
    }

    /// A new calendar for entities of a type in `eventStore`, in no source until one is set.
    public convenience init(for entityType: EKEntityType, eventStore: EKEventStore) {
        self.init(title: "", entityType: entityType)
    }

    public static func == (lhs: EKCalendar, rhs: EKCalendar) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// How often a recurring event repeats.
public enum EKRecurrenceFrequency: Int, Sendable {
    case daily = 0, weekly, monthly, yearly
}

/// When a recurrence stops: after a date or a number of occurrences.
public final class EKRecurrenceEnd: NSObject, @unchecked Sendable {
    public let endDate: Date?
    public let occurrenceCount: Int
    private init(endDate: Date?, occurrenceCount: Int) {
        self.endDate = endDate
        self.occurrenceCount = occurrenceCount
        super.init()
    }
    public convenience init(end endDate: Date) { self.init(endDate: endDate, occurrenceCount: 0) }
    public convenience init(occurrenceCount: Int) { self.init(endDate: nil, occurrenceCount: occurrenceCount) }
}

/// A rule an event repeats by: every `interval` days, weeks, months or years, until its end.
public final class EKRecurrenceRule: EKObject, @unchecked Sendable {
    public let frequency: EKRecurrenceFrequency
    public let interval: Int
    public var recurrenceEnd: EKRecurrenceEnd?
    public var calendarIdentifier: String { "gregorian" }
    /// The first day of the week the rule counts weeks from (1 is Sunday); 0 for the default.
    public var firstDayOfTheWeek: Int { 0 }
    /// The days of the week the rule repeats on, for a weekly, monthly or yearly rule.
    public let daysOfTheWeek: [EKRecurrenceDayOfWeek]?
    /// The days of the month (1 to 31, or -1 to -31 from the end) a monthly rule repeats on.
    public let daysOfTheMonth: [NSNumber]?
    /// The days of the year (1 to 366, or negative from the end) a yearly rule repeats on.
    public let daysOfTheYear: [NSNumber]?
    /// The weeks of the year (1 to 53, or negative from the end) a yearly rule repeats in.
    public let weeksOfTheYear: [NSNumber]?
    /// The months of the year (1 to 12) a yearly rule repeats in.
    public let monthsOfTheYear: [NSNumber]?
    /// Which of the matching days in each period the rule keeps (1 the first, -1 the last).
    public let setPositions: [NSNumber]?

    public convenience init(recurrenceWith type: EKRecurrenceFrequency, interval: Int, end: EKRecurrenceEnd?) {
        self.init(recurrenceWith: type, interval: interval, daysOfTheWeek: nil, daysOfTheMonth: nil, monthsOfTheYear: nil,
                  weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: end)
    }

    public init(recurrenceWith type: EKRecurrenceFrequency, interval: Int, daysOfTheWeek: [EKRecurrenceDayOfWeek]?,
                daysOfTheMonth: [NSNumber]?, monthsOfTheYear: [NSNumber]?, weeksOfTheYear: [NSNumber]?,
                daysOfTheYear: [NSNumber]?, setPositions: [NSNumber]?, end: EKRecurrenceEnd?) {
        frequency = type
        self.interval = max(interval, 1)
        recurrenceEnd = end
        self.daysOfTheWeek = daysOfTheWeek
        self.daysOfTheMonth = daysOfTheMonth
        self.monthsOfTheYear = monthsOfTheYear
        self.weeksOfTheYear = weeksOfTheYear
        self.daysOfTheYear = daysOfTheYear
        self.setPositions = setPositions
        super.init()
    }
}

/// A place an event is at: a title, and a point on the map with a radius around it when known.
public final class EKStructuredLocation: EKObject, @unchecked Sendable {
    public var title: String?
    public var geoLocation: CLLocation?
    /// The radius around the point, in metres; 0 for the system's default.
    public var radius: Double = 0
    public init(title: String) {
        self.title = title
        super.init()
    }
}

/// The base of events and reminders: what they have in common. An EKObject, so an NSObject, as
/// EventKit's objects are (Then's `then` reaches an event through NSObject).
open class EKCalendarItem: EKObject, @unchecked Sendable {
    public var calendar: EKCalendar!
    public var title: String! = ""
    public var location: String?
    public var notes: String?
    public var url: URL?
    public var calendarItemIdentifier: String { identifier }
    public var hasNotes: Bool { notes?.isEmpty == false }
    /// The rules the item repeats by: none until the app adds one.
    public var recurrenceRules: [EKRecurrenceRule]?
    public var hasRecurrenceRules: Bool { recurrenceRules?.isEmpty == false }
    public func addRecurrenceRule(_ rule: EKRecurrenceRule) { recurrenceRules = (recurrenceRules ?? []) + [rule] }
    public func removeRecurrenceRule(_ rule: EKRecurrenceRule) { recurrenceRules?.removeAll { $0 === rule } }
    /// The alarms that remind the person of the item.
    public var alarms: [EKAlarm]?
    public var hasAlarms: Bool { alarms?.isEmpty == false }
    public func addAlarm(_ alarm: EKAlarm) { alarms = (alarms ?? []) + [alarm] }
    public func removeAlarm(_ alarm: EKAlarm) { alarms?.removeAll { $0 === alarm } }
    /// The people invited, read from the calendar server: none for an item the app made.
    public internal(set) var attendees: [EKParticipant]?
    public var hasAttendees: Bool { attendees?.isEmpty == false }
    /// When the item was made and last changed in the store: nil until it is saved.
    public internal(set) var creationDate: Date?
    public internal(set) var lastModifiedDate: Date?
    /// The item's time zone; nil for a floating item.
    public var timeZone: TimeZone?
    /// The identifier the calendar's server gives the item.
    public var calendarItemExternalIdentifier: String! { identifier }
    let identifier = UUID().uuidString
    override init() { super.init() }
}

/// An event in a calendar.
public final class EKEvent: EKCalendarItem, @unchecked Sendable {
    public var startDate: Date!
    public var endDate: Date!
    public var isAllDay = false
    public var eventIdentifier: String! { identifier }
    /// Whether the person may be booked during the event.
    public var availability: EKEventAvailability = .notSupported
    /// Whether the event is confirmed, tentative or cancelled.
    public internal(set) var status: EKEventStatus = .none
    /// The person who organised the event: nil for one the app made.
    public internal(set) var organizer: EKParticipant?
    /// Whether this occurrence of a recurring event was changed apart from the rest.
    public var isDetached: Bool { false }
    /// The start of this occurrence of a recurring event, as the series first had it.
    public var occurrenceDate: Date! { startDate }
    /// The contact a birthday event is for: none, as a page reaches no contacts.
    public var birthdayContactIdentifier: String? { nil }
    /// Orders two events by start date, as a sort comparator does.
    public func compareStartDate(with other: EKEvent) -> ComparisonResult {
        let lhs = startDate ?? .distantPast, rhs = other.startDate ?? .distantPast
        return lhs < rhs ? .orderedAscending : lhs > rhs ? .orderedDescending : .orderedSame
    }
    /// Where the event is, with a point on the map when the app gives one.
    public var structuredLocation: EKStructuredLocation?

    /// A new event for `eventStore`, in no calendar until one is set.
    public init(eventStore: EKEventStore) { super.init() }
}

/// The store of the person's calendars, which a page cannot reach.
open class EKEventStore: @unchecked Sendable {
    public init() {}

    /// The access the app has: denied, the answer the requests give.
    open class func authorizationStatus(for entityType: EKEntityType) -> EKAuthorizationStatus { .denied }

    /// Asks for access to read and write events: not granted.
    open func requestFullAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) { completion(false, nil) }
    /// Asks for access to add events: not granted.
    open func requestWriteOnlyAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) { completion(false, nil) }
    /// Asks for access to reminders: not granted.
    open func requestFullAccessToReminders(completion: @escaping EKEventStoreRequestAccessCompletionHandler) { completion(false, nil) }
    /// Asks for access to the entities of a type: not granted.
    open func requestAccess(to entityType: EKEntityType, completion: @escaping EKEventStoreRequestAccessCompletionHandler) { completion(false, nil) }

    open func requestFullAccessToEvents() async throws -> Bool { false }
    open func requestWriteOnlyAccessToEvents() async throws -> Bool { false }
    open func requestFullAccessToReminders() async throws -> Bool { false }
    open func requestAccess(to entityType: EKEntityType) async throws -> Bool { false }

    /// The calendar new events go to: none without access.
    open var defaultCalendarForNewEvents: EKCalendar? { nil }
    /// The calendars holding entities of a type: none without access.
    open func calendars(for entityType: EKEntityType) -> [EKCalendar] { [] }
    /// The calendar with this identifier: none without access.
    open func calendar(withIdentifier identifier: String) -> EKCalendar? { nil }
    /// The accounts holding calendars: none a page can reach.
    open var sources: [EKSource] { [] }
    /// The source with this identifier: none.
    open func source(withIdentifier identifier: String) -> EKSource? { nil }

    /// Saves a calendar: without access it throws, as the store does on a device.
    open func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }
    /// Removes a calendar: without access it throws.
    open func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }

    /// Saves an event: without access it throws, as the store does on a device.
    open func save(_ event: EKEvent, span: EKSpan) throws { throw EKError(.eventStoreNotAuthorized) }
    open func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }
    /// Removes an event: without access it throws.
    open func remove(_ event: EKEvent, span: EKSpan) throws { throw EKError(.eventStoreNotAuthorized) }
    open func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }
    /// Writes pending changes: there are none.
    open func commit() throws {}

    /// The event with this identifier: none without access.
    open func event(withIdentifier identifier: String) -> EKEvent? { nil }

    /// A query for the events between two dates in some calendars (all of them when nil). The
    /// store holds none without access, so the query matches nothing.
    open func predicateForEvents(withStart startDate: Date, end endDate: Date, calendars: [EKCalendar]?) -> NSPredicate {
        NSPredicate(value: false)
    }
    /// The events a query matches: none without access, as a device answers a denied app.
    open func events(matching predicate: NSPredicate) -> [EKEvent] { [] }
    /// Calls `block` for each event a query matches: never without access.
    open func enumerateEvents(matching predicate: NSPredicate, using block: (EKEvent, UnsafeMutablePointer<ObjCBool>) -> Void) {}

    // MARK: Reminders

    /// The calendar new reminders go to: none without access.
    open func defaultCalendarForNewReminders() -> EKCalendar? { nil }
    /// Saves a reminder: without access it throws, as the store does on a device.
    open func save(_ reminder: EKReminder, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }
    /// Removes a reminder: without access it throws.
    open func remove(_ reminder: EKReminder, commit: Bool) throws { throw EKError(.eventStoreNotAuthorized) }
    /// A query for the reminders in some calendars (all of them when nil): it matches nothing here.
    open func predicateForReminders(in calendars: [EKCalendar]?) -> NSPredicate { NSPredicate(value: false) }
    /// A query for the reminders not yet done that fall due between two dates (either end open when nil).
    open func predicateForIncompleteReminders(withDueDateStarting startDate: Date?, ending endDate: Date?,
                                              calendars: [EKCalendar]?) -> NSPredicate { NSPredicate(value: false) }
    /// A query for the reminders done between two dates (either end open when nil).
    open func predicateForCompletedReminders(withCompletionDateStarting startDate: Date?, ending endDate: Date?,
                                             calendars: [EKCalendar]?) -> NSPredicate { NSPredicate(value: false) }
    /// Fetches the reminders a query matches and calls `completion` with them: none without access.
    /// Returns a token `cancelFetchRequest(_:)` takes.
    @discardableResult
    open func fetchReminders(matching predicate: NSPredicate, completion: @escaping ([EKReminder]?) -> Void) -> Any {
        completion([])
        return UUID().uuidString
    }
    /// Cancels a reminder fetch: the fetch here is already over.
    open func cancelFetchRequest(_ fetchIdentifier: Any) {}

    // MARK: Items and the store

    /// The event or reminder with this identifier: none without access.
    open func calendarItem(withIdentifier identifier: String) -> EKCalendarItem? { nil }
    /// The events and reminders with this server identifier: none without access.
    open func calendarItems(withExternalIdentifier externalIdentifier: String) -> [EKCalendarItem] { [] }
    /// The identifier of the store: one per page.
    open var eventStoreIdentifier: String { EKEventStore._identifier }
    private static let _identifier = UUID().uuidString
    /// The accounts another person shares calendars from: none a page can reach.
    open var delegateSources: [EKSource] { [] }
    /// A store limited to some sources: as empty as any other here.
    public convenience init(sources: [EKSource]) { self.init() }
    /// Drops unsaved changes and reloads: there are none.
    open func reset() {}
    /// Asks the accounts to sync: there are none.
    open func refreshSourcesIfNecessary() {}
}
