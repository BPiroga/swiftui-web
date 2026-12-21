// Environment values that describe the system around a view (iOS 17 to 26): sidebar row sizes,
// text selection affinity, Writing Tools, label icon metrics, the toolbar's label style, the
// find interaction, the document a view edits, and the options of toolbar customization and of
// the file dialogs. Each value is kept in the environment, so a view reads what an ancestor set.
#if os(WASI) || os(Linux)
import WebFoundation   // LocalizedStringResource: FoundationEssentials and corelibs Foundation have none
#else
import Foundation
#endif

// MARK: - Sidebar rows

/// The size of the rows in a sidebar list (iOS 17's `sidebarRowSize` environment value).
public enum SidebarRowSize: Hashable, Sendable {
    case small
    case medium
    case large
}

package struct _SidebarRowSizeKey: EnvironmentKey {
    package static let defaultValue: SidebarRowSize = .medium
}

// MARK: - Text selection

/// Which side of a selection boundary an insertion point belongs to when the text around it
/// changes direction.
public enum TextSelectionAffinity: Hashable, Sendable {
    case automatic
    case upstream
    case downstream
}

package struct _TextSelectionAffinityKey: EnvironmentKey {
    package static let defaultValue: TextSelectionAffinity = .automatic
}

// MARK: - Writing Tools

/// How much of the Writing Tools experience a text view offers (iOS 18).
public struct WritingToolsBehavior: Hashable, Sendable {
    package let tag: UInt8
    /// The system's choice for the view.
    public static let automatic = WritingToolsBehavior(tag: 0)
    /// The full experience, with inline rewriting.
    public static let complete = WritingToolsBehavior(tag: 1)
    /// A panel that shows results without rewriting the text in place.
    public static let limited = WritingToolsBehavior(tag: 2)
    /// No Writing Tools for this view.
    public static let disabled = WritingToolsBehavior(tag: 3)
}

package struct _WritingToolsBehaviorKey: EnvironmentKey {
    package static let defaultValue: WritingToolsBehavior? = nil
}

// MARK: - Label metrics

package struct _LabelIconToTitleSpacingKey: EnvironmentKey {
    package static let defaultValue: CGFloat? = nil
}

package struct _LabelReservedIconWidthKey: EnvironmentKey {
    package static let defaultValue: CGFloat? = nil
}

// MARK: - Toolbar label style

/// How the controls of a window's toolbar show their labels (iOS 26).
public struct ToolbarLabelStyle: Hashable, Sendable {
    package let tag: UInt8
    public static var automatic: ToolbarLabelStyle { ToolbarLabelStyle(tag: 0) }
    public static var iconOnly: ToolbarLabelStyle { ToolbarLabelStyle(tag: 1) }
    public static var titleOnly: ToolbarLabelStyle { ToolbarLabelStyle(tag: 2) }
    public static var titleAndIcon: ToolbarLabelStyle { ToolbarLabelStyle(tag: 3) }
}

package struct _ToolbarLabelStyleKey: EnvironmentKey {
    package static let defaultValue: ToolbarLabelStyle? = nil
}

// MARK: - Find

/// The find interaction of the enclosing text view or scroll view: whether its find bar is
/// showing and whether it offers replace.
public struct FindContext {
    /// Whether the find bar shows, when the view lets it be changed.
    public var isPresented: Binding<Bool>?
    /// Whether the find bar offers to replace what it finds.
    public var supportsReplace: Bool

    package init(isPresented: Binding<Bool>?, supportsReplace: Bool) {
        self.isPresented = isPresented
        self.supportsReplace = supportsReplace
    }
}

package struct _FindContextKey: EnvironmentKey {
    package static var defaultValue: FindContext? { nil }
}

// MARK: - Documents

/// The document a view in a document group edits: its file, and whether it can be changed.
public struct DocumentConfiguration: Sendable {
    /// The file the document was read from or last saved to, if any.
    public var fileURL: URL?
    /// Whether the document can be edited (a viewer group's documents can't).
    public var isEditable: Bool

    package init(fileURL: URL?, isEditable: Bool) {
        self.fileURL = fileURL
        self.isEditable = isEditable
    }
}

package struct _DocumentConfigurationKey: EnvironmentKey {
    package static let defaultValue: DocumentConfiguration? = nil
}

