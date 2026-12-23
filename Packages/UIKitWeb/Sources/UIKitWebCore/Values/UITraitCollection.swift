// Trait collections: the appearance and size classes a view resolves its colours against.

/// The light or dark appearance.
public enum UIUserInterfaceStyle: Int, Sendable {
    case unspecified = 0, light = 1, dark = 2
}

/// The horizontal or vertical size class.
public enum UIUserInterfaceSizeClass: Int, Sendable {
    case unspecified = 0, compact = 1, regular = 2
}

/// The device idiom.
public enum UIUserInterfaceIdiom: Int, Sendable {
    case unspecified = -1, phone = 0, pad = 1, tv = 2, carPlay = 3, mac = 5, vision = 6
}

/// The layout direction.
public enum UITraitEnvironmentLayoutDirection: Int, Sendable {
    case unspecified = -1, leftToRight = 0, rightToLeft = 1
}

/// The reading direction of the interface (`effectiveUserInterfaceLayoutDirection`).
/// The side edge where the system stands bars vertically (iPhone Duo's cover screen, iOS 27.1).
/// A browser window never does, so a page's traits read `.unspecified` unless an app sets one.
public enum UIVerticalBarEdge: Int, Sendable {
    case unspecified, leading, trailing
}

public enum UIUserInterfaceLayoutDirection: Int, Sendable {
    case leftToRight = 0, rightToLeft = 1
}

/// The contrast the interface draws with: `.high` when the person turned on Increase Contrast
/// (a browser's `prefers-contrast: more`).
public enum UIAccessibilityContrast: Int, Sendable {
    case unspecified = -1, normal = 0, high = 1
}

/// The weight text draws with: `.bold` when the person turned on Bold Text.
public enum UILegibilityWeight: Int, Sendable {
    case unspecified = -1, regular = 0, bold = 1
}

/// A Dynamic Type size, from extra small to the accessibility sizes, in UIKit's order.
public struct UIContentSizeCategory: Hashable, Sendable, RawRepresentable, Comparable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let unspecified = UIContentSizeCategory(rawValue: "_UICTContentSizeCategoryUnspecified")
    public static let extraSmall = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryXS")
    public static let small = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryS")
    public static let medium = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryM")
    public static let large = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryL")
    public static let extraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryXL")
    public static let extraExtraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryXXL")
    public static let extraExtraExtraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryXXXL")
    public static let accessibilityMedium = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryAccessibilityM")
    public static let accessibilityLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryAccessibilityL")
    public static let accessibilityExtraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryAccessibilityXL")
    public static let accessibilityExtraExtraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryAccessibilityXXL")
    public static let accessibilityExtraExtraExtraLarge = UIContentSizeCategory(rawValue: "UICTContentSizeCategoryAccessibilityXXXL")

    /// The categories from the smallest to the largest.
    public static let ordered: [UIContentSizeCategory] = [
        .extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge,
        .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge, .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge,
    ]

    /// Whether the category is one of the accessibility sizes.
    public var isAccessibilityCategory: Bool { (Self.ordered.firstIndex(of: self) ?? 0) >= 7 }

    /// The short names the recorded metrics use ("XS" … "AXXXXL"; the fixtures' spelling).
    static let shortNames = ["XS", "S", "M", "L", "XL", "XXL", "XXXL", "AXM", "AXL", "AXXL", "AXXXL", "AXXXXL"]
    var shortName: String { Self.ordered.firstIndex(of: self).map { Self.shortNames[$0] } ?? "L" }

    public static func < (lhs: UIContentSizeCategory, rhs: UIContentSizeCategory) -> Bool {
        (ordered.firstIndex(of: lhs) ?? -1) < (ordered.firstIndex(of: rhs) ?? -1)
    }
}

/// A view whose image can follow the accessibility content size categories (UIButton,
/// UIImageView). The flag is kept; images draw at their own size whatever the category.
@preconcurrency @MainActor
public protocol UIAccessibilityContentSizeCategoryImageAdjusting: AnyObject {
    var adjustsImageSizeForAccessibilityContentSizeCategory: Bool { get set }
}

