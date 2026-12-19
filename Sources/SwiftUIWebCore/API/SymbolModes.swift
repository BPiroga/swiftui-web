#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// How a symbol image fills its layers: with a solid colour or an axial gradient. Stored; the
/// stand-in glyph fills flat either way.
public struct SymbolColorRenderingMode: Equatable, Sendable {
    package let tag: UInt8
    /// Each layer is filled with a solid colour.
    public static let flat = SymbolColorRenderingMode(tag: 0)
    /// Each layer is filled with an axial gradient.
    public static let gradient = SymbolColorRenderingMode(tag: 1)
}

/// How a variable symbol shows its value: by turning layers on and off, or by drawing each
/// layer's length. Stored; the stand-in glyph shows the value the same way for both.
public struct SymbolVariableValueMode: Equatable, Sendable {
    package let tag: UInt8
    /// Each variable layer is on or off by its threshold.
    public static let color = SymbolVariableValueMode(tag: 0)
    /// Each variable layer draws the part of its length that the value reaches.
    public static let draw = SymbolVariableValueMode(tag: 1)
}

/// Whether materials look active or inactive. On iOS materials always look active, so this is
/// stored and changes nothing.
public struct MaterialActiveAppearance: Equatable, Sendable {
    package let tag: UInt8
    /// Active or inactive by context and platform convention.
    public static let automatic = MaterialActiveAppearance(tag: 0)
    /// Always active.
    public static let active = MaterialActiveAppearance(tag: 1)
    /// Always inactive.
    public static let inactive = MaterialActiveAppearance(tag: 2)
    /// Active while the window is.
    public static let matchWindow = MaterialActiveAppearance(tag: 3)
}

package struct SymbolColorRenderingModeKey: EnvironmentKey { package static let defaultValue: SymbolColorRenderingMode? = nil }
package struct SymbolVariableValueModeKey: EnvironmentKey { package static let defaultValue: SymbolVariableValueMode? = nil }
package struct MaterialActiveAppearanceKey: EnvironmentKey { package static let defaultValue = MaterialActiveAppearance.automatic }
package struct AllowsWindowActivationEventsKey: EnvironmentKey { package static let defaultValue: Bool? = nil }

extension EnvironmentValues {
    /// How symbol images fill their layers, or nil for the default.
    public var symbolColorRenderingMode: SymbolColorRenderingMode? {
        get { self[SymbolColorRenderingModeKey.self] }
        set { self[SymbolColorRenderingModeKey.self] = newValue }
    }

    /// How variable symbols show their value, or nil to pick automatically.
    public var symbolVariableValueMode: SymbolVariableValueMode? {
        get { self[SymbolVariableValueModeKey.self] }
        set { self[SymbolVariableValueModeKey.self] = newValue }
    }

    /// How materials show their active state (`automatic` by default).
    public var materialActiveAppearance: MaterialActiveAppearance {
        get { self[MaterialActiveAppearanceKey.self] }
        set { self[MaterialActiveAppearanceKey.self] = newValue }
    }

    /// Whether gestures here handle the events that activate their window: the outermost
    /// `allowsWindowActivationEvents(_:)` with a value decides. A browser page has no inactive
    /// window to activate, so nothing reads it.
    package var _allowsWindowActivationEvents: Bool? {
        get { self[AllowsWindowActivationEventsKey.self] }
        set { self[AllowsWindowActivationEventsKey.self] = newValue }
    }
}

extension View {
    /// Sets how symbol images in this view fill their layers.
    nonisolated public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> some View {
        environment(\.symbolColorRenderingMode, mode)
    }

    /// Sets how variable symbols in this view show their value.
    nonisolated public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> some View {
        environment(\.symbolVariableValueMode, mode)
    }

    /// Sets how materials in this view show their active state.
    nonisolated public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialActiveAppearance, appearance)
    }

    /// Lets gestures in this view handle the events that activate their window.
    nonisolated public func allowsWindowActivationEvents() -> some View {
        allowsWindowActivationEvents(true)
    }

    /// Sets whether gestures in this view handle the events that activate their window; a value
    /// set higher in the hierarchy wins, and nil leaves the choice to it.
    nonisolated public func allowsWindowActivationEvents(_ value: Bool?) -> some View {
        transformEnvironment(\._allowsWindowActivationEvents) { current in
            if current == nil { current = value }
        }
    }

    /// Sets the icon shown beside the navigation title in an Assistive Access scene. There is
    /// no such scene here, so the icon is unused, as it is outside one on iOS.
    nonisolated public func assistiveAccessNavigationIcon(_ icon: Image) -> some View { self }

    /// Sets the system symbol shown beside the navigation title in an Assistive Access scene
    /// (unused here, as outside one on iOS).
    nonisolated public func assistiveAccessNavigationIcon(systemImage: String) -> some View { self }
}
