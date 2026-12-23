// EventKit's stored-object base and virtual conference providers: every object a page makes is new
// and unsaved, and a provider the app subclasses lists its rooms and makes its conferences.
import Testing
import EventKit
import WebFoundation

@Suite struct EventKitObjectTests {
    @Test func storedObjectsAreNewAndUnsaved() {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = "Standup"
        let objects: [EKObject] = [event, EKReminder(eventStore: store), EKAlarm(relativeOffset: -300),
                                   EKStructuredLocation(title: "Office"),
                                   EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)]
        for object in objects {
            #expect(object.isNew && object.hasChanges && !object.refresh())
        }
        // With nothing saved, resetting or rolling back keeps the values the app set.
        event.reset()
        event.rollback()
        #expect(event.title == "Standup")
    }

    /// Calendars and sources are objects too (#956), and a calendar stays equal only to itself.
    @Test func calendarsAndSourcesAreObjects() {
        func needsRefresh(_ object: EKObject) -> Bool { object.hasChanges }
        let store = EKEventStore()
        let work = EKCalendar(for: .event, eventStore: store), home = EKCalendar(for: .event, eventStore: store)
        work.title = "Work"
        #expect(needsRefresh(work) && work.isNew)
        let asSource: (EKSource) -> EKObject = { $0 }
        _ = asSource
        #expect(work == work && work != home)
        #expect(Set([work, home, work]).count == 2)
        let calendars: Set<EKCalendar> = [work]
        #expect(calendars.contains(work) && !calendars.contains(home))
    }

    @Test func descriptorsKeepWhatTheyAreGiven() throws {
        let url = try #require(URL(string: "https://example.com/room/42"))
        let link = EKVirtualConferenceURLDescriptor(title: "Join", url: url)
        let same = EKVirtualConferenceURLDescriptor(title: nil, URL: url)
        #expect(link.title == "Join" && link.url == url && same.url == url && same.title == nil)
        let conference = EKVirtualConferenceDescriptor(title: "Team sync", urlDescriptors: [link], conferenceDetails: "Dial-in inside")
        #expect(conference.title == "Team sync" && conference.urlDescriptors.first === link && conference.conferenceDetails == "Dial-in inside")
        let viaObjC = EKVirtualConferenceDescriptor(title: nil, URLDescriptors: [same], conferenceDetails: nil)
        #expect(viaObjC.urlDescriptors.count == 1 && viaObjC.title == nil)
        let room = EKVirtualConferenceRoomTypeDescriptor(title: "Personal Room", identifier: "personal")
        #expect(room.title == "Personal Room" && room.identifier == "personal")
    }

    final class Provider: EKVirtualConferenceProvider, @unchecked Sendable {
        override func fetchAvailableRoomTypes(completionHandler: @escaping @Sendable ([EKVirtualConferenceRoomTypeDescriptor]?, (any Error)?) -> Void) {
            completionHandler([EKVirtualConferenceRoomTypeDescriptor(title: "Team Room", identifier: "team")], nil)
        }
        override func fetchVirtualConference(identifier: EKVirtualConferenceRoomTypeIdentifier,
                                             completionHandler: @escaping @Sendable (EKVirtualConferenceDescriptor?, (any Error)?) -> Void) {
            let url = URL(string: "https://example.com/\(identifier)")!
            completionHandler(EKVirtualConferenceDescriptor(title: identifier, urlDescriptors: [EKVirtualConferenceURLDescriptor(title: nil, url: url)], conferenceDetails: nil), nil)
        }
    }

    @Test func providersAnswerThroughEitherForm() async throws {
        let rooms = try await Provider().fetchAvailableRoomTypes()
        #expect(rooms.map(\.identifier) == ["team"])
        let conference = try await Provider().fetchVirtualConference(identifier: "team")
        #expect(conference.urlDescriptors.first?.url.absoluteString == "https://example.com/team")
        // The base provider offers nothing and makes no conference.
        #expect(try await EKVirtualConferenceProvider().fetchAvailableRoomTypes().isEmpty)
        await #expect(throws: EKError.self) { try await EKVirtualConferenceProvider().fetchVirtualConference(identifier: "x") }
    }
}
