// Rich text editing (iOS 26): formatting definitions that constrain the attributes an attributed
// string may carry, the selection of a `TextEditor` over an `AttributedString`, and the
// visibility of the system's formatting controls. A definition is a list of value constraints,
// each of which reads a container of attributes and sets the one attribute it owns;
// `constrain(_:)` runs them in order. The editor on a page is the host's plain text input, so it
// shows the text's characters, and the system formatting controls it would hide are never shown.

import WebFoundation

/// The types of attributed text formatting definitions.
public enum AttributedTextFormatting {}

/// Rules for the attributes text may carry in an editor: the attribute scope it uses and the
/// value constraints its body lists.
public protocol AttributedTextFormattingDefinition<Scope> {
    /// The attributes the definition allows.
    associatedtype Scope: AttributeScope
    associatedtype Body: AttributedTextFormattingDefinition where Body.Scope == Scope

    /// The definition's constraints, in the order they apply.
    @AttributedTextFormatting.DefinitionBuilder<Scope> var body: Body { get }

    /// Applies the definition's value constraints to `container`.
    func _constrain(_ container: inout AttributeContainer)
}

extension AttributedTextFormattingDefinition {
    public func _constrain(_ container: inout AttributeContainer) { body._constrain(&container) }

    /// Applies every value constraint of the definition to `container`, in order.
    public func constrain(_ container: inout AttributeContainer) { _constrain(&container) }
}

/// A constraint on the value of one attribute, which may read the others.
public protocol AttributedTextValueConstraint: AttributedTextFormattingDefinition, Hashable, Sendable {
    /// The attribute the constraint sets.
    associatedtype AttributeKey: AttributedStringKey where AttributeKey.Value: Sendable

    /// The attributes being constrained: `AttributeKey`'s value can be set, the others read.
    typealias Attributes = AttributedTextFormatting.AttributeContainerProxy<Scope, AttributeKey>

    /// Sets the attribute's value from the attributes in `container`.
    func constrain(_ container: inout Attributes)
}

extension AttributedTextValueConstraint {
    /// A value constraint is its own definition.
    public var body: Self { return self }

    public func _constrain(_ container: inout AttributeContainer) {
        var proxy = Attributes(_container: container)
        constrain(&proxy)
        container = proxy._container
    }
}

extension AttributedTextFormatting {
    /// Builds a formatting definition from the definitions and constraints it lists.
    @resultBuilder
    public struct DefinitionBuilder<Scope: AttributeScope> {
        public static func buildExpression<D: AttributedTextFormattingDefinition>(_ definition: D) -> AnyDefinition<Scope> where D.Scope == Scope {
            AnyDefinition(definition)
        }
        public static func buildBlock(_ parts: AnyDefinition<Scope>...) -> AnyDefinition<Scope> { AnyDefinition(_parts: parts) }
        public static func buildOptional(_ part: AnyDefinition<Scope>?) -> AnyDefinition<Scope> { part ?? AnyDefinition(_parts: []) }
        public static func buildEither(first part: AnyDefinition<Scope>) -> AnyDefinition<Scope> { part }
        public static func buildEither(second part: AnyDefinition<Scope>) -> AnyDefinition<Scope> { part }
        public static func buildArray(_ parts: [AnyDefinition<Scope>]) -> AnyDefinition<Scope> { AnyDefinition(_parts: parts) }
        public static func buildLimitedAvailability(_ part: AnyDefinition<Scope>) -> AnyDefinition<Scope> { part }
    }

    /// A formatting definition of any type, keeping its constraints in order.
    public struct AnyDefinition<Scope: AttributeScope>: AttributedTextFormattingDefinition, @unchecked Sendable {
        let constraints: [(inout AttributeContainer) -> Void]

        public init<D: AttributedTextFormattingDefinition>(_ definition: D) where D.Scope == Scope {
            constraints = [definition._constrain]
        }

        init(_parts parts: [AnyDefinition<Scope>]) { constraints = parts.flatMap(\.constraints) }

        public var body: AnyDefinition<Scope> { return self }

        public func _constrain(_ container: inout AttributeContainer) {
            for constraint in constraints { constraint(&container) }
        }
    }

    /// A definition that constrains no attribute.
    public struct EmptyDefinition<Scope: AttributeScope>: AttributedTextFormattingDefinition, Sendable {
        public init() {}
        public var body: EmptyDefinition<Scope> { return self }
        public func _constrain(_ container: inout AttributeContainer) {}
    }

