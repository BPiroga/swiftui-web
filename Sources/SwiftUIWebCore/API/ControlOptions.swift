// Options that controls and presentations read from the environment: a dialog's severity, how
// buttons size themselves, how a palette picker shows its selection and the page index's
// background. Each is kept in the environment for views that read it; what the page draws
// with each is in the notes beside it.

import WebFoundation   // LocalizedStringResource

// MARK: - Dialog severity

/// How severe a confirmation dialog is (macOS and visionOS draw a critical one with a caution
/// sign; on iOS, and on the page, a dialog looks the same whatever its severity).
public struct DialogSeverity: Hashable, Sendable {
    package let tag: UInt8
    /// The default severity for the dialog.
    public static let automatic = DialogSeverity(tag: 0)
    /// A standard dialog.
    public static let standard = DialogSeverity(tag: 1)
    /// A dialog about an action that can't be undone or loses data.
    public static let critical = DialogSeverity(tag: 2)
}

package struct DialogSeverityKey: EnvironmentKey {
    package static let defaultValue = DialogSeverity.automatic
}

extension EnvironmentValues {
    /// The severity of the dialogs this view presents.
    package var dialogSeverity: DialogSeverity {
        get { self[DialogSeverityKey.self] }
        set { self[DialogSeverityKey.self] = newValue }
    }
}

extension View {
    /// Sets the severity of the confirmation dialogs and alerts this view presents.
    nonisolated public func dialogSeverity(_ severity: DialogSeverity) -> some View {
        environment(\.dialogSeverity, severity)
    }
}

// MARK: - Dialog icon and suppression toggle

// macOS draws a dialog's icon and a "Do not show this message again" check box under it; iOS
// draws neither, and the page draws its dialogs as iOS does, so these return the view as it is
// and leave the binding alone.

extension View {
    /// Sets the icon of the dialogs this view presents (macOS and watchOS show it; iOS, and the
    /// page, show none).
    nonisolated public func dialogIcon(_ icon: Image?) -> some View { self }

    /// Adds a suppression toggle to the dialogs this view presents, with the default title
    /// (macOS; iOS, and the page, show none).
    nonisolated public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some View { self }

    /// Adds a suppression toggle titled with a localized key to the dialogs this view presents.
    nonisolated public func dialogSuppressionToggle(_ titleKey: LocalizedStringKey, isSuppressed: Binding<Bool>) -> some View { self }

    /// Adds a suppression toggle titled with a localized resource to the dialogs this view presents.
    @_disfavoredOverload
    nonisolated public func dialogSuppressionToggle(_ titleResource: LocalizedStringResource, isSuppressed: Binding<Bool>) -> some View { self }

    /// Adds a suppression toggle titled with a string to the dialogs this view presents.
    @_disfavoredOverload
    nonisolated public func dialogSuppressionToggle<S: StringProtocol>(_ title: S, isSuppressed: Binding<Bool>) -> some View { self }

    /// Adds a suppression toggle with a text label to the dialogs this view presents.
    nonisolated public func dialogSuppressionToggle(_ label: Text, isSuppressed: Binding<Bool>) -> some View { self }
}

extension Scene {
    /// Sets the icon of the dialogs this scene's windows present (shown on macOS only).
    public func dialogIcon(_ icon: Image?) -> some Scene { self }

    /// Adds a suppression toggle to the dialogs this scene's windows present (shown on macOS only).
    public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some Scene { self }

    /// Adds a suppression toggle titled with a localized key (shown on macOS only).
    public func dialogSuppressionToggle(_ titleKey: LocalizedStringKey, isSuppressed: Binding<Bool>) -> some Scene { self }

    /// Adds a suppression toggle titled with a string (shown on macOS only).
    @_disfavoredOverload
    public func dialogSuppressionToggle<S: StringProtocol>(_ title: S, isSuppressed: Binding<Bool>) -> some Scene { self }

    /// Adds a suppression toggle with a text label (shown on macOS only).
    public func dialogSuppressionToggle(_ label: Text, isSuppressed: Binding<Bool>) -> some Scene { self }
}

// MARK: - Button sizing

/// How a button sizes itself: to fit its label, or to take the space it is offered.
public struct ButtonSizing: Hashable, Sendable {
    package let tag: UInt8
    /// The style's own sizing.
    public static var automatic: ButtonSizing { ButtonSizing(tag: 0) }
    /// The button fits its label.
    public static var fitted: ButtonSizing { ButtonSizing(tag: 1) }
    /// The button takes the space it is offered.
    public static var flexible: ButtonSizing { ButtonSizing(tag: 2) }
}

