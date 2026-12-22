// SwiftData's #Unique and #Index (pf-swiftdata): a model's #Unique constraints make an insert
// that matches a stored model on every key path of one constraint update that model instead
// of adding a row, alone or together with @Attribute(.unique); #Index compiles and changes
// nothing, as this store keeps its models in memory.
import Testing
import SwiftData
import SwiftUIWebCore

#if !os(WASI)

@Model final class UniqueGuest {
    #Unique<UniqueGuest>([\.email], [\.givenName, \.familyName])
    #Index<UniqueGuest>([\.familyName], [\.givenName, \.familyName])
    var email: String
    var givenName: String
    var familyName: String
    var visits: Int
    init(email: String, givenName: String, familyName: String, visits: Int = 1) {
        self.email = email; self.givenName = givenName; self.familyName = familyName; self.visits = visits
    }
}

@Model final class IndexedRoom {
    #Index<IndexedRoom>(.binary([\.number]), .rtree([\.floor]))
    var number: Int
    var floor: Int
    init(number: Int, floor: Int) { self.number = number; self.floor = floor }
}

@Suite @MainActor struct SwiftDataUniqueTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([UniqueGuest.self, IndexedRoom.self])
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }

    @Test func constraintsComeFromTheModelBody() {
        #expect(UniqueGuest._uniqueConstraints == [["email"], ["givenName", "familyName"]])
        #expect(IndexedRoom._uniqueConstraints.isEmpty)
    }

    @Test func aMatchOnOneKeyUpdatesTheStoredModel() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let first = UniqueGuest(email: "amy@example.com", givenName: "Amy", familyName: "Ng")
        context.insert(first)
        context.insert(UniqueGuest(email: "amy@example.com", givenName: "Amelia", familyName: "Ng", visits: 2))
        let guests = try context.fetch(FetchDescriptor<UniqueGuest>())
        #expect(guests.count == 1 && guests.first === first)
        #expect(first.givenName == "Amelia" && first.visits == 2)
    }

    @Test func aCompoundConstraintNeedsEveryKey() throws {
        let container = try makeContainer()
        let context = container.mainContext
        context.insert(UniqueGuest(email: "a@example.com", givenName: "Sam", familyName: "Lee"))
        // Same family name only: a different guest.
        context.insert(UniqueGuest(email: "b@example.com", givenName: "Kim", familyName: "Lee"))
        #expect(try context.fetchCount(FetchDescriptor<UniqueGuest>()) == 2)
        // Same given and family name: the first guest, now with the new email and visits.
        context.insert(UniqueGuest(email: "c@example.com", givenName: "Sam", familyName: "Lee", visits: 5))
        let sams = try context.fetch(FetchDescriptor<UniqueGuest>(predicate: #Predicate { $0.givenName == "Sam" }))
        #expect(sams.count == 1 && sams.first?.visits == 5)
        #expect(try context.fetchCount(FetchDescriptor<UniqueGuest>()) == 2)
    }

    @Test func indicesChangeNothing() throws {
        let container = try makeContainer()
        let context = container.mainContext
        context.insert(IndexedRoom(number: 101, floor: 1))
        context.insert(IndexedRoom(number: 101, floor: 1))
        #expect(try context.fetchCount(FetchDescriptor<IndexedRoom>()) == 2)
        let index = Schema.Index<IndexedRoom>([\.number], [\.floor])
        #expect(index.indices.count == 2)
        #expect(Schema.Unique<UniqueGuest>([\.email]).constraints.count == 1)
    }
}
#endif