    /// Limits one attribute to a set of values; any other value becomes `default`.
    public struct ValueConstraint<Scope: AttributeScope, AttributeKey: AttributedStringKey>: AttributedTextValueConstraint, @unchecked Sendable
    where AttributeKey.Value: Sendable {
        let values: Set<AttributeKey.Value?>
        let defaultValue: AttributeKey.Value?

        public init(for keyPath: KeyPath<Scope, AttributeKey>, values: Set<AttributeKey.Value?>, default defaultValue: AttributeKey.Value?) {
            self.values = values
            self.defaultValue = defaultValue
        }

        public func constrain(_ container: inout Attributes) {
            if !values.contains(container[AttributeKey.self]) { container[AttributeKey.self] = defaultValue }
        }
    }

    /// The attributes a value constraint reads: its own attribute can be set, the others read.
    @dynamicMemberLookup
    public struct AttributeContainerProxy<Scope: AttributeScope, Attribute: AttributedStringKey>: @unchecked Sendable where Attribute.Value: Sendable {
        public var _container: AttributeContainer

        public init(_container container: AttributeContainer) { _container = container }

        /// The constrained attribute's value.
        public subscript(_ key: Attribute.Type) -> Attribute.Value? {
            get { _container[Attribute.self] }
            set { _container[Attribute.self] = newValue }
        }

        /// The constrained attribute's value, named through the scope (`container.foregroundColor
        /// = .purple` where the scope lists `foregroundColor`). A member is looked up in the scope
        /// first: a scope that lists a SwiftUI key under SwiftUI's name, with its own dynamic lookup
        /// (IcySky's composer), would otherwise name it twice through `AttributeDynamicLookup`.
        public subscript(dynamicMember keyPath: KeyPath<Scope, Attribute>) -> Attribute.Value? {
            get { _container[Attribute.self] }
            set { _container[Attribute.self] = newValue }
        }

        /// Another of the scope's attributes, to read.
        public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<Scope, K>) -> K.Value? where K.Value: Sendable {
            _container[K.self]
        }

        /// The constrained attribute's value, by any name `AttributeDynamicLookup` knows: for an
        /// attribute outside the scope. Disfavoured, so that the scope's name wins.
        @_disfavoredOverload
        public subscript(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, Attribute>) -> Attribute.Value? {
            get { _container[Attribute.self] }
            set { _container[Attribute.self] = newValue }
        }

        /// Another attribute's value, to read, by any name `AttributeDynamicLookup` knows.
        /// Disfavoured, and generic, so that the constrained attribute (which can be set) is the
        /// one a member of its name means.
        @_disfavoredOverload
        public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> K.Value? where K.Value: Sendable {
            _container[K.self]
        }
    }
}

// MARK: - Selection

/// The selection of a `TextEditor` over an attributed string: an insertion point, or a range
/// of characters.
public struct AttributedTextSelection: Equatable, @unchecked Sendable {
    /// Where the selection is in a text.
    public enum Indices: Equatable, @unchecked Sendable {
        case insertionPoint(AttributedString.Index)
        case ranges([Range<AttributedString.Index>])
    }

    enum Storage: Equatable {
        /// A new editor's selection: the insertion point at the end of whatever text it has.
        case end
        case insertionPoint(AttributedString.Index)
        case range(Range<AttributedString.Index>)
    }

    var storage: Storage
    var _typingAttributes: AttributeContainer?

    /// The selection of a new editor: an insertion point at the end of its text.
    public init() { storage = .end }

    /// An insertion point, where typed text takes `typingAttributes`.
    public init(insertionPoint: AttributedString.Index, typingAttributes: AttributeContainer? = nil) {
        storage = .insertionPoint(insertionPoint)
        _typingAttributes = typingAttributes
    }

    /// A range of characters (an insertion point when it is empty).
    public init(range: Range<AttributedString.Index>) {
        storage = range.isEmpty ? .insertionPoint(range.lowerBound) : .range(range)
    }

    /// The characters in `ranges`: their whole span, from the first range's start to the last
    /// one's end (an editor here selects one run of characters); a new editor's selection when
    /// the set is empty.
    @available(macOS 15, iOS 18, *)
    public init(ranges: RangeSet<AttributedString.Index>) {
        let all = ranges.ranges
        guard let first = all.first, let last = all.last else {
            self.init()
            return
        }
        self.init(range: first.lowerBound..<last.upperBound)
    }

    /// Where the selection is in `text`, kept within its characters.
    public func indices(in text: AttributedString) -> Indices {
        switch storage {
        case .end: return .insertionPoint(text.endIndex)
        case .insertionPoint(let index): return .insertionPoint(min(index, text.endIndex))
        case .range(let range):
            let lower = min(range.lowerBound, text.endIndex), upper = min(range.upperBound, text.endIndex)
            return lower == upper ? .insertionPoint(lower) : .ranges([lower..<upper])
        }
    }

    /// The attributes text typed at the selection takes.
    public func typingAttributes(in text: AttributedString) -> AttributeContainer {
        _typingAttributes ?? AttributeContainer()
    }

