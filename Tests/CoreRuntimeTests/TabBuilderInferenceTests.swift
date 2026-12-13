// Tab views whose tabs come from nested ForEach loops, an if/else of a section, labels that set
// the environment by a comparison and badges: the shape of a sidebar-adaptable app's root tab
// view. These have to type-check in reasonable time, as they do with Apple's SwiftUI (IceCubes'
// AppView timed out here). Each variant leaves one part out, so a slow one names the cause.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private enum Place: String, Hashable, Identifiable, CaseIterable {
    case home, inbox, search, saved, settings
    var id: String { rawValue }
    var title: LocalizedStringKey { LocalizedStringKey(rawValue) }

    @ViewBuilder var label: some View {
        if self != .settings {
            Label(title, systemImage: "circle")
        }
    }

    var placement: TabPlacement { self == .home || self == .inbox ? .pinned : .sidebarOnly }
}

private enum Shelf: String, Hashable, Identifiable {
    case pinned, library
    var id: String { rawValue }
    var title: LocalizedStringKey { LocalizedStringKey(rawValue) }
    var places: [Place] { self == .pinned ? [.home, .inbox] : [.search, .saved, .settings] }
}

@MainActor private func page(for place: Place) -> some View { Text(place.rawValue) }
@MainActor private func unread(in place: Place) -> Int { place == .inbox ? 3 : 0 }

private struct FullShape: View {
    @Binding var selection: Place
    let shelves: [Shelf]
    var body: some View {
        TabView(selection: .init(get: { selection }, set: { selection = $0 })) {
            ForEach(shelves) { shelf in
                if shelf == .pinned {
                    ForEach(shelf.places) { place in
                        Tab(value: place) {
                            page(for: place)
                        } label: {
                            place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                        }
                        .badge(unread(in: place))
                    }
                } else {
                    TabSection(shelf.title) {
                        ForEach(shelf.places) { place in
                            Tab(value: place, role: place == .search ? .search : .none) {
                                page(for: place)
                            } label: {
                                place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                            }
                            .tabPlacement(place.placement)
                            .badge(unread(in: place))
                        }
                    }
                }
            }
        }
    }
}

private struct WithoutEnvironment: View {
    @Binding var selection: Place
    let shelves: [Shelf]
    var body: some View {
        TabView(selection: .init(get: { selection }, set: { selection = $0 })) {
            ForEach(shelves) { shelf in
                if shelf == .pinned {
                    ForEach(shelf.places) { place in
                        Tab(value: place) { page(for: place) } label: { place.label }
                            .badge(unread(in: place))
                    }
                } else {
                    TabSection(shelf.title) {
                        ForEach(shelf.places) { place in
                            Tab(value: place, role: place == .search ? .search : .none) { page(for: place) } label: { place.label }
                                .tabPlacement(place.placement)
                                .badge(unread(in: place))
                        }
                    }
                }
            }
        }
    }
}

private struct WithoutBranch: View {
    @Binding var selection: Place
    var body: some View {
        TabView(selection: .init(get: { selection }, set: { selection = $0 })) {
            ForEach(Place.allCases) { place in
                Tab(value: place) {
                    page(for: place)
                } label: {
                    place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                }
                .badge(unread(in: place))
            }
        }
    }
}

private struct WithoutBadge: View {
    @Binding var selection: Place
    let shelves: [Shelf]
    var body: some View {
        TabView(selection: .init(get: { selection }, set: { selection = $0 })) {
            ForEach(shelves) { shelf in
                if shelf == .pinned {
                    ForEach(shelf.places) { place in
                        Tab(value: place) {
                            page(for: place)
                        } label: {
                            place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                        }
                    }
                } else {
                    TabSection(shelf.title) {
                        ForEach(shelf.places) { place in
                            Tab(value: place, role: place == .search ? .search : .none) {
                                page(for: place)
                            } label: {
                                place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                            }
                            .tabPlacement(place.placement)
                        }
                    }
                }
            }
        }
    }
}

private struct WithBindingInit: View {
    @Binding var selection: Place
    let shelves: [Shelf]
    var body: some View {
        TabView(selection: Binding(get: { selection }, set: { selection = $0 })) {
            ForEach(shelves) { shelf in
                if shelf == .pinned {
                    ForEach(shelf.places) { place in
                        Tab(value: place) {
                            page(for: place)
                        } label: {
                            place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                        }
                        .badge(unread(in: place))
                    }
                } else {
                    TabSection(shelf.title) {
                        ForEach(shelf.places) { place in
                            Tab(value: place, role: place == .search ? .search : .none) {
                                page(for: place)
                            } label: {
                                place.label.environment(\.symbolVariants, place == selection ? .fill : .none)
                            }
                            .tabPlacement(place.placement)
                            .badge(unread(in: place))
                        }
                    }
                }
            }
        }
    }
}

@Observable private final class Selection: @unchecked Sendable { var place = Place.home }

@Suite @MainActor struct TabBuilderInferenceTests {
    @Test func nestedLoopsOfTabsJoinTheBar() {
        let model = Selection()
        let binding = Binding(get: { model.place }, set: { model.place = $0 })
        let runtime = Runtime()
        runtime.mount(FullShape(selection: binding, shelves: [.pinned, .library]))
        runtime.layout(in: CGSize(width: 480, height: 320))
        let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as? TabViewNode
        // Every tab of both shelves joins the bar, in order; the settings tab has no label.
        #expect(node?.tabs.count == 5)
        _ = WithoutEnvironment(selection: binding, shelves: [.pinned])
        _ = WithoutBranch(selection: binding)
        _ = WithoutBadge(selection: binding, shelves: [.library])
        _ = WithBindingInit(selection: binding, shelves: [.pinned])
    }
}
#endif
