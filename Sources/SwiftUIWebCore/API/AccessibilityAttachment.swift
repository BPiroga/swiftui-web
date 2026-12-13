// The rest of SwiftUI's accessibility surface: the chained `ModifiedContent` forms (one
// attachment per view, as in SwiftUI), the `isEnabled:` forms, and the newer modifiers and
// types (direct touch, zoom and scroll actions, labeled pairs, action categories, custom content
// keys, the technologies a focus state follows). See `Docs/elements/Accessibility.md`.

// MARK: - Types

/// A category that groups an element's custom actions (the host lists them in one list, so the
/// category names them but does not split them).
public struct AccessibilityActionCategory: Equatable, Sendable {
    package let name: String
    package init(name: String) { self.name = name }
    /// The category of actions with no category of their own.
    public static let `default` = AccessibilityActionCategory(name: "default")
    /// The category of editing actions.
    public static let edit = AccessibilityActionCategory(name: "edit")
    public init(_ name: Text) { self.name = name.resolvedString }
    public init(_ nameKey: LocalizedStringKey) { self.name = Text(nameKey).resolvedString }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ name: S) { self.name = String(name) }
}

extension AccessibilityActionKind {
    /// An action kind with a name of its own: a custom action called `name`.
    public init(named name: Text) { self.init(name: name.resolvedString) }
}

/// Options for a direct touch area (`accessibilityDirectTouch`).
public struct AccessibilityDirectTouchOptions: OptionSet, Sendable {
    public typealias Element = AccessibilityDirectTouchOptions
    public typealias ArrayLiteralElement = AccessibilityDirectTouchOptions
    public typealias RawValue = Int
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// The area speaks no description when touched.
    public static let silentOnTouch = AccessibilityDirectTouchOptions(rawValue: 1 << 0)
    /// Touches reach the area only once the user activates it.
    public static let requiresActivation = AccessibilityDirectTouchOptions(rawValue: 1 << 1)
}

/// The assistive technologies an `AccessibilityFocusState` follows.
public struct AccessibilityTechnologies: SetAlgebra, Sendable {
    public typealias Element = AccessibilityTechnologies
    public typealias ArrayLiteralElement = AccessibilityTechnologies
    package var bits: UInt8
    package init(bits: UInt8) { self.bits = bits }

    /// VoiceOver (on the page, any screen reader reading the semantics overlay).
    public static var voiceOver: AccessibilityTechnologies { AccessibilityTechnologies(bits: 1 << 0) }
    /// Switch Control.
    public static var switchControl: AccessibilityTechnologies { AccessibilityTechnologies(bits: 1 << 1) }

