// Focused values (Docs/elements/Focus.md): `focusedValue` publishes a value from the focused
// view's subtree, `focusedSceneValue` from anywhere; `@FocusedValue` and `@FocusedBinding`
// read them, following keyboard focus.

import Observation
import WebCombine

/// A protocol for identifier types used when publishing and observing focused values.
public protocol FocusedValueKey {
    associatedtype Value
}

/// A collection of state exported by the focused view and its ancestors.
public struct FocusedValues {
    package var values: [ObjectIdentifier: Any] = [:]

    public init() {}

    public subscript<K: FocusedValueKey>(key: K.Type) -> K.Value? {
        get { values[ObjectIdentifier(key)] as? K.Value }
        set { values[ObjectIdentifier(key)] = newValue }
    }

    /// The observable object of a type that a view published with `focusedValue(_:)` or
    /// `focusedSceneValue(_:)`.
    package subscript<T: AnyObject & Observable>(objectType objectType: T.Type) -> T? {
        get { values[ObjectIdentifier(objectType)] as? T }
        set { values[ObjectIdentifier(objectType)] = newValue }
    }

    /// The observable object of a type that a view published with `focusedObject(_:)` or
    /// `focusedSceneObject(_:)`.
    package subscript<T: ObservableObject>(observableObject objectType: T.Type) -> T? {
        get { values[ObjectIdentifier(objectType)] as? T }
        set { values[ObjectIdentifier(objectType)] = newValue }
    }
}

extension FocusedValues: Equatable {
    /// Equal when both hold the same keys with equal values: hashable values compare by value,
    /// objects by identity.
    public static func == (lhs: FocusedValues, rhs: FocusedValues) -> Bool {
        guard lhs.values.count == rhs.values.count else { return false }
        for (key, left) in lhs.values {
            guard let right = rhs.values[key] else { return false }
            if let a = left as? AnyHashable, let b = right as? AnyHashable {
                if a != b { return false }
            } else if type(of: left) is AnyClass, type(of: right) is AnyClass {
                if (left as AnyObject) !== (right as AnyObject) { return false }
            } else {
                return false
            }
        }
        return true
    }
}

/// A property wrapper for observing values from the focused view or one of its ancestors.
@propertyWrapper
public struct FocusedValue<Value>: DynamicProperty {
    package let read: (FocusedValues) -> Value?
    package var resolved: Value?

    public init(_ keyPath: KeyPath<FocusedValues, Value?>) {
        read = { $0[keyPath: keyPath] }
    }

    public var wrappedValue: Value? { resolved }

    @MainActor public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        node.runtime.registerFocusedValueObserver(node)
        resolved = read(node.runtime.focusedValues)
    }
}

extension FocusedValue where Value: AnyObject & Observable {
    /// Reads the observable object of this type that the focused view, one of its ancestors or
    /// the scene published (`focusedValue(_:)`, `focusedSceneValue(_:)`).
    public init(_ objectType: Value.Type) {
        read = { $0[objectType: objectType] }
    }
}

/// A property wrapper for observing an observable object that the focused view, one of its
/// ancestors or the scene published (`focusedObject(_:)`, `focusedSceneObject(_:)`). The view
/// updates when the object changes.
@MainActor @preconcurrency
@propertyWrapper
public struct FocusedObject<ObjectType: ObservableObject>: DynamicProperty {
    package var object: ObjectType?

    public init() {}

    /// The focused object, or nil when nothing focused published one.
    public var wrappedValue: ObjectType? { object }

    /// A projection that creates bindings to the focused object's properties.
    public var projectedValue: Wrapper? { object.map { Wrapper(object: $0) } }

    /// Creates bindings to the properties of a focused object.
    @dynamicMemberLookup
    public struct Wrapper {
        package let object: ObjectType

        package init(object: ObjectType) { self.object = object }

        public subscript<T>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, T>) -> Binding<T> {
            let object = self.object
            return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }

    @MainActor public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        node.runtime.registerFocusedValueObserver(node)
        object = node.runtime.focusedValues[observableObject: ObjectType.self]
        guard let object else { return }
        let subscription = (slot as? _ObjectSubscription) ?? _ObjectSubscription()
        slot = subscription
        subscription.observe(object, from: node)
    }
}