// MARK: - Other system state

package struct _IsFocusEffectEnabledKey: EnvironmentKey {
    package static let defaultValue = true
}

package struct _KeyboardShortcutEnvironmentKey: EnvironmentKey {
    package static let defaultValue: KeyboardShortcut? = nil
}

package struct _NavigationLinkIndicatorVisibilityKey: EnvironmentKey {
    package static let defaultValue: Visibility = .automatic
}

package struct _SearchSuggestionsPlacementKey: EnvironmentKey {
    package static let defaultValue: SearchSuggestionsPlacement = .automatic
}

extension EnvironmentValues {
    /// The size of the rows in a sidebar list.
    public var sidebarRowSize: SidebarRowSize {
        get { self[_SidebarRowSizeKey.self] }
        set { self[_SidebarRowSizeKey.self] = newValue }
    }

    /// Which side of a selection boundary the insertion point takes.
    public var textSelectionAffinity: TextSelectionAffinity {
        get { self[_TextSelectionAffinityKey.self] }
        set { self[_TextSelectionAffinityKey.self] = newValue }
    }

    /// The Writing Tools behavior a modifier set for the text views here, or nil for the
    /// system's choice.
    public package(set) var writingToolsBehavior: WritingToolsBehavior? {
        get { self[_WritingToolsBehaviorKey.self] }
        set { self[_WritingToolsBehaviorKey.self] = newValue }
    }

    /// The spacing between a label's icon and its title, when a modifier set one.
    public package(set) var labelIconToTitleSpacing: CGFloat? {
        get { self[_LabelIconToTitleSpacingKey.self] }
        set { self[_LabelIconToTitleSpacingKey.self] = newValue }
    }

    /// The width labels reserve for their icons, when a modifier set one.
    public package(set) var labelReservedIconWidth: CGFloat? {
        get { self[_LabelReservedIconWidthKey.self] }
        set { self[_LabelReservedIconWidthKey.self] = newValue }
    }

    /// The label style of the window toolbar's controls, when the scene set one.
    public package(set) var toolbarLabelStyle: ToolbarLabelStyle? {
        get { self[_ToolbarLabelStyleKey.self] }
        set { self[_ToolbarLabelStyleKey.self] = newValue }
    }

    /// The find interaction of the enclosing view, if it has one.
    public package(set) var findContext: FindContext? {
        get { self[_FindContextKey.self] }
        set { self[_FindContextKey.self] = newValue }
    }

    /// The document of the enclosing document group's window, if any.
    public package(set) var documentConfiguration: DocumentConfiguration? {
        get { self[_DocumentConfigurationKey.self] }
        set { self[_DocumentConfigurationKey.self] = newValue }
    }

    /// Whether views here draw their focus effect (`focusEffectDisabled` turns it off).
    public var isFocusEffectEnabled: Bool {
        get { self[_IsFocusEffectEnabledKey.self] }
        set { self[_IsFocusEffectEnabledKey.self] = newValue }
    }

    /// The keyboard shortcut that buttons here are triggered with (`keyboardShortcut`).
    public package(set) var keyboardShortcut: KeyboardShortcut? {
        get { self[_KeyboardShortcutEnvironmentKey.self] }
        set { self[_KeyboardShortcutEnvironmentKey.self] = newValue }
    }

    /// Whether a navigation link here shows its disclosure indicator, as a modifier set it.
    public package(set) var navigationLinkIndicatorVisibility: Visibility {
        get { self[_NavigationLinkIndicatorVisibilityKey.self] }
        set { self[_NavigationLinkIndicatorVisibilityKey.self] = newValue }
    }

    /// Where the search suggestions around this view show.
    public package(set) var searchSuggestionsPlacement: SearchSuggestionsPlacement {
        get { self[_SearchSuggestionsPlacementKey.self] }
        set { self[_SearchSuggestionsPlacementKey.self] = newValue }
    }

    /// Whether the system lets the user authenticate (with Face ID, Touch ID or a passcode).
    /// A page can always ask, so this is true.
    public var isUserAuthenticationEnabled: Bool { true }

    /// Whether the device can show a scene on a remote device. A browser can't, so this is
    /// false.
    public var supportsRemoteScenes: Bool { false }
}