/// The traits a view resolves against.
public struct UITraitCollection: Hashable, Sendable {
    public var userInterfaceStyle: UIUserInterfaceStyle = .light
    public var horizontalSizeClass: UIUserInterfaceSizeClass = .regular
    public var verticalSizeClass: UIUserInterfaceSizeClass = .regular
    public var userInterfaceIdiom: UIUserInterfaceIdiom = .pad
    public var displayScale: CGFloat = 2
    public var layoutDirection: UITraitEnvironmentLayoutDirection = .leftToRight
    public var preferredContentSizeCategory: UIContentSizeCategory = .large
    /// The edge where bars stand vertically; `.unspecified` where they run along the top and bottom.
    public var verticalBarEdge: UIVerticalBarEdge = .unspecified
    /// The contrast colours resolve against (`.high` for Increase Contrast).
    public var accessibilityContrast: UIAccessibilityContrast = .normal
    /// The weight text draws with (`.bold` for Bold Text).
    public var legibilityWeight: UILegibilityWeight = .regular
    /// The values of an app's own traits (`UITraitDefinition` types), set through overrides.
    var customTraits = _UICustomTraitValues()

    public init() {}

    /// A collection made for one trait, as UIKit's single-trait initialisers make it: every
    /// other trait unspecified, so merging it (`traitsFrom`) keeps another collection's values.
    private init(onlyOneTrait: Void) {
        self.init(allUnspecified: ())
    }

    public init(preferredContentSizeCategory: UIContentSizeCategory) {
        self.init(onlyOneTrait: ())
        self.preferredContentSizeCategory = preferredContentSizeCategory
    }

    public init(layoutDirection: UITraitEnvironmentLayoutDirection) {
        self.init(onlyOneTrait: ())
        self.layoutDirection = layoutDirection
    }

    public init(userInterfaceStyle: UIUserInterfaceStyle) {
        self.init(onlyOneTrait: ())
        self.userInterfaceStyle = userInterfaceStyle
    }

    public init(horizontalSizeClass: UIUserInterfaceSizeClass) {
        self.init(onlyOneTrait: ())
        self.horizontalSizeClass = horizontalSizeClass
    }

    public init(verticalSizeClass: UIUserInterfaceSizeClass) {
        self.init(onlyOneTrait: ())
        self.verticalSizeClass = verticalSizeClass
    }

    public init(displayScale: CGFloat) {
        self.init(onlyOneTrait: ())
        self.displayScale = displayScale
    }

    public init(accessibilityContrast: UIAccessibilityContrast) {
        self.init(onlyOneTrait: ())
        self.accessibilityContrast = accessibilityContrast
    }

    public init(legibilityWeight: UILegibilityWeight) {
        self.init(onlyOneTrait: ())
        self.legibilityWeight = legibilityWeight
    }

    /// The traits of `traits` merged in order, each specified value replacing the one before; a
    /// trait none of them specifies stays unspecified, as in UIKit.
    public init(traitsFrom traits: [UITraitCollection]) {
        var result = UITraitCollection(allUnspecified: ())
        for t in traits {
            if t.userInterfaceStyle != .unspecified { result.userInterfaceStyle = t.userInterfaceStyle }
            if t.horizontalSizeClass != .unspecified { result.horizontalSizeClass = t.horizontalSizeClass }
            if t.verticalSizeClass != .unspecified { result.verticalSizeClass = t.verticalSizeClass }
            if t.userInterfaceIdiom != .unspecified { result.userInterfaceIdiom = t.userInterfaceIdiom }
            if t.displayScale > 0 { result.displayScale = t.displayScale }
            if t.layoutDirection != .unspecified { result.layoutDirection = t.layoutDirection }
            if t.preferredContentSizeCategory != .unspecified { result.preferredContentSizeCategory = t.preferredContentSizeCategory }
            if t.verticalBarEdge != .unspecified { result.verticalBarEdge = t.verticalBarEdge }
            if t.accessibilityContrast != .unspecified { result.accessibilityContrast = t.accessibilityContrast }
            if t.legibilityWeight != .unspecified { result.legibilityWeight = t.legibilityWeight }
            result.customTraits.merge(t.customTraits)
        }
        self = result
    }