/// A convenience wrapper for a focused `Binding`: reads and writes the bound value.
@propertyWrapper
public struct FocusedBinding<Value>: DynamicProperty {
    package let keyPath: KeyPath<FocusedValues, Binding<Value>?>
    package var binding: Binding<Value>?

    public init(_ keyPath: KeyPath<FocusedValues, Binding<Value>?>) {
        self.keyPath = keyPath
    }

    public var wrappedValue: Value? {
        get { binding?.wrappedValue }
        nonmutating set { if let newValue { binding?.wrappedValue = newValue } }
    }

    /// A binding to the optional value (nil while nothing is focused).
    public var projectedValue: Binding<Value?> {
        let binding = binding
        return Binding(get: { binding?.wrappedValue }, set: { if let value = $0 { binding?.wrappedValue = value } })
    }

    @MainActor public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        node.runtime.registerFocusedValueObserver(node)
        binding = node.runtime.focusedValues[keyPath: keyPath]
    }
}

/// `focusedValue` and `focusedSceneValue`: a writer the runtime applies while composing the
/// focused values (a class so the runtime's field reflection ignores it).
public final class _FocusedValueWriter {
    package let write: (inout FocusedValues) -> Void
    package init(_ write: @escaping (inout FocusedValues) -> Void) { self.write = write }
}

public struct _FocusedValueModifier {
    package let writer: _FocusedValueWriter
    /// Scene values apply whatever has focus; view values only when focus is in the subtree.
    package let scene: Bool
    package init(writer: _FocusedValueWriter, scene: Bool) {
        self.writer = writer
        self.scene = scene
    }
}

extension _FocusedValueModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        FocusedValueNode(context)
    }
}

extension View {
    /// Modifies this view by injecting a value that you provide for use by other views whose
    /// state depends on the focused view hierarchy.
    nonisolated public func focusedValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[keyPath: keyPath] = value }, scene: false))
    }

    /// Sets the focused value for the key path to an optional value: nil clears it.
    nonisolated public func focusedValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[keyPath: keyPath] = value }, scene: false))
    }

    /// Modifies this view by injecting a value that applies while the scene is focused, whatever
    /// view has focus.
    nonisolated public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[keyPath: keyPath] = value }, scene: true))
    }

    nonisolated public func focusedSceneValue<T>(_ keyPath: WritableKeyPath<FocusedValues, T?>, _ value: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[keyPath: keyPath] = value }, scene: true))
    }

    /// Publishes an observable object for `@FocusedValue(T.self)` while focus is in this view.
    nonisolated public func focusedValue<T: AnyObject & Observable>(_ object: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[objectType: T.self] = object }, scene: false))
    }

    /// Publishes an optional observable object for `@FocusedValue(T.self)`: nil clears it.
    nonisolated public func focusedValue<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[objectType: T.self] = object }, scene: false))
    }

    /// Publishes an observable object for `@FocusedValue(T.self)` while the scene is focused,
    /// whatever view has focus.
    nonisolated public func focusedSceneValue<T: AnyObject & Observable>(_ object: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[objectType: T.self] = object }, scene: true))
    }

    /// Publishes an observable object for `@FocusedObject` while focus is in this view.
    nonisolated public func focusedObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[observableObject: T.self] = object }, scene: false))
    }

    /// Publishes an optional observable object for `@FocusedObject`: nil clears it.
    nonisolated public func focusedObject<T: ObservableObject>(_ object: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[observableObject: T.self] = object }, scene: false))
    }

    /// Publishes an observable object for `@FocusedObject` while the scene is focused, whatever
    /// view has focus.
    nonisolated public func focusedSceneObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[observableObject: T.self] = object }, scene: true))
    }

    /// Publishes an optional observable object for the scene: nil clears it.
    nonisolated public func focusedSceneObject<T: ObservableObject>(_ object: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[observableObject: T.self] = object }, scene: true))
    }

    /// Publishes an optional observable object for the scene: nil clears it.
    nonisolated public func focusedSceneValue<T: AnyObject & Observable>(_ object: T?) -> some View {
        modifier(_FocusedValueModifier(writer: _FocusedValueWriter { $0[objectType: T.self] = object }, scene: true))
    }
}