    public init() { bits = 0 }
    public static func == (lhs: AccessibilityTechnologies, rhs: AccessibilityTechnologies) -> Bool { lhs.bits == rhs.bits }
    public func contains(_ member: AccessibilityTechnologies) -> Bool { bits & member.bits == member.bits }
    public func union(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies { AccessibilityTechnologies(bits: bits | other.bits) }
    public func intersection(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies { AccessibilityTechnologies(bits: bits & other.bits) }
    public func symmetricDifference(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies { AccessibilityTechnologies(bits: bits ^ other.bits) }
    @discardableResult
    public mutating func insert(_ newMember: AccessibilityTechnologies) -> (inserted: Bool, memberAfterInsert: AccessibilityTechnologies) {
        if contains(newMember) { return (false, newMember) }
        bits |= newMember.bits
        return (true, newMember)
    }
    @discardableResult
    public mutating func remove(_ member: AccessibilityTechnologies) -> AccessibilityTechnologies? {
        let removed = intersection(member)
        bits &= ~member.bits
        return removed.bits == 0 ? nil : removed
    }
    @discardableResult
    public mutating func update(with newMember: AccessibilityTechnologies) -> AccessibilityTechnologies? {
        let existing = intersection(newMember)
        bits |= newMember.bits
        return existing.bits == 0 ? nil : existing
    }
    public mutating func formUnion(_ other: AccessibilityTechnologies) { bits |= other.bits }
    public mutating func formIntersection(_ other: AccessibilityTechnologies) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: AccessibilityTechnologies) { bits ^= other.bits }
}

/// The role of a view in a labeled pair (`accessibilityLabeledPair`).
public enum AccessibilityLabeledPairRole: Hashable, Sendable {
    /// The view that labels the pair.
    case label
    /// The view the label describes.
    case content
}

/// A zoom gesture assistive technology performed on an element (`accessibilityZoomAction`).
public struct AccessibilityZoomGestureAction {
    /// Whether the gesture zooms in or out.
    public enum Direction: Hashable, Sendable {
        case zoomIn, zoomOut
    }
    /// The direction of the zoom.
    public let direction: Direction
    /// Where in the element the zoom centres, in unit coordinates (the element's centre: the
    /// actions the host lists carry no point).
    public let location: UnitPoint
    /// Where in the element the zoom centres, in the element's coordinates (its origin here).
    public let point: CGPoint
    package init(direction: Direction, location: UnitPoint, point: CGPoint) {
        self.direction = direction
        self.location = location
        self.point = point
    }
}

/// A key for custom content: its label, and an id that names it whatever the label's language.
public struct AccessibilityCustomContentKey: Equatable {
    package let label: String
    package let id: String
    public init(_ label: Text, id: String) {
        self.label = label.resolvedString
        self.id = id
    }
    public init(_ labelKey: LocalizedStringKey, id: String) { self.init(Text(labelKey), id: id) }
    /// A key whose id is the label's key.
    public init(_ labelKey: LocalizedStringKey) { self.init(Text(labelKey), id: labelKey.key) }
}

extension AccessibilityHeadingLevel: RawRepresentable {
    public typealias RawValue = UInt
    /// The level for a raw value from 0 (unspecified) to 6.
    public init?(rawValue: UInt) {
        guard rawValue <= 6 else { return nil }
        self.init(level: Int(rawValue))
    }
    public var rawValue: UInt { UInt(level) }
}

extension AccessibilitySystemRotor {
    /// The rotor of links, or of the links already visited.
    public static func links(visited: Bool) -> AccessibilitySystemRotor { visited ? .visitedLinks : .links }
}

extension AccessibilityFocusState {
    /// A focus state that follows the given technologies (one focus here: the overlay's).
    public init(for technologies: AccessibilityTechnologies) where Value == Bool { self.init() }
    public init<T: Hashable>(for technologies: AccessibilityTechnologies) where Value == T? { self.init() }
}

extension AccessibilityRotorContentBuilder {
    public static func buildIf(_ component: (any AccessibilityRotorContent)?) -> any AccessibilityRotorContent {
        component ?? _RotorEntries(_rotorEntries: [])
    }
}

extension AccessibilityRotorEntry {
    /// An entry over a text range in the element with `id` (the entry points at the element).
    public init(_ label: Text, id: ID, textRange: Range<String.Index>, prepare: @escaping @MainActor () -> Void = {}) {
        self.init(label, id: id, in: nil, prepare: prepare)
    }
    public init(_ label: Text, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>?, prepare: @escaping @MainActor () -> Void = {}) {
        self.init(label, id: id, in: namespace, prepare: prepare)
    }
    public init(_ labelKey: LocalizedStringKey, _ id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>?, prepare: @escaping @MainActor () -> Void = {}) {
        self.init(Text(labelKey), id: id, in: namespace, prepare: prepare)
    }
    @_disfavoredOverload
    public init<L: StringProtocol>(_ label: L, _ id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>?, prepare: @escaping @MainActor () -> Void = {}) {
        self.init(Text(String(label)), id: id, in: namespace, prepare: prepare)
    }
}

package struct AccessibilityQuickActionsEnabledKey: EnvironmentKey { package static let defaultValue = false }
package struct AccessibilityShowBordersKey: EnvironmentKey { package static let defaultValue = false }

extension EnvironmentValues {
    /// Whether Quick Actions are on (never on the page).
    public var accessibilityQuickActionsEnabled: Bool { self[AccessibilityQuickActionsEnabledKey.self] }
    /// Whether the system draws borders around buttons (never on the page).
    public var accessibilityShowBorders: Bool { self[AccessibilityShowBordersKey.self] }
}

// MARK: - New modifiers

/// The actions a zoom or scroll handler becomes: custom actions named for their direction.
nonisolated private func _zoomActions(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> [_AccessibilityAction] {
    let directions: [(AccessibilityZoomGestureAction.Direction, String)] = [(.zoomIn, "Zoom In"), (.zoomOut, "Zoom Out")]
    return directions.map { pair in
        let direction = pair.0
        return _AccessibilityAction(kind: .named(pair.1), run: { handler(AccessibilityZoomGestureAction(direction: direction, location: .center, point: .zero)) })
    }
}

nonisolated private func _scrollActions(_ handler: @escaping (Edge) -> Void) -> [_AccessibilityAction] {
    let edges: [(Edge, String)] = [(.top, "Scroll Up"), (.bottom, "Scroll Down"), (.leading, "Scroll Left"), (.trailing, "Scroll Right")]
    return edges.map { pair in
        let edge = pair.0
        return _AccessibilityAction(kind: .named(pair.1), run: { handler(edge) })
    }
}

extension View {
    /// The `isEnabled:` forms: the attribute applies only while `isEnabled` holds.
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.label = label.resolvedString } }
    }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityLabel(Text(labelKey), isEnabled: isEnabled)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.label = String(label) } }
    }

    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.hint = hint.resolvedString } }
    }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(Text(hintKey), isEnabled: isEnabled)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.hint = String(hint) } }
    }

    nonisolated public func accessibilityValue(_ value: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.value = value.resolvedString } }
    }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(valueKey), isEnabled: isEnabled)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.value = String(value) } }
    }

    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.identifier = identifier } }
    }

    nonisolated public func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isEnabled { $0.hidden = hidden } }
    }

    /// Accepted, as the forms without `isEnabled:`.
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }

    /// Accepted: activating an element on the page activates it whole, wherever it is touched.
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }

    /// Accepted: the overlay has no assistive drag and drop to offer the points to.
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }

    /// Makes the view a direct touch area: the element allows direct interaction, so touches
    /// pass through to the view (the overlay's pointer events reach it already).
    nonisolated public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { if isDirectTouchArea { $0.addedTraits = .allowsDirectInteraction } }
    }

    /// Adds Zoom In and Zoom Out custom actions that run `handler` with the direction.
    nonisolated public func accessibilityZoomAction(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { $0.actions = _zoomActions(handler) }
    }

    /// Adds Scroll Up, Down, Left and Right custom actions that run `handler` with the edge they
    /// scroll towards (top, bottom, leading, trailing).
    nonisolated public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { $0.actions = _scrollActions(handler) }
    }

    /// Accepted: the overlay announces no scroll status.
    nonisolated public func accessibilityScrollStatus(_ status: Text, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    nonisolated public func accessibilityScrollStatus(_ statusKey: LocalizedStringKey, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus<S: StringProtocol>(_ status: S, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }

    /// Accepted: the overlay reads every kind of text as plain text.
    nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _accessibilityChange { _ in } }

    /// Adds custom content under a key (the key's label names it).
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContentImportance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { $0.customContent = [value.map { _AccessibilityCustomContent(label: key.label, value: $0.resolvedString, id: key.id) } ?? _AccessibilityCustomContent(id: key.id, text: nil)] }
    }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContentImportance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityCustomContent(key, Text(valueKey), importance: importance)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContentImportance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        _accessibilityChange { $0.customContent = [.init(label: key.label, value: String(value), id: key.id)] }
    }

    /// Adds custom actions from the buttons in `content`, in a category (the host lists every
    /// category's actions together).
    nonisolated public func accessibilityActions<Content: View>(category: AccessibilityActionCategory, @ViewBuilder _ content: () -> Content) -> some View {
        accessibilityActions(content)
    }

    /// Accepted: the overlay reads a label and its content as neighbours, which they are.
    nonisolated public func accessibilityLabeledPair<ID: Hashable>(role: AccessibilityLabeledPairRole, id: ID, in namespace: Namespace.ID) -> some View { self }
    /// Accepted: the overlay keeps its elements in layout order, linked or not.
    nonisolated public func accessibilityLinkedGroup<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { self }

    /// Accepted: assistive focus starts on the first element, as the page's focus does.
    nonisolated public func accessibilityDefaultFocus<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, _ value: Value) -> some View { self }

    /// Labels the view from `content`, which gets the view as a placeholder: a `Text` (or a
    /// `Label`) becomes the label; other content keeps the view's own.
    public func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        let label = _staticText(of: content(PlaceholderContentView(self)))
        return _accessibilityChange { $0.label = label }
    }

    /// Adds a rotor of `entries`, each pointing at the view marked with its `entryID`.
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ rotorLabel: Text, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        _accessibilityChange { $0.rotors = [_AccessibilityRotor(label: rotorLabel.resolvedString, entries: _keyedRotorEntries(entries, entryID, entryLabel))] }
    }
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ rotorLabelKey: LocalizedStringKey, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        accessibilityRotor(Text(rotorLabelKey), entries: entries, entryID: entryID, entryLabel: entryLabel)
    }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol, EntryModel, ID: Hashable>(_ rotorLabel: L, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        accessibilityRotor(Text(String(rotorLabel)), entries: entries, entryID: entryID, entryLabel: entryLabel)
    }
    nonisolated public func accessibilityRotor<EntryModel, ID: Hashable>(_ systemRotor: AccessibilitySystemRotor, entries: [EntryModel], entryID: KeyPath<EntryModel, ID>, entryLabel: KeyPath<EntryModel, String>) -> some View {
        _accessibilityChange { $0.rotors = [_AccessibilityRotor(label: systemRotor.name, entries: _keyedRotorEntries(entries, entryID, entryLabel))] }
    }

    /// Accepted: text ranges point into text the overlay reads as one element.
    nonisolated public func accessibilityRotor(_ label: Text, textRanges: [Range<String.Index>]) -> some View { self }
    nonisolated public func accessibilityRotor(_ labelKey: LocalizedStringKey, textRanges: [Range<String.Index>]) -> some View { self }
    @_disfavoredOverload
    nonisolated public func accessibilityRotor<L: StringProtocol>(_ label: L, textRanges: [Range<String.Index>]) -> some View { self }
    nonisolated public func accessibilityRotor(_ systemRotor: AccessibilitySystemRotor, textRanges: [Range<String.Index>]) -> some View { self }
}

