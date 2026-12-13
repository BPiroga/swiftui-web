// EventKit's reminders, alarms, attendees and recurrence days. They are values an app fills and
// hands to the store; the page's store reaches no calendars (EventKit.swift), so saving one throws
// as it does for an app without access, and the queries match nothing.
@_exported import WebFoundation
#if os(WASI)
import WebCoreData   // NSPredicate, which Apple's Foundation declares
#endif

/// The entity types a calendar holds, as a set.
public struct EKEntityMask: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let event = EKEntityMask(rawValue: 1 << 0)
    public static let reminder = EKEntityMask(rawValue: 1 << 1)
}

/// The availabilities a calendar's events may have, as a set.
public struct EKCalendarEventAvailabilityMask: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let busy = EKCalendarEventAvailabilityMask(rawValue: 1 << 0)
    public static let free = EKCalendarEventAvailabilityMask(rawValue: 1 << 1)
    public static let tentative = EKCalendarEventAvailabilityMask(rawValue: 1 << 2)
    public static let unavailable = EKCalendarEventAvailabilityMask(rawValue: 1 << 3)
}

/// Whether the person may be booked during an event.
public enum EKEventAvailability: Int, Sendable {
    case notSupported = -1
    case busy = 0, free, tentative, unavailable
}

/// Whether an event is happening.
public enum EKEventStatus: Int, Sendable {
    case none = 0, confirmed, tentative, canceled
}

/// The days of the week, numbered as Calendar numbers them (Sunday is 1).
public enum EKWeekday: Int, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
}

/// A day of the week a recurrence falls on, and which week of the period when it matters
/// (the second Tuesday is `.tuesday` in week 2; the last Friday is week -1).
public final class EKRecurrenceDayOfWeek: NSObject, @unchecked Sendable {
    public let dayOfTheWeek: EKWeekday
    /// The week of the month or year; 0 for every week.
    public let weekNumber: Int
    public init(dayOfTheWeek: EKWeekday, weekNumber: Int) {
        self.dayOfTheWeek = dayOfTheWeek
        self.weekNumber = weekNumber
        super.init()
    }
    public convenience init(_ dayOfTheWeek: EKWeekday) { self.init(dayOfTheWeek: dayOfTheWeek, weekNumber: 0) }
    public convenience init(_ dayOfTheWeek: EKWeekday, weekNumber: Int) { self.init(dayOfTheWeek: dayOfTheWeek, weekNumber: weekNumber) }
    public class func dayOfWeek(_ dayOfTheWeek: EKWeekday) -> EKRecurrenceDayOfWeek { EKRecurrenceDayOfWeek(dayOfTheWeek: dayOfTheWeek, weekNumber: 0) }
    public class func dayOfWeek(_ dayOfTheWeek: EKWeekday, weekNumber: Int) -> EKRecurrenceDayOfWeek { EKRecurrenceDayOfWeek(dayOfTheWeek: dayOfTheWeek, weekNumber: weekNumber) }
    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? EKRecurrenceDayOfWeek else { return false }
        return other.dayOfTheWeek == dayOfTheWeek && other.weekNumber == weekNumber
    }
    public override var hash: Int { dayOfTheWeek.rawValue &* 100 &+ weekNumber }
}

/// When an alarm fires for a place: on arriving or on leaving.
public enum EKAlarmProximity: Int, Sendable {
    case none = 0, enter, leave
}

/// What an alarm does when it fires.
public enum EKAlarmType: Int, Sendable {
    case display = 0, audio, procedure, email
}

/// A reminder of an item: at a date, at an offset from its start, or on reaching or leaving a place.
public final class EKAlarm: NSObject, @unchecked Sendable {
    /// The date the alarm fires; setting it clears the offset.
    public var absoluteDate: Date? { didSet { if absoluteDate != nil { offset = 0 } } }
    private var offset: TimeInterval = 0
    /// Seconds from the item's start the alarm fires at (negative before it); setting it makes the
    /// alarm relative, so an absolute alarm drops its date.
    public var relativeOffset: TimeInterval {
        get { offset }
        set { offset = newValue; absoluteDate = nil }
    }
    /// The place a proximity alarm watches.
    public var structuredLocation: EKStructuredLocation?
    public var proximity: EKAlarmProximity = .none
    public var type: EKAlarmType { emailAddress != nil ? .email : soundName != nil ? .audio : .display }
    public var emailAddress: String?
    public var soundName: String?
    public init(absoluteDate date: Date) {
        absoluteDate = date
        super.init()
    }
    public init(relativeOffset seconds: TimeInterval) {
        offset = seconds
        super.init()
    }
    public convenience override init() { self.init(relativeOffset: 0) }
}

/// The role a participant has in an event.
public enum EKParticipantRole: Int, Sendable {
    case unknown = 0, required, optional, chair, nonParticipant
}

/// Whether a participant is coming.
public enum EKParticipantStatus: Int, Sendable {
    case unknown = 0, pending, accepted, declined, tentative, delegated, completed, inProcess
}

/// What a participant is.
public enum EKParticipantType: Int, Sendable {
    case unknown = 0, person, room, resource, group
}

/// Someone invited to an event, as the calendar server reports them. The store makes these; an
/// app reads them.
public final class EKParticipant: NSObject, @unchecked Sendable {
    public let url: URL
    public let name: String?
    public let participantStatus: EKParticipantStatus
    public let participantRole: EKParticipantRole
    public let participantType: EKParticipantType
    public let isCurrentUser: Bool
    /// A query that finds the participant among the person's contacts: one that matches nothing here.
    public var contactPredicate: NSPredicate { NSPredicate(value: false) }
    init(url: URL, name: String?, status: EKParticipantStatus = .unknown, role: EKParticipantRole = .unknown,
         type: EKParticipantType = .person, isCurrentUser: Bool = false) {
        self.url = url
        self.name = name
        participantStatus = status
        participantRole = role
        participantType = type
        self.isCurrentUser = isCurrentUser
        super.init()
    }
}

/// How urgent a reminder is: 0 for none, 1 to 4 high, 5 medium, 6 to 9 low.
public enum EKReminderPriority: UInt, Sendable {
    case none = 0
    case high = 1
    case medium = 5
    case low = 9
}

/// A to-do in a reminders list.
public final class EKReminder: EKCalendarItem, @unchecked Sendable {
    /// When the reminder starts and falls due, as calendar components (a date, or a date and time).
    public var startDateComponents: DateComponents?
    public var dueDateComponents: DateComponents?
    /// Whether it is done; marking it done sets the completion date to now, and undone clears it.
    public var isCompleted: Bool {
        get { completionDate != nil }
        set { completionDate = newValue ? (completionDate ?? Date()) : nil }
    }
    /// When it was done.
    public var completionDate: Date?
    /// How urgent it is, 0 to 9 (see `EKReminderPriority`).
    public var priority: Int = 0
    /// A new reminder for `eventStore`, in no list until one is set.
    public init(eventStore: EKEventStore) { super.init() }
}