    /// The value of a trait: one of UIKit's, or an app's own (its default unless an override
    /// above set it).
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value { T.value(in: self) }

    /// A collection holding only the traits `mutations` sets (iOS 17): the rest unspecified, so
    /// merging it (`traitsFrom`, `modifyingTraits`) changes those alone.
    public init(mutations: (inout any UIMutableTraits) -> Void) {
        var traits: any UIMutableTraits = _UITraitCollectionMutation(traits: UITraitCollection(allUnspecified: ()))
        mutations(&traits)
        self = (traits as! _UITraitCollectionMutation).traits
    }

    /// A copy of these traits with `mutations` applied.
    public func modifyingTraits(_ mutations: (inout any UIMutableTraits) -> Void) -> UITraitCollection {
        var traits: any UIMutableTraits = _UITraitCollectionMutation(traits: self)
        mutations(&traits)
        return (traits as! _UITraitCollectionMutation).traits
    }

    /// Every trait unspecified, as UIKit's empty collection.
    private init(allUnspecified: Void) {
        userInterfaceStyle = .unspecified
        horizontalSizeClass = .unspecified
        verticalSizeClass = .unspecified
        userInterfaceIdiom = .unspecified
        displayScale = 0
        layoutDirection = .unspecified
        preferredContentSizeCategory = .unspecified
        verticalBarEdge = .unspecified
        accessibilityContrast = .unspecified
        legibilityWeight = .unspecified
    }

    /// The current traits, as UIKit exposes them while resolving dynamic values.
    public static var current: UITraitCollection {
        get { _current }
        set { _current = newValue }
    }
    nonisolated(unsafe) private static var _current = UITraitCollection()

    /// The traits whose change can move bars to or from a side edge: the window's size classes
    /// and its layout direction (which edge is leading).
    public static var systemTraitsAffectingVerticalBarEdge: [UITrait] {
        [UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self, UITraitLayoutDirection.self]
    }

    /// Whether the appearance differs between two collections (`traitCollectionDidChange`): the
    /// style, the contrast, or an app's own trait that declares `affectsColorAppearance`.
    public func hasDifferentColorAppearance(comparedTo other: UITraitCollection?) -> Bool {
        guard let other else { return true }
        if userInterfaceStyle != other.userInterfaceStyle || accessibilityContrast != other.accessibilityContrast { return true }
        return customTraits.colorKeys.union(other.customTraits.colorKeys).contains { !customTraits.same($0, as: other.customTraits) }
    }

    /// Runs `body` with these traits current.
    public func performAsCurrent(_ body: () -> Void) {
        let previous = Self._current
        Self._current = self
        body()
        Self._current = previous
    }
}

/// An object that carries a trait collection.
@preconcurrency @MainActor
public protocol UITraitEnvironment: AnyObject {
    var traitCollection: UITraitCollection { get }
    func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?)
}

/// The traits a view overrides for itself and its subtree (`UIView.traitOverrides`): each set
/// value replaces the inherited one.
public struct UITraitOverrides: Hashable, Sendable {
    public var userInterfaceStyle: UIUserInterfaceStyle?
    public var horizontalSizeClass: UIUserInterfaceSizeClass?
    public var verticalSizeClass: UIUserInterfaceSizeClass?
    public var layoutDirection: UITraitEnvironmentLayoutDirection?
    public var preferredContentSizeCategory: UIContentSizeCategory?
    public var displayScale: CGFloat?
    public var accessibilityContrast: UIAccessibilityContrast?
    public var legibilityWeight: UILegibilityWeight?
    /// An app's own traits set here.
    var customTraits = _UICustomTraitValues()

    public init() {}