    /// Which side of an insertion point typed text and the caret belong to; the framework
    /// decides here.
    public func affinity(in text: AttributedString) -> TextSelectionAffinity { .automatic }

    /// The attributes of the selection: those of every run the selection covers in part or in
    /// whole, or the typing attributes at an insertion point.
    public func attributes(in text: AttributedString) -> Attributes<AttributedString> {
        switch indices(in: text) {
        case .insertionPoint:
            return Attributes(containers: [typingAttributes(in: text)])
        case .ranges(let ranges):
            var containers: [AttributeContainer] = []
            for range in ranges {
                for run in text[range].runs { containers.append(run.attributes) }
            }
            return Attributes(containers: containers)
        }
    }

    /// The attribute containers of a selection, one for each run it covers (or the typing
    /// attributes at an insertion point).
    public struct Attributes<Text>: Sequence {
        public typealias Element = AttributeContainer
        public typealias Iterator = IndexingIterator<[AttributeContainer]>
        package let containers: [AttributeContainer]

        package init(containers: [AttributeContainer]) { self.containers = containers }

        public func makeIterator() -> Iterator { containers.makeIterator() }

        /// The values one attribute takes across the selection, a run without it giving nil.
        public subscript<K: AttributedStringKey>(_ type: K.Type) -> some Sequence<K.Value?> where K.Value: Sendable {
            containers.map { $0[K.self] }
        }
    }

    /// The selection as character offsets in `text`.
    func _offsets(in text: AttributedString) -> Range<Int> {
        let characters = text.characters
        func offset(_ index: AttributedString.Index) -> Int { characters.distance(from: characters.startIndex, to: index) }
        switch indices(in: text) {
        case .insertionPoint(let index):
            let at = offset(index)
            return at..<at
        case .ranges(let ranges):
            guard let range = ranges.first else { return 0..<0 }
            return offset(range.lowerBound)..<offset(range.upperBound)
        }
    }

    /// The selection at character offsets `offsets` of `text`.
    init(_offsets offsets: Range<Int>, in text: AttributedString) {
        let characters = text.characters
        let count = characters.count
        func index(_ offset: Int) -> AttributedString.Index {
            characters.index(characters.startIndex, offsetBy: Swift.max(0, Swift.min(offset, count)))
        }
        self.init(range: index(offsets.lowerBound)..<index(offsets.upperBound))
    }
}

extension TextEditor {
    /// Creates an editor for rich text whose selection follows (and sets) `selection`. The text
    /// is edited as `init(text:)` edits it.
    public init(text: Binding<AttributedString>, selection: Binding<AttributedTextSelection>) {
        self.init(text: text)
        self.selection = Binding<TextSelection?>(
            get: {
                let styled = text.wrappedValue
                let plain = String(styled.characters)
                let offsets = selection.wrappedValue._offsets(in: styled)
                func index(_ offset: Int) -> String.Index {
                    plain.index(plain.startIndex, offsetBy: Swift.max(0, Swift.min(offset, plain.count)))
                }
                return TextSelection(range: index(offsets.lowerBound)..<index(offsets.upperBound))
            },
            set: { value in
                guard let range = value?.range else { return }
                let styled = text.wrappedValue
                let plain = String(styled.characters)
                let lower = min(range.lowerBound, plain.endIndex), upper = min(range.upperBound, plain.endIndex)
                let offsets = plain.distance(from: plain.startIndex, to: lower)..<plain.distance(from: plain.startIndex, to: upper)
                selection.wrappedValue = AttributedTextSelection(_offsets: offsets, in: styled)
            })
    }
}

// MARK: - Modifiers

/// The constraints of the formatting definition in effect, which an attributed editor applies
/// to its text's runs before it paints them.
package struct _AttributedTextFormattingConstraints: @unchecked Sendable {
    package let constrain: (inout AttributeContainer) -> Void
}

package struct AttributedTextFormattingKey: EnvironmentKey {
    package static let defaultValue: _AttributedTextFormattingConstraints? = nil
}

extension EnvironmentValues {
    package var _attributedTextFormatting: _AttributedTextFormattingConstraints? {
        get { self[AttributedTextFormattingKey.self] }
        set { self[AttributedTextFormattingKey.self] = newValue }
    }
}

/// Where the system shows controls for formatting text.
public struct TextInputFormattingControlPlacement: Sendable {
    /// A set of places for formatting controls.
    public struct Set: OptionSet, Sendable {
        public typealias Element = Set
        public typealias ArrayLiteralElement = Set
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// The bar under a window's toolbar (macOS).
        public static let accessoryBar = Set(rawValue: 1 << 0)
        /// The context and edit menus.
        public static let contextMenu = Set(rawValue: 1 << 1)
        /// The font panel (macOS).
        public static let fontPanel = Set(rawValue: 1 << 2)
        /// The shortcuts bar (iPadOS) or bottom ornament (visionOS).
        public static let inputAssistant = Set(rawValue: 1 << 3)
        public static let all: Set = [.accessoryBar, .contextMenu, .fontPanel, .inputAssistant]
        public static let `default`: Set = .all
    }
}

