// Sectioned results (SwiftData, iOS 26): a query's models grouped by a key path, in the order
// each section's first model appears, as `@Query(sort: \Item.date, sectionBy: \.category)`'s
// `sections` lists them for a `List` of `Section`s.
import WebFoundation
import SwiftUIWebCore

/// A query's models grouped into sections by a key path: a collection of sections, in the order
/// of each section's first model.
public struct SectionedResults<Element: PersistentModel, SectionTitle: Hashable>: RandomAccessCollection, Equatable {
    private let sections: [ResultsSection<Element, SectionTitle>]
    private let positions: [SectionTitle: Int]

    /// The models grouped by the title each one gives, in their order.
    package init(_ elements: [Element], title: (Element) -> SectionTitle) {
        var sections: [ResultsSection<Element, SectionTitle>] = []
        var positions: [SectionTitle: Int] = [:]
        for element in elements {
            let key = title(element)
            if let index = positions[key] {
                sections[index].elements.append(element)
            } else {
                positions[key] = sections.count
                sections.append(ResultsSection(title: key, elements: [element]))
            }
        }
        self.sections = sections
        self.positions = positions
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { sections.count }
    public subscript(position: Int) -> ResultsSection<Element, SectionTitle> { sections[position] }

    /// The section titles in order.
    public var sectionTitles: [SectionTitle] { sections.map(\.title) }

    public func contains(sectionTitle: SectionTitle) -> Bool { positions[sectionTitle] != nil }

    public func index(ofSectionTitled title: SectionTitle) -> Int? { positions[title] }

    public subscript(sectionTitle title: SectionTitle) -> ResultsSection<Element, SectionTitle>? {
        positions[title].map { sections[$0] }
    }

    public static func == (a: SectionedResults, b: SectionedResults) -> Bool { a.sections == b.sections }
}

/// The models of one section, sharing its title.
public struct ResultsSection<Element: PersistentModel, SectionTitle: Hashable>: RandomAccessCollection, Identifiable, Equatable {
    public let title: SectionTitle
    package var elements: [Element]

    package init(title: SectionTitle, elements: [Element]) {
        self.title = title
        self.elements = elements
    }

    public var id: SectionTitle { title }
    public var startIndex: Int { 0 }
    public var endIndex: Int { elements.count }
    public subscript(position: Int) -> Element { elements[position] }

    public static func == (a: ResultsSection, b: ResultsSection) -> Bool {
        a.title == b.title && a.elements.count == b.elements.count && zip(a.elements, b.elements).allSatisfy { $0 === $1 }
    }
}

extension Query {
    static func title(_ keyPath: KeyPath<Element, String>) -> (Element) -> String {
        { $0[keyPath: keyPath] }
    }

    /// Models with no title share the section titled "".
    static func title(optional keyPath: KeyPath<Element, String?>) -> (Element) -> String {
        { $0[keyPath: keyPath] ?? "" }
    }
}

extension Query where Result == [Element] {
    /// The current models grouped by the query's `sectionBy:` key path; a query made without
    /// one has no sections.
    public var sections: SectionedResults<Element, String> {
        guard let sectionTitle else { return SectionedResults([], title: { _ in "" }) }
        return SectionedResults(wrappedValue, title: sectionTitle)
    }

    public init(_ descriptor: FetchDescriptor<Element>, animation: Animation, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(descriptor); self.animation = animation; sectionTitle = Self.title(sectionBy)
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: descriptors)); self.animation = animation; sectionTitle = Self.title(sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); self.animation = animation; sectionTitle = Self.title(sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); self.animation = animation; sectionTitle = Self.title(sectionBy)
    }

    public init(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(descriptor); animation = transaction?.animation; sectionTitle = Self.title(sectionBy)
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: descriptors)); animation = transaction?.animation; sectionTitle = Self.title(sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); animation = transaction?.animation; sectionTitle = Self.title(sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); animation = transaction?.animation; sectionTitle = Self.title(sectionBy)
    }

    public init(_ descriptor: FetchDescriptor<Element>, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(descriptor); self.animation = animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: descriptors)); self.animation = animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); self.animation = animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); self.animation = animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(descriptor); animation = transaction?.animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: descriptors)); animation = transaction?.animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); animation = transaction?.animation; sectionTitle = Self.title(optional: sectionBy)
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        fetch = Self.fetching(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)])); animation = transaction?.animation; sectionTitle = Self.title(optional: sectionBy)
    }
}

extension Query where Result == SectionedResults<Element, String> {
    /// The query's sections (its results).
    public var sections: SectionedResults<Element, String> { wrappedValue }

    static func sectioned(_ descriptor: FetchDescriptor<Element>, _ title: @escaping (Element) -> String) -> @MainActor (ModelContext) -> Result {
        let fetch = Self.fetching(descriptor)
        return { SectionedResults(fetch($0), title: title) }
    }

    public init(_ descriptor: FetchDescriptor<Element>, animation: Animation, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(descriptor, title); self.animation = animation; sectionTitle = title
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: descriptors), title); self.animation = animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); self.animation = animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); self.animation = animation; sectionTitle = title
    }

    public init(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(descriptor, title); animation = transaction?.animation; sectionTitle = title
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: descriptors), title); animation = transaction?.animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); animation = transaction?.animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String>) {
        let title = Self.title(sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); animation = transaction?.animation; sectionTitle = title
    }

    public init(_ descriptor: FetchDescriptor<Element>, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(descriptor, title); self.animation = animation; sectionTitle = title
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], animation: Animation, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: descriptors), title); self.animation = animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); self.animation = animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, animation: Animation, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); self.animation = animation; sectionTitle = title
    }

    public init(_ descriptor: FetchDescriptor<Element>, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(descriptor, title); animation = transaction?.animation; sectionTitle = title
    }

    public init(filter: WebFoundation.Predicate<Element>? = nil, sort descriptors: [SortDescriptor<Element>] = [], transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: descriptors), title); animation = transaction?.animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); animation = transaction?.animation; sectionTitle = title
    }

    public init<Value: Comparable>(filter: WebFoundation.Predicate<Element>? = nil, sort keyPath: KeyPath<Element, Value?>, order: SortDescriptor<Element>.Order = .forward, transaction: Transaction? = nil, sectionBy: KeyPath<Element, String?>) {
        let title = Self.title(optional: sectionBy); fetch = Self.sectioned(FetchDescriptor(predicate: filter, sortBy: [SortDescriptor(keyPath, order: order)]), title); animation = transaction?.animation; sectionTitle = title
    }
}