    /// Applies the set values to `traits`.
    public func apply(to traits: inout UITraitCollection) {
        if let userInterfaceStyle { traits.userInterfaceStyle = userInterfaceStyle }
        if let horizontalSizeClass { traits.horizontalSizeClass = horizontalSizeClass }
        if let verticalSizeClass { traits.verticalSizeClass = verticalSizeClass }
        if let layoutDirection { traits.layoutDirection = layoutDirection }
        if let preferredContentSizeCategory { traits.preferredContentSizeCategory = preferredContentSizeCategory }
        if let displayScale { traits.displayScale = displayScale }
        if let accessibilityContrast { traits.accessibilityContrast = accessibilityContrast }
        if let legibilityWeight { traits.legibilityWeight = legibilityWeight }
        traits.customTraits.merge(customTraits)
    }

    /// Whether `trait` is overridden here.
    public func contains<T: UITraitDefinition>(_ trait: T.Type) -> Bool {
        if let storage = T._storage { return storage.overrides.map { self[keyPath: $0] != nil } ?? false }
        return customTraits.values[ObjectIdentifier(T.self)] != nil
    }

    /// Takes the override of `trait` away, so the inherited value shows again.
    public mutating func remove<T: UITraitDefinition>(_ trait: T.Type) {
        if let storage = T._storage { if let key = storage.overrides { self[keyPath: key] = nil }; return }
        customTraits.set(ObjectIdentifier(T.self), nil, affectsColor: T.affectsColorAppearance)
    }
}

/// Traits that can be set: a view's or view controller's `traitOverrides`, where an app's own
/// traits are set with their type (`traitOverrides[MyTrait.self] = value`), as swift-navigation
/// sets its dismiss and push actions.
public protocol UIMutableTraits {
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value { get set }
}

extension UIMutableTraits {
    /// UIKit's traits by name, as `UIMutableTraits` offers them (`traits.userInterfaceStyle = .dark`
    /// in `UITraitCollection(mutations:)` or `modifyingTraits`).
    public var userInterfaceStyle: UIUserInterfaceStyle {
        get { self[UITraitUserInterfaceStyle.self] }
        set { self[UITraitUserInterfaceStyle.self] = newValue }
    }
    public var horizontalSizeClass: UIUserInterfaceSizeClass {
        get { self[UITraitHorizontalSizeClass.self] }
        set { self[UITraitHorizontalSizeClass.self] = newValue }
    }
    public var verticalSizeClass: UIUserInterfaceSizeClass {
        get { self[UITraitVerticalSizeClass.self] }
        set { self[UITraitVerticalSizeClass.self] = newValue }
    }
    public var userInterfaceIdiom: UIUserInterfaceIdiom {
        get { self[UITraitUserInterfaceIdiom.self] }
        set { self[UITraitUserInterfaceIdiom.self] = newValue }
    }
    public var displayScale: CGFloat {
        get { self[UITraitDisplayScale.self] }
        set { self[UITraitDisplayScale.self] = newValue }
    }
    public var layoutDirection: UITraitEnvironmentLayoutDirection {
        get { self[UITraitLayoutDirection.self] }
        set { self[UITraitLayoutDirection.self] = newValue }
    }
    public var preferredContentSizeCategory: UIContentSizeCategory {
        get { self[UITraitPreferredContentSizeCategory.self] }
        set { self[UITraitPreferredContentSizeCategory.self] = newValue }
    }
    public var accessibilityContrast: UIAccessibilityContrast {
        get { self[UITraitAccessibilityContrast.self] }
        set { self[UITraitAccessibilityContrast.self] = newValue }
    }
    public var legibilityWeight: UILegibilityWeight {
        get { self[UITraitLegibilityWeight.self] }
        set { self[UITraitLegibilityWeight.self] = newValue }
    }
}

/// The traits `UITraitCollection(mutations:)` and `modifyingTraits` hand their closure: every
/// trait, UIKit's and an app's own, set in the collection.
struct _UITraitCollectionMutation: UIMutableTraits {
    var traits: UITraitCollection

    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value {
        get { T.value(in: traits) }
        set {
            if let storage = T._storage { traits[keyPath: storage.collection] = newValue; return }
            traits.customTraits.set(ObjectIdentifier(T.self), newValue, affectsColor: T.affectsColorAppearance)
        }
    }
}

extension UITraitOverrides {
    /// Takes the app's own traits set in `traits` as overrides too (a SwiftUI tree inside a
    /// UIKit one passes them on to the UIKit views it hosts).
    public mutating func _inheritCustomTraits(from traits: UITraitCollection) {
        customTraits.fill(from: traits.customTraits)
    }
}