extension View {
    /// Sets which side of a selection boundary the insertion point takes in the text views here.
    nonisolated public func textSelectionAffinity(_ affinity: TextSelectionAffinity) -> some View {
        environment(\.textSelectionAffinity, affinity)
    }

    /// Sets how much of Writing Tools the text views here offer. The page has no Writing Tools,
    /// so the behavior is kept in the environment for views that read it.
    nonisolated public func writingToolsBehavior(_ behavior: WritingToolsBehavior) -> some View {
        environment(\.writingToolsBehavior, behavior)
    }

    /// Shows or hides the Writing Tools button of the text views here (none on the page).
    nonisolated public func writingToolsAffordanceVisibility(_ visibility: Visibility) -> some View { self }

    /// Sets the spacing between the icons and titles of the labels here.
    nonisolated public func labelIconToTitleSpacing(_ value: CGFloat) -> some View {
        environment(\.labelIconToTitleSpacing, value)
    }

    /// Sets the width the labels here reserve for their icons, so titles line up.
    nonisolated public func labelReservedIconWidth(_ value: CGFloat) -> some View {
        environment(\.labelReservedIconWidth, value)
    }

    /// Sets whether the navigation links here show their disclosure indicator.
    public func navigationLinkIndicatorVisibility(_ visibility: Visibility) -> some View {
        environment(\.navigationLinkIndicatorVisibility, visibility)
    }
}

// MARK: - Toolbar customization

/// Options for an item of a customizable toolbar.
public struct ToolbarCustomizationOptions: OptionSet, Sendable {
    public typealias Element = ToolbarCustomizationOptions
    public typealias ArrayLiteralElement = ToolbarCustomizationOptions
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// The item stays available in the overflow menu when the user removes it from the bar.
    public static var alwaysAvailable: ToolbarCustomizationOptions { ToolbarCustomizationOptions(rawValue: 1 << 0) }
}

/// What a user may do with an item of a customizable toolbar.
public struct ToolbarCustomizationBehavior: Sendable {
    package let tag: UInt8
    /// The item can be removed and moved.
    public static var `default`: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(tag: 0) }
    /// The item can be moved but not removed.
    public static var reorderable: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(tag: 1) }
    /// The item can't be customized.
    public static var disabled: ToolbarCustomizationBehavior { ToolbarCustomizationBehavior(tag: 2) }
}

/// Items of a customizable toolbar shown or hidden until the user changes them.
public struct _DefaultCustomizedToolbarContent<Base: CustomizableToolbarContent>: CustomizableToolbarContent {
    public typealias Body = Never
    nonisolated(unsafe) package let base: Base
    package let showsByDefault: Bool?

    public var body: Never { return fatalError("_DefaultCustomizedToolbarContent has no body") }
    nonisolated public var _toolbarItems: [_ToolbarItemData] {
        let items = base._toolbarItems
        guard let showsByDefault else { return items }
        return items.map { item in
            var item = item
            item.showsByDefault = showsByDefault
            return item
        }
    }
}

extension CustomizableToolbarContent {
    /// Sets whether these items show until the user customizes the toolbar: `.hidden` leaves
    /// them out of the bar, ready to be added.
    nonisolated public func defaultCustomization(_ defaultVisibility: Visibility = .automatic, options: ToolbarCustomizationOptions = []) -> some CustomizableToolbarContent {
        let shows: Bool?
        switch defaultVisibility {
        case .automatic: shows = nil
        case .visible: shows = true
        case .hidden: shows = false
        }
        return _DefaultCustomizedToolbarContent(base: self, showsByDefault: shows)
    }

    /// Sets what the user may do with these items. The page's customization sheet lets every
    /// item move, so the behavior is accepted.
    nonisolated public func customizationBehavior(_ behavior: ToolbarCustomizationBehavior) -> some CustomizableToolbarContent { self }
}

// MARK: - Scenes

extension Scene {
    /// Lets the user choose how the window toolbar's controls show their labels. The page's
    /// toolbar keeps its own labels, so the choice is accepted.
    public func windowToolbarLabelStyle(_ toolbarLabelStyle: Binding<ToolbarLabelStyle>) -> some Scene { self }

    /// Sets how the window toolbar's controls show their labels (accepted, as above).
    public func windowToolbarLabelStyle(fixed: ToolbarLabelStyle) -> some Scene { self }
}