extension View {
    /// Applies `definition` to the rich text editors inside this view: an editor over an
    /// attributed string paints each run with the attributes the definition's constraints give it.
    nonisolated public func attributedTextFormattingDefinition<D: AttributedTextFormattingDefinition>(_ definition: D) -> some View {
        environment(\._attributedTextFormatting, _AttributedTextFormattingConstraints(constrain: { definition._constrain(&$0) }))
    }

    /// Shows or hides the system's text formatting controls at `placement`. A page's text input
    /// has none, so there is nothing to show.
    nonisolated public func textInputFormattingControlVisibility(_ visibility: Visibility, for placement: TextInputFormattingControlPlacement.Set) -> some View {
        self
    }
}

extension AttributedString {
    /// The characters at offsets `offsets` of the string's characters.
    private func _characterRange(_ offsets: Range<Int>) -> Range<AttributedString.Index> {
        let count = characters.count
        let lower = characters.index(startIndex, offsetBy: Swift.max(0, Swift.min(offsets.lowerBound, count)))
        let upper = characters.index(startIndex, offsetBy: Swift.max(0, Swift.min(offsets.upperBound, count)))
        return lower..<upper
    }

    /// Replaces the selected characters with `newContent`, attributes and all (inserts it at an
    /// insertion point), and leaves the selection an insertion point after it.
    public mutating func replaceSelection(_ selection: inout AttributedTextSelection, with newContent: some AttributedStringProtocol) {
        // Through its whole slice: Foundation on Linux makes a string from a substring, not
        // from any attributed string.
        let inserted = AttributedString(newContent[newContent.startIndex..<newContent.endIndex])
        let offsets = selection._offsets(in: self)
        replaceSubrange(_characterRange(offsets), with: inserted)
        let end = offsets.lowerBound + inserted.characters.count
        selection = AttributedTextSelection(_offsets: end..<end, in: self)
    }

    /// Replaces the selected characters with `newContent` in the attributes typed text takes:
    /// the typing attributes at an insertion point, the first selected character's otherwise.
    /// The selection is left an insertion point after the new characters.
    public mutating func replaceSelection(_ selection: inout AttributedTextSelection, withCharacters newContent: some Collection<Character>) {
        let offsets = selection._offsets(in: self)
        let attributes: AttributeContainer
        if offsets.isEmpty {
            attributes = selection.typingAttributes(in: self)
        } else {
            attributes = self[_characterRange(offsets)].runs.first?.attributes ?? AttributeContainer()
        }
        replaceSelection(&selection, with: AttributedString(String(newContent), attributes: attributes))
    }

    /// Changes the attributes of every selected run through `body`, or the typing attributes at
    /// an insertion point. The selection keeps its characters.
    public mutating func transformAttributes<E: Error>(in selection: inout AttributedTextSelection, body: (inout AttributeContainer) throws(E) -> Void) throws(E) {
        let offsets = selection._offsets(in: self)
        if offsets.isEmpty {
            var typing = selection.typingAttributes(in: self)
            try body(&typing)
            selection._typingAttributes = typing
            return
        }
        // The runs as character offsets, so each change finds its characters afresh.
        var runs: [(Range<Int>, AttributeContainer)] = []
        for run in self[_characterRange(offsets)].runs {
            let lower = characters.distance(from: startIndex, to: run.range.lowerBound)
            let upper = characters.distance(from: startIndex, to: run.range.upperBound)
            runs.append((lower..<upper, run.attributes))
        }
        for (range, attributes) in runs {
            var container = attributes
            try body(&container)
            self[_characterRange(range)].setAttributes(container)
        }
    }
}

// MARK: - Transferable text

extension AttributedTextFormatting {
    /// A transferable representation of an attributed string interpreted in a SwiftUI
    /// environment: it exports the text's characters (a browser's clipboard and drags carry
    /// plain text).
    public struct Transferable: Sendable {
        package let text: AttributedString

        /// Creates a transferable representation of `text` as interpreted in `environment`.
        public init(text: AttributedString, in environment: EnvironmentValues) {
            self.text = text
        }
    }
}

extension AttributedTextFormatting.Transferable: CoreTransferable.Transferable {
    public static var transferRepresentation: some TransferRepresentation<AttributedTextFormatting.Transferable> {
        ProxyRepresentation(exporting: { (item: AttributedTextFormatting.Transferable) in String(item.text.characters) })
    }
}
