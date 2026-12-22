// Sectioned queries (SwiftData, iOS 26): a `@Query` made with `sectionBy:` groups its models by
// the key path, in the order each section's first model appears, for a list of sections.
import Foundation
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Model final class SectionedChore {
    var room: String
    var name: String
    var owner: String?
    init(room: String, name: String, owner: String? = nil) {
        self.room = room
        self.name = name
        self.owner = owner
    }
}

@Suite(.serialized) @MainActor struct SwiftDataSectionedQueryTests {
    struct ByRoom: View {
        @Query(sort: \SectionedChore.name, sectionBy: \.room) private var chores: [SectionedChore]
        var body: some View {
            VStack {
                ForEach(_chores.sections) { section in
                    Text("# \(section.title)")
                    ForEach(section) { Text($0.name) }
                }
            }
        }
    }

    struct ByOwner: View {
        @Query(sort: [SortDescriptor(\SectionedChore.name)], transaction: nil, sectionBy: \.owner) private var chores: [SectionedChore]
        var body: some View {
            VStack { ForEach(_chores.sections) { Text("\($0.title)=\($0.count)") } }
        }
    }

    private func makeContainer() throws -> ModelContainer {
        let container = try ModelContainer(for: SectionedChore.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        context.insert(SectionedChore(room: "Kitchen", name: "Dishes", owner: "Sam"))
        context.insert(SectionedChore(room: "Bath", name: "Mirror"))
        context.insert(SectionedChore(room: "Kitchen", name: "Bins", owner: "Sam"))
        context.insert(SectionedChore(room: "Bath", name: "Towels", owner: "Ana"))
        try context.save()
        return container
    }

    private func texts(_ runtime: Runtime) -> [String] {
        runtime.root.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }
    }

    @Test func sectionsFollowTheSortedModels() throws {
        let runtime = Runtime()
        runtime.mount(ByRoom().modelContainer(try makeContainer()))
        runtime.layout(in: CGSize(width: 320, height: 400))
        // Sorted by name: Bins (Kitchen), Dishes (Kitchen), Mirror (Bath), Towels (Bath).
        #expect(texts(runtime) == ["# Kitchen", "Bins", "Dishes", "# Bath", "Mirror", "Towels"])
    }

    @Test func modelsWithoutATitleShareTheEmptySection() throws {
        let runtime = Runtime()
        runtime.mount(ByOwner().modelContainer(try makeContainer()))
        runtime.layout(in: CGSize(width: 320, height: 400))
        // Bins (Sam), Dishes (Sam), Mirror (none), Towels (Ana).
        #expect(texts(runtime) == ["Sam=2", "=1", "Ana=1"])
    }

    @Test func sectionedResultsLookUpByTitle() throws {
        let container = try makeContainer()
        let chores = try container.mainContext.fetch(FetchDescriptor<SectionedChore>(sortBy: [SortDescriptor(\.name)]))
        let sections = SectionedResults(chores) { $0.room }
        #expect(sections.sectionTitles == ["Kitchen", "Bath"])
        #expect(sections.contains(sectionTitle: "Bath") && !sections.contains(sectionTitle: "Hall"))
        #expect(sections.index(ofSectionTitled: "Bath") == 1)
        #expect(sections[sectionTitle: "Bath"]?.map(\.name) == ["Mirror", "Towels"])
        #expect(sections[0].id == "Kitchen" && sections[0].count == 2)
        #expect(sections == SectionedResults(chores) { $0.room })
    }
}
#endif
