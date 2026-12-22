// Contacts' group change-history events and the fetch request base: each group event reaches the
// visitor method made for it, and a visitor that handles only contacts ignores them.
import Testing
@testable import Contacts
import WebFoundation

@Suite struct ContactsGroupHistoryTests {
    final class GroupVisitor: NSObject, CNChangeHistoryEventVisitor {
        var seen: [String] = []
        func visit(_ event: CNChangeHistoryDropEverythingEvent) { seen.append("drop") }
        func visit(_ event: CNChangeHistoryAddContactEvent) { seen.append("add") }
        func visit(_ event: CNChangeHistoryUpdateContactEvent) { seen.append("update") }
        func visit(_ event: CNChangeHistoryDeleteContactEvent) { seen.append("delete") }
        func visit(_ event: CNChangeHistoryAddGroupEvent) { seen.append("addGroup:" + event.group.name + "@" + event.containerIdentifier) }
        func visit(_ event: CNChangeHistoryUpdateGroupEvent) { seen.append("updateGroup:" + event.group.name) }
        func visit(_ event: CNChangeHistoryDeleteGroupEvent) { seen.append("deleteGroup:" + event.groupIdentifier) }
        func visitAddSubgroup(_ event: CNChangeHistoryAddSubgroupToGroupEvent) { seen.append("addSubgroup:" + event.subgroup.name + ">" + event.group.name) }
        func visitRemoveSubgroup(_ event: CNChangeHistoryRemoveSubgroupFromGroupEvent) { seen.append("removeSubgroup:" + event.subgroup.name) }
        func visitAddMember(_ event: CNChangeHistoryAddMemberToGroupEvent) { seen.append("addMember:" + event.member.givenName + ">" + event.group.name) }
        func visitRemoveMember(_ event: CNChangeHistoryRemoveMemberFromGroupEvent) { seen.append("removeMember:" + event.member.givenName) }
    }

    final class ContactsOnly: NSObject, CNChangeHistoryEventVisitor {
        var seen: [String] = []
        func visit(_ event: CNChangeHistoryDropEverythingEvent) { seen.append("drop") }
        func visit(_ event: CNChangeHistoryAddContactEvent) { seen.append("add") }
        func visit(_ event: CNChangeHistoryUpdateContactEvent) { seen.append("update") }
        func visit(_ event: CNChangeHistoryDeleteContactEvent) { seen.append("delete") }
    }

    private func events() -> [CNChangeHistoryEvent] {
        let friends = CNMutableGroup(), work = CNMutableGroup()
        friends.name = "Friends"; work.name = "Work"
        let amy = CNMutableContact()
        amy.givenName = "Amy"
        return [CNChangeHistoryAddGroupEvent(group: friends, containerIdentifier: "local"),
                CNChangeHistoryUpdateGroupEvent(group: work),
                CNChangeHistoryDeleteGroupEvent(groupIdentifier: "g1"),
                CNChangeHistoryAddSubgroupToGroupEvent(subgroup: work, group: friends),
                CNChangeHistoryRemoveSubgroupFromGroupEvent(subgroup: work, group: friends),
                CNChangeHistoryAddMemberToGroupEvent(member: amy, group: friends),
                CNChangeHistoryRemoveMemberFromGroupEvent(member: amy, group: friends),
                CNChangeHistoryDropEverythingEvent()]
    }

    @Test func groupEventsReachTheirVisitorMethods() {
        let visitor = GroupVisitor()
        for event in events() { event.accept(visitor) }
        #expect(visitor.seen == ["addGroup:Friends@local", "updateGroup:Work", "deleteGroup:g1", "addSubgroup:Work>Friends",
                                 "removeSubgroup:Work", "addMember:Amy>Friends", "removeMember:Amy", "drop"])
    }

    @Test func contactOnlyVisitorsIgnoreGroupEvents() {
        let visitor = ContactsOnly()
        for event in events() { event.accept(visitor) }
        #expect(visitor.seen == ["drop"])
    }

    @Test func fetchRequestsShareTheirBase() {
        let requests: [CNFetchRequest] = [CNContactFetchRequest(keysToFetch: []), CNChangeHistoryFetchRequest()]
        #expect(requests.count == 2 && requests[1] is CNChangeHistoryFetchRequest)
    }
}