extension UITraitOverrides: UIMutableTraits {
    /// The overridden value, else the trait's default; setting overrides it (UIKit's
    /// device idiom can't be overridden and keeps its value).
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value {
        get {
            if let storage = T._storage {
                return storage.overrides.flatMap { self[keyPath: $0] } ?? T.defaultValue
            }
            return customTraits.values[ObjectIdentifier(T.self)] as? T.Value ?? T.defaultValue
        }
        set {
            if let storage = T._storage { if let key = storage.overrides { self[keyPath: key] = newValue }; return }
            customTraits.set(ObjectIdentifier(T.self), newValue, affectsColor: T.affectsColorAppearance)
        }
    }
}

/// The values of an app's own traits, by trait type. Values compare with `==` when their type
/// is Equatable; any other value (an action holding a closure, as swift-navigation's are)
/// counts as changed only when it is set again.
public struct _UICustomTraitValues: Hashable, @unchecked Sendable {
    private(set) var values: [ObjectIdentifier: Any] = [:]
    /// When each value was set: a value that can't be compared is the same value while its
    /// stamp is, however many collections it is passed down through.
    private var stamps: [ObjectIdentifier: UInt64] = [:]
    nonisolated(unsafe) private static var nextStamp: UInt64 = 0
    /// The traits held here whose definitions declare `affectsColorAppearance`.
    private(set) var colorKeys: Set<ObjectIdentifier> = []

    mutating func set(_ key: ObjectIdentifier, _ value: Any?, affectsColor: Bool) {
        values[key] = value
        if value != nil {
            Self.nextStamp &+= 1
            stamps[key] = Self.nextStamp
            if affectsColor { colorKeys.insert(key) }
        } else {
            stamps[key] = nil
            colorKeys.remove(key)
        }
    }

    mutating func merge(_ other: _UICustomTraitValues) {
        for (key, value) in other.values { values[key] = value; stamps[key] = other.stamps[key] }
        colorKeys.formUnion(other.colorKeys)
    }

    /// Takes `other`'s values for the traits not set here, each with the stamp it was set with,
    /// so passing the same values again changes nothing.
    mutating func fill(from other: _UICustomTraitValues) {
        for (key, value) in other.values where values[key] == nil {
            values[key] = value; stamps[key] = other.stamps[key]
            if other.colorKeys.contains(key) { colorKeys.insert(key) }
        }
    }

    /// Whether `key`'s value is the same in both: by `==` when its type is Equatable, else by
    /// whether it is the value set at the same time.
    func same(_ key: ObjectIdentifier, as other: _UICustomTraitValues) -> Bool {
        switch (values[key], other.values[key]) {
        case (nil, nil): return true
        case let (mine?, theirs?):
            if mine is any Equatable { return _traitValuesEqual(mine, theirs) }
            return stamps[key] != nil && stamps[key] == other.stamps[key]
        default: return false
        }
    }

    public static func == (lhs: _UICustomTraitValues, rhs: _UICustomTraitValues) -> Bool {
        guard lhs.values.count == rhs.values.count else { return false }
        return lhs.values.keys.allSatisfy { lhs.same($0, as: rhs) }
    }

    public func hash(into hasher: inout Hasher) { hasher.combine(values.count) }
}

/// Whether two values of a trait are equal: by `==` for an Equatable type, else never.
func _traitValuesEqual(_ lhs: Any, _ rhs: Any) -> Bool {
    guard let lhs = lhs as? any Equatable else { return false }
    return lhs._isEqual(toTraitValue: rhs)
}

extension Equatable {
    fileprivate func _isEqual(toTraitValue other: Any) -> Bool { (other as? Self) == self }
}

// MARK: - Trait change observation (iOS 17: `registerForTraitChanges`)