package struct ButtonSizingKey: EnvironmentKey {
    package static let defaultValue = ButtonSizing.automatic
}

extension EnvironmentValues {
    /// How the buttons in this environment size themselves.
    public var buttonSizing: ButtonSizing {
        get { self[ButtonSizingKey.self] }
        set { self[ButtonSizingKey.self] = newValue }
    }
}

extension View {
    /// Sets how the buttons in this view size themselves. A style reads it from the environment
    /// (`buttonSizing`); the page's bordered buttons fit their labels whatever it says.
    nonisolated public func buttonSizing(_ sizing: ButtonSizing) -> some View {
        environment(\.buttonSizing, sizing)
    }
}

// MARK: - Palette selection

/// How a palette-style picker or menu shows its selected option.
public struct PaletteSelectionEffect: Hashable, Sendable {
    package enum Kind: Hashable, Sendable {
        case automatic, custom
        case symbolVariant(SymbolVariants)
    }
    package let kind: Kind

    /// The platform's selection look: a highlight around the selected option.
    public static let automatic = PaletteSelectionEffect(kind: .automatic)
    /// No selection look: the option's own label shows whether it is selected.
    public static let custom = PaletteSelectionEffect(kind: .custom)
    /// The selected option's symbol drawn with the given variant (`.fill`, `.slash`).
    public static func symbolVariant(_ variant: SymbolVariants) -> PaletteSelectionEffect {
        PaletteSelectionEffect(kind: .symbolVariant(variant))
    }
}

package struct PaletteSelectionEffectKey: EnvironmentKey {
    package static let defaultValue = PaletteSelectionEffect.automatic
}

extension EnvironmentValues {
    /// How the palette pickers in this environment show their selection.
    package var paletteSelectionEffect: PaletteSelectionEffect {
        get { self[PaletteSelectionEffectKey.self] }
        set { self[PaletteSelectionEffectKey.self] = newValue }
    }
}

extension View {
    /// Sets how the palette-style pickers and menus in this view show their selected option.
    nonisolated public func paletteSelectionEffect(_ effect: PaletteSelectionEffect) -> some View {
        environment(\.paletteSelectionEffect, effect)
    }
}

// MARK: - Index view style

/// A style for the index of a paged view (the dots under a page-style tab view).
public protocol IndexViewStyle {}

/// The page index's style: dots, with a background behind them when its display mode asks.
public struct PageIndexViewStyle: IndexViewStyle, Hashable, Sendable {
    /// When the page index draws a background behind its dots.
    public struct BackgroundDisplayMode: Hashable, Sendable {
        package let tag: UInt8
        /// The platform's default: no background.
        public static let automatic = BackgroundDisplayMode(tag: 0)
        /// A background behind the dots whenever they show.
        public static let always = BackgroundDisplayMode(tag: 1)
        /// A background while a person interacts with the dots.
        public static let interactive = BackgroundDisplayMode(tag: 2)
        /// No background.
        public static let never = BackgroundDisplayMode(tag: 3)
    }

    /// When the index draws a background behind its dots.
    public let backgroundDisplayMode: BackgroundDisplayMode

    public init(backgroundDisplayMode: BackgroundDisplayMode = .automatic) {
        self.backgroundDisplayMode = backgroundDisplayMode
    }
}

extension IndexViewStyle where Self == PageIndexViewStyle {
    /// The page index's dots.
    public static var page: PageIndexViewStyle { PageIndexViewStyle() }

    /// The page index's dots, with a background as the display mode asks.
    public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle {
        PageIndexViewStyle(backgroundDisplayMode: backgroundDisplayMode)
    }
}

package struct PageIndexBackgroundKey: EnvironmentKey {
    package static let defaultValue = PageIndexViewStyle.BackgroundDisplayMode.automatic
}

extension EnvironmentValues {
    /// When the page indexes in this environment draw a background behind their dots.
    package var pageIndexBackground: PageIndexViewStyle.BackgroundDisplayMode {
        get { self[PageIndexBackgroundKey.self] }
        set { self[PageIndexBackgroundKey.self] = newValue }
    }
}

extension View {
    /// Sets the style of the page indexes in this view. The page's index draws its dots
    /// without a background, whatever the display mode.
    nonisolated public func indexViewStyle<S: IndexViewStyle>(_ style: S) -> some View {
        environment(\.pageIndexBackground, (style as? PageIndexViewStyle)?.backgroundDisplayMode ?? .automatic)
    }
}