nonisolated private func _keyedRotorEntries<EntryModel, ID: Hashable>(_ entries: [EntryModel], _ entryID: KeyPath<EntryModel, ID>, _ entryLabel: KeyPath<EntryModel, String>) -> [_AccessibilityRotor.Entry] {
    entries.map { .init(label: $0[keyPath: entryLabel], id: AnyHashable($0[keyPath: entryID]), namespace: nil, prepare: nil) }
}

// MARK: - Chained forms

/// A chained accessibility modifier adds its attributes to the view's attachment: the earlier
/// modifier's answer wins, actions and content accumulate in order, as when they nest.
extension ModifiedContent where Content: View, Modifier == AccessibilityAttachmentModifier {
    nonisolated private func _merged(_ outer: ModifiedContent<Content, AccessibilityAttachmentModifier>) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        ModifiedContent(content: content, modifier: AccessibilityAttachmentModifier(modifier.attributes.merged(over: outer.modifier.attributes)))
    }

    nonisolated public func accessibilityLabel(_ label: Text) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(label)) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(labelKey)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(label)) }
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(label, isEnabled: isEnabled)) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(labelKey, isEnabled: isEnabled)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityLabel(label, isEnabled: isEnabled)) }

    nonisolated public func accessibilityHint(_ hint: Text) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hint)) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hintKey)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hint)) }
    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hint, isEnabled: isEnabled)) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hintKey, isEnabled: isEnabled)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHint(hint, isEnabled: isEnabled)) }

    nonisolated public func accessibilityValue(_ value: Text) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(value)) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(valueKey)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(value)) }
    nonisolated public func accessibilityValue(_ value: Text, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(value, isEnabled: isEnabled)) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(valueKey, isEnabled: isEnabled)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityValue(value, isEnabled: isEnabled)) }

    nonisolated public func accessibilityIdentifier(_ identifier: String) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityIdentifier(identifier)) }
    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityIdentifier(identifier, isEnabled: isEnabled)) }

    nonisolated public func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHidden(hidden)) }
    nonisolated public func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHidden(hidden, isEnabled: isEnabled)) }

    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text]) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey]) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }

    nonisolated public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityAddTraits(traits)) }
    nonisolated public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityRemoveTraits(traits)) }
    nonisolated public func accessibilitySortPriority(_ sortPriority: Double) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilitySortPriority(sortPriority)) }
    nonisolated public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { _merged(content.accessibilityHeading(level)) }

    nonisolated public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityAction(actionKind, handler))
    }
    nonisolated public func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityAction(named: name, handler))
    }
    nonisolated public func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityAction(named: nameKey, handler))
    }
    @_disfavoredOverload
    nonisolated public func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityAction(named: name, handler))
    }
    nonisolated public func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityAdjustableAction(handler))
    }
    nonisolated public func accessibilityZoomAction(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityZoomAction(handler))
    }
    nonisolated public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityScrollAction(handler))
    }
    nonisolated public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityDirectTouch(isDirectTouchArea, options: options))
    }

    nonisolated public func accessibilityCustomContent(_ label: Text, _ value: Text, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(label, value, importance: importance))
    }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(labelKey, value, importance: importance))
    }
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(labelKey, value, importance: importance))
    }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<L: StringProtocol, V: StringProtocol>(_ label: L, _ value: V, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(label, value, importance: importance))
    }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(key, value, importance: importance))
    }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(key, valueKey, importance: importance))
    }
    @_disfavoredOverload
    nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContentImportance = .default) -> ModifiedContent<Content, AccessibilityAttachmentModifier> {
        _merged(content.accessibilityCustomContent(key, value, importance: importance))
    }

    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: UnitPoint, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityScrollStatus(_ status: Text, isEnabled: Bool = true) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityScrollStatus(_ statusKey: LocalizedStringKey, isEnabled: Bool = true) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus<S: StringProtocol>(_ status: S, isEnabled: Bool = true) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
    nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> ModifiedContent<Content, AccessibilityAttachmentModifier> { self }
}

// MARK: - Tabs

/// A type-erased tab: any tab content with the same selection value.
public struct AnyTabContent<Value: Hashable>: TabContent {
    public typealias TabValue = Value
    nonisolated(unsafe) package let content: AnyView
    nonisolated public init<C: TabContent>(_ content: C) where C.TabValue == Value { self.content = AnyView(content) }
    public var body: some View { content }
}

extension TabContent {
    /// Accepted: the page's tab bar names each tab by its label.
    public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool) -> some TabContent<TabValue> { self }
    @_disfavoredOverload
    public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> some TabContent<TabValue> { self }
    @_disfavoredOverload
    public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityValue(_ value: Text, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> some TabContent<TabValue> { self }
    @_disfavoredOverload
    public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> some TabContent<TabValue> { self }
    public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> some TabContent<TabValue> { self }
    @_disfavoredOverload
    public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> some TabContent<TabValue> { self }
}