/// A trait: one of UIKit's (the appearance, the size classes and the rest) or an app's own,
/// which declares its default and is set through `traitOverrides` (iOS 17's custom traits).
public protocol UITraitDefinition {
    associatedtype Value = Self
    /// The value when nothing above overrides it.
    static var defaultValue: Value { get }
    static var identifier: String { get }
    static var name: String { get }
    static var affectsColorAppearance: Bool { get }
    /// Where a collection and overrides keep one of UIKit's traits; nil for an app's own.
    static var _storage: _UITraitStorage<Value>? { get }
}

/// Where one of UIKit's traits lives in a collection and in overrides.
public struct _UITraitStorage<Value> {
    let collection: WritableKeyPath<UITraitCollection, Value>
    let overrides: WritableKeyPath<UITraitOverrides, Value?>?
}

extension UITraitDefinition {
    public static var identifier: String { String(reflecting: Self.self) }
    public static var name: String { String(describing: Self.self) }
    public static var affectsColorAppearance: Bool { false }
    public static var _storage: _UITraitStorage<Value>? { nil }

    /// The trait's value in `traits`.
    public static func value(in traits: UITraitCollection) -> Value {
        if let storage = _storage { return traits[keyPath: storage.collection] }
        return traits.customTraits.values[ObjectIdentifier(Self.self)] as? Value ?? defaultValue
    }
}
public typealias UITrait = any UITraitDefinition.Type

public enum UITraitUserInterfaceStyle: UITraitDefinition {
    public static var defaultValue: UIUserInterfaceStyle { .unspecified }
    public static var affectsColorAppearance: Bool { true }
    public static var _storage: _UITraitStorage<UIUserInterfaceStyle>? { _UITraitStorage(collection: \.userInterfaceStyle, overrides: \.userInterfaceStyle) }
}
public enum UITraitHorizontalSizeClass: UITraitDefinition {
    public static var defaultValue: UIUserInterfaceSizeClass { .unspecified }
    public static var _storage: _UITraitStorage<UIUserInterfaceSizeClass>? { _UITraitStorage(collection: \.horizontalSizeClass, overrides: \.horizontalSizeClass) }
}
public enum UITraitVerticalSizeClass: UITraitDefinition {
    public static var defaultValue: UIUserInterfaceSizeClass { .unspecified }
    public static var _storage: _UITraitStorage<UIUserInterfaceSizeClass>? { _UITraitStorage(collection: \.verticalSizeClass, overrides: \.verticalSizeClass) }
}
public enum UITraitUserInterfaceIdiom: UITraitDefinition {
    public static var defaultValue: UIUserInterfaceIdiom { .unspecified }
    public static var _storage: _UITraitStorage<UIUserInterfaceIdiom>? { _UITraitStorage(collection: \.userInterfaceIdiom, overrides: nil) }
}
public enum UITraitDisplayScale: UITraitDefinition {
    public static var defaultValue: CGFloat { 0 }
    public static var _storage: _UITraitStorage<CGFloat>? { _UITraitStorage(collection: \.displayScale, overrides: \.displayScale) }
}
public enum UITraitLayoutDirection: UITraitDefinition {
    public static var defaultValue: UITraitEnvironmentLayoutDirection { .unspecified }
    public static var _storage: _UITraitStorage<UITraitEnvironmentLayoutDirection>? { _UITraitStorage(collection: \.layoutDirection, overrides: \.layoutDirection) }
}
public enum UITraitPreferredContentSizeCategory: UITraitDefinition {
    public static var defaultValue: UIContentSizeCategory { .unspecified }
    public static var _storage: _UITraitStorage<UIContentSizeCategory>? { _UITraitStorage(collection: \.preferredContentSizeCategory, overrides: \.preferredContentSizeCategory) }
}
public enum UITraitAccessibilityContrast: UITraitDefinition {
    public static var defaultValue: UIAccessibilityContrast { .unspecified }
    public static var affectsColorAppearance: Bool { true }
    public static var _storage: _UITraitStorage<UIAccessibilityContrast>? { _UITraitStorage(collection: \.accessibilityContrast, overrides: \.accessibilityContrast) }
}
public enum UITraitLegibilityWeight: UITraitDefinition {
    public static var defaultValue: UILegibilityWeight { .unspecified }
    public static var _storage: _UITraitStorage<UILegibilityWeight>? { _UITraitStorage(collection: \.legibilityWeight, overrides: \.legibilityWeight) }
}

