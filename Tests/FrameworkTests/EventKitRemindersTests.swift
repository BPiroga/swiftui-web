// EventKit's reminders, alarms and recurrence days: values an app fills, which the page's store
// refuses to save and its queries never match, as a device answers an app without access.
import Testing
import EventKit
import WebFoundation

@Suite struct EventKitRemindersTests {
    @Test func reminderTracksCompletionAndPriority() {
        let store = EKEventStore()
        let reminder = EKReminder(eventStore: store)
        reminder.title = "Buy milk"
        reminder.dueDateComponents = DateComponents(year: 2026, month: 12, day: 24)
        reminder.priority = Int(EKReminderPriority.high.rawValue)
        #expect(!reminder.isCompleted && reminder.completionDate == nil)
        reminder.isCompleted = true
        #expect(reminder.isCompleted && reminder.completionDate != nil)
        reminder.isCompleted = false
        #expect(reminder.completionDate == nil)
        #expect(reminder.dueDateComponents?.day == 24 && reminder.priority == 1)
        #expect(throws: EKError.self) { try store.save(reminder, commit: true) }
        #expect(throws: EKError.self) { try store.remove(reminder, commit: true) }
        #expect(store.defaultCalendarForNewReminders() == nil)
    }

    @Test func reminderQueriesFindNothing() {
        let store = EKEventStore()
        var answers: [[EKReminder]?] = []
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: Date(), calendars: nil)
        let token = store.fetchReminders(matching: predicate) { answers.append($0) }
        store.cancelFetchRequest(token)
        _ = store.fetchReminders(matching: store.predicateForReminders(in: nil)) { answers.append($0) }
        _ = store.fetchReminders(matching: store.predicateForCompletedReminders(withCompletionDateStarting: nil, ending: nil, calendars: nil)) { answers.append($0) }
        #expect(answers.count == 3 && answers.allSatisfy { $0?.isEmpty == true })
        #expect(store.calendarItem(withIdentifier: "x") == nil && store.calendarItems(withExternalIdentifier: "x").isEmpty)
        #expect(!store.eventStoreIdentifier.isEmpty && store.eventStoreIdentifier == EKEventStore().eventStoreIdentifier)
        #expect(store.delegateSources.isEmpty && EKEventStore(sources: []).sources.isEmpty)
    }

    @Test func alarmsAttachToItems() {
        let event = EKEvent(eventStore: EKEventStore())
        let before = EKAlarm(relativeOffset: -900)
        let at = EKAlarm(absoluteDate: Date(timeIntervalSince1970: 1_000))
        event.addAlarm(before)
        event.addAlarm(at)
        #expect(event.hasAlarms && event.alarms?.count == 2)
        #expect(before.relativeOffset == -900 && before.absoluteDate == nil && before.type == .display)
        at.emailAddress = "someone@example.com"
        #expect(at.type == .email)
        before.absoluteDate = Date()
        #expect(before.relativeOffset == 0)
        event.removeAlarm(at)
        #expect(event.alarms?.count == 1 && event.alarms?.first === before)
        let place = EKAlarm()
        place.structuredLocation = EKStructuredLocation(title: "Home")
        place.proximity = .leave
        #expect(place.proximity == .leave && place.structuredLocation?.title == "Home")
    }

    @Test func anOffsetMakesAnAbsoluteAlarmRelative() {
        let alarm = EKAlarm(absoluteDate: Date(timeIntervalSince1970: 1_800_000_000))
        alarm.relativeOffset = -600
        #expect(alarm.relativeOffset == -600 && alarm.absoluteDate == nil)
        alarm.absoluteDate = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(alarm.relativeOffset == 0 && alarm.absoluteDate == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func eventDetailsAndOrdering() {
        let store = EKEventStore()
        let early = EKEvent(eventStore: store), late = EKEvent(eventStore: store)
        early.startDate = Date(timeIntervalSince1970: 0)
        late.startDate = Date(timeIntervalSince1970: 60)
        #expect(early.compareStartDate(with: late) == .orderedAscending)
        #expect(late.compareStartDate(with: early) == .orderedDescending)
        #expect(early.occurrenceDate == early.startDate && !early.isDetached)
        #expect(early.status == .none && early.organizer == nil && !early.hasAttendees)
        early.availability = .busy
        let zone = TimeZone(secondsFromGMT: 3600)
        early.timeZone = zone
        #expect(early.availability == .busy && early.timeZone == zone)
        #expect(!early.refresh() && early.creationDate == nil)
        #expect(early.calendarItemExternalIdentifier == early.calendarItemIdentifier)
    }

    @Test func recurrenceRulesKeepTheirDays() {
        let secondTuesday = EKRecurrenceDayOfWeek(.tuesday, weekNumber: 2)
        let rule = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [secondTuesday],
                                    daysOfTheMonth: nil, monthsOfTheYear: [NSNumber(value: 1), NSNumber(value: 6)], weeksOfTheYear: nil,
                                    daysOfTheYear: nil, setPositions: [NSNumber(value: -1)], end: EKRecurrenceEnd(occurrenceCount: 5))
        #expect(rule.frequency == .monthly && rule.daysOfTheWeek == [EKRecurrenceDayOfWeek.dayOfWeek(.tuesday, weekNumber: 2)])
        #expect(rule.monthsOfTheYear?.map(\.intValue) == [1, 6] && rule.setPositions?.first?.intValue == -1)
        #expect(rule.recurrenceEnd?.occurrenceCount == 5)
        let weekly = EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil)
        #expect(weekly.daysOfTheWeek == nil && weekly.interval == 2)
        #expect(EKRecurrenceDayOfWeek(.friday).weekNumber == 0 && EKWeekday.sunday.rawValue == 1)
    }

    @Test func calendarsReportTheirEntityTypes() {
        let calendar = EKCalendar(for: .reminder, eventStore: EKEventStore())
        #expect(calendar.allowedEntityTypes == .reminder)
        #expect(calendar.supportedEventAvailabilities.contains(.busy))
        #expect(EKError(.noStartDate).code.rawValue == 2 && EKError.errorDomain == "EKErrorDomain")
    }
}