// MARK: - File dialogs

/// What a file dialog shows of the files it browses (macOS).
public struct FileDialogBrowserOptions: OptionSet, Sendable {
    public typealias Element = FileDialogBrowserOptions
    public typealias ArrayLiteralElement = FileDialogBrowserOptions
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Packages show as folders that can be opened.
    public static let enumeratePackages = FileDialogBrowserOptions(rawValue: 1 << 0)
    /// Hidden files show.
    public static let includeHiddenFiles = FileDialogBrowserOptions(rawValue: 1 << 1)
    /// File names show their extensions.
    public static let displayFileExtensions = FileDialogBrowserOptions(rawValue: 1 << 2)
}

// The browser's file picker has no message, labels, default folder or browsing options to set,
// so these configure nothing and the importers and exporters open the picker as before.
extension View {
    /// Sets what the file dialogs here show of the files they browse.
    nonisolated public func fileDialogBrowserOptions(_ options: FileDialogBrowserOptions) -> some View { self }

    /// Sets which files the file dialogs here let the person pick. A browser's file picker
    /// takes no test over each file, so the dialogs offer the files of their content types as
    /// before.
    #if os(WASI) || os(Linux)
    nonisolated public func fileDialogURLEnabled(_ predicate: WebFoundation.Predicate<URL>) -> some View { self }
    #else
    @available(macOS 14, iOS 17, *)
    nonisolated public func fileDialogURLEnabled(_ predicate: Predicate<URL>) -> some View { self }
    #endif

    /// Sets the label of the file dialogs' confirmation button.
    nonisolated public func fileDialogConfirmationLabel(_ label: Text?) -> some View { self }
    nonisolated public func fileDialogConfirmationLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileDialogConfirmationLabel<S: StringProtocol>(_ label: S) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileDialogConfirmationLabel(_ label: LocalizedStringResource) -> some View { self }

    /// Sets the identifier a file dialog keeps its size and folder under.
    nonisolated public func fileDialogCustomizationID(_ id: String) -> some View { self }

    /// Sets the folder the file dialogs open in.
    nonisolated public func fileDialogDefaultDirectory(_ defaultDirectory: URL?) -> some View { self }

    /// Sets whether the file importers return aliases unresolved.
    nonisolated public func fileDialogImportsUnresolvedAliases(_ imports: Bool) -> some View { self }

    /// Sets the message the file dialogs show.
    nonisolated public func fileDialogMessage(_ message: Text?) -> some View { self }
    nonisolated public func fileDialogMessage(_ messageKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileDialogMessage<S: StringProtocol>(_ message: S) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileDialogMessage(_ messageResource: LocalizedStringResource) -> some View { self }

    /// Sets the label of the file exporters' name field.
    nonisolated public func fileExporterFilenameLabel(_ label: Text?) -> some View { self }
    nonisolated public func fileExporterFilenameLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileExporterFilenameLabel<S: StringProtocol>(_ label: S) -> some View { self }
    @_disfavoredOverload
    nonisolated public func fileExporterFilenameLabel(_ label: LocalizedStringResource) -> some View { self }
}

// Hints for the system that a page has no part in: the text a Mac's type-to-select matches a
// row by, a widget's content that a running App Intent may make stale (the system dims it
// meanwhile), and the tag the system's interaction tracking files a view's activity under.
extension View {
    /// Sets the text that type select matches this view by in a collection (macOS); a page's
    /// lists have no type select, so the view is returned as it is.
    nonisolated public func typeSelectEquivalent(_ text: Text?) -> some View { self }
    nonisolated public func typeSelectEquivalent(_ stringKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload
    nonisolated public func typeSelectEquivalent(_ resource: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload
    nonisolated public func typeSelectEquivalent<S: StringProtocol>(_ string: S) -> some View { self }

    /// Marks the view's content as one an App Intent's work may invalidate, for a widget to show
    /// as pending until it updates; a page's views are never stale, so it is returned as it is.
    nonisolated public func invalidatableContent(_ invalidatable: Bool = true) -> some View { self }

    /// Sets the tag the system tracks the view's interactivity under (the page has no tracking).
    nonisolated public func interactionActivityTrackingTag(_ tag: String) -> some View { self }
}