extension UITraitCollection {
    /// Whether any of `traits` differs between this collection and `other`.
    func differs(from other: UITraitCollection?, in traits: [UITrait]) -> Bool {
        guard let other else { return true }
        return traits.contains { trait in Self.changed(trait, from: other, to: self) }
    }

    private static func changed(_ trait: UITrait, from a: UITraitCollection, to b: UITraitCollection) -> Bool {
        func check<T: UITraitDefinition>(_ type: T.Type) -> Bool {
            guard T._storage == nil else { return !_traitValuesEqual(T.value(in: a), T.value(in: b)) }
            // An app's trait changed when it was set or cleared, or set to another value.
            return !a.customTraits.same(ObjectIdentifier(T.self), as: b.customTraits)
        }
        return check(trait)
    }
}

/// The token a registration returns, for `unregisterForTraitChanges`.
public final class UITraitChangeRegistration: Hashable, @unchecked Sendable {
    public static func == (lhs: UITraitChangeRegistration, rhs: UITraitChangeRegistration) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// A registered observer: the traits it watches and what to call (an implementation detail
/// `UITraitChangeObservable` stores on its adopters).
@preconcurrency @MainActor
public struct TraitChangeObserver {
    let registration: UITraitChangeRegistration
    let traits: [UITrait]
    let handler: @MainActor (UITraitCollection) -> Void
}

/// An object whose trait changes can be observed with handlers (views and view controllers).
@preconcurrency @MainActor
public protocol UITraitChangeObservable: AnyObject {
    var traitChangeObservers: [TraitChangeObserver] { get set }
    var traitCollection: UITraitCollection { get }
}

extension UITraitChangeObservable {
    /// Calls `handler` with this object and its traits whenever one of `traits` changes.
    @discardableResult
    public func registerForTraitChanges(_ traits: [UITrait], handler: @escaping @MainActor (Self, UITraitCollection) -> Void) -> UITraitChangeRegistration {
        let registration = UITraitChangeRegistration()
        traitChangeObservers.append(TraitChangeObserver(registration: registration, traits: traits) { [weak self] previous in
            guard let self else { return }
            handler(self, previous)
        })
        return registration
    }

    /// Calls `handler` with this object, as the environment type the handler names, whenever one
    /// of `traits` changes: UIKit's generic form, which a handler written in a class's own methods
    /// as `{ (self: Self, previous: UITraitCollection) in ... }` takes (CriticalMaps' rider
    /// annotations). The handler runs only while this object is of that type.
    @discardableResult
    public func registerForTraitChanges<TraitEnvironment: UITraitEnvironment>(_ traits: [UITrait], handler: @escaping @MainActor (TraitEnvironment, UITraitCollection) -> Void) -> UITraitChangeRegistration {
        let registration = UITraitChangeRegistration()
        traitChangeObservers.append(TraitChangeObserver(registration: registration, traits: traits) { [weak self] previous in
            guard let environment = self as? TraitEnvironment else { return }
            handler(environment, previous)
        })
        return registration
    }

    /// Calls `action` on `target` (or this object) whenever one of `traits` changes.
    @discardableResult
    public func registerForTraitChanges(_ traits: [UITrait], target: AnyObject? = nil, action: @escaping @MainActor (AnyObject, UITraitCollection) -> Void) -> UITraitChangeRegistration {
        let registration = UITraitChangeRegistration()
        let target = target ?? self
        traitChangeObservers.append(TraitChangeObserver(registration: registration, traits: traits) { [weak target] previous in
            guard let target else { return }
            action(target, previous)
        })
        return registration
    }

    public func unregisterForTraitChanges(_ registration: UITraitChangeRegistration) {
        traitChangeObservers.removeAll { $0.registration == registration }
    }

    /// Runs the observers whose traits differ from `previous`.
    func notifyTraitObservers(previous: UITraitCollection?) {
        guard !traitChangeObservers.isEmpty else { return }
        let current = traitCollection
        for observer in traitChangeObservers where current.differs(from: previous, in: observer.traits) { observer.handler(previous ?? current) }
    }
}
