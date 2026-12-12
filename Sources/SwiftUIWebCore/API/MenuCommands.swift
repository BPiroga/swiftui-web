// Commands (Docs/elements/Windows.md, sw-windows): `Scene.commands` declares the app's menus —
// `CommandMenu`s of their own and `CommandGroup`s placed in the standard ones. The runtime
// mounts every menu's content in a hidden tree so its `keyboardShortcut`s work in every host;
// the native host builds `NSApp.mainMenu` from `Runtime.commandMenus`.

/// Conforming types represent a group of related commands that can be exposed to the user via
/// the main menu on macOS and key commands on iOS.
@MainActor @preconcurrency
public protocol Commands {
    associatedtype Body: Commands
    @CommandsBuilder var body: Body { get }
    /// The resolved menus (primitive commands override this).
    nonisolated var _commandMenus: [_CommandMenuData] { get }
}

extension Commands {
    nonisolated public var _commandMenus: [_CommandMenuData] {
        nonisolated(unsafe) let commands = self
        return MainActor.assumeIsolated { commands.body._commandMenus }
    }
}

/// An empty group of commands.
public struct EmptyCommands: Commands {
    nonisolated public init() {}
    public var body: Never { fatalError("EmptyCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

extension Never: Commands {
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// A resolved menu: a `CommandMenu` (its own title) or a `CommandGroup` (a placement in a
/// standard menu) with its content, whose buttons, toggles, pickers and dividers are its items.
public struct _CommandMenuData: @unchecked Sendable {
    public enum Position: Sendable { case menu, before, after, replacing }
    public let title: String?
    public let placement: CommandGroupPlacement?
    public let position: Position
    public let content: AnyView

    public init(title: String?, placement: CommandGroupPlacement?, position: Position, content: AnyView) {
        self.title = title
        self.placement = placement
        self.position = position
        self.content = content
    }
}

/// Command menus and groups collected by `commands`.
public struct _CommandsGroup: Commands {
    nonisolated public let menus: [_CommandMenuData]
    nonisolated public init(_ menus: [_CommandMenuData]) { self.menus = menus }
    public var body: Never { fatalError("_CommandsGroup has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { menus }
}

@resultBuilder
public enum CommandsBuilder {
    public static func buildBlock() -> EmptyCommands { EmptyCommands() }
    public static func buildBlock<C: Commands>(_ c: C) -> C { c }
    public static func buildBlock<C0: Commands, C1: Commands>(_ c0: C0, _ c1: C1) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands>(_ c0: C0, _ c1: C1, _ c2: C2) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        menus += c5._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        menus += c5._commandMenus
        menus += c6._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        menus += c5._commandMenus
        menus += c6._commandMenus
        menus += c7._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands, C8: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        menus += c5._commandMenus
        menus += c6._commandMenus
        menus += c7._commandMenus
        menus += c8._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildBlock<C0: Commands, C1: Commands, C2: Commands, C3: Commands, C4: Commands, C5: Commands, C6: Commands, C7: Commands, C8: Commands, C9: Commands>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> _CommandsGroup {
        var menus: [_CommandMenuData] = []
        menus += c0._commandMenus
        menus += c1._commandMenus
        menus += c2._commandMenus
        menus += c3._commandMenus
        menus += c4._commandMenus
        menus += c5._commandMenus
        menus += c6._commandMenus
        menus += c7._commandMenus
        menus += c8._commandMenus
        menus += c9._commandMenus
        return _CommandsGroup(menus)
    }
    public static func buildIf(_ c: (any Commands)?) -> _CommandsGroup { _CommandsGroup(c?._commandMenus ?? []) }
    /// Commands behind an `if #available`, erased to their menus.
    public static func buildLimitedAvailability(_ c: any Commands) -> _CommandsGroup { _CommandsGroup(c._commandMenus) }
    /// An `if` without `else`: existential, so the missing branch needs no type of its own.
    public static func buildOptional(_ c: (any Commands)?) -> _CommandsGroup { _CommandsGroup(c?._commandMenus ?? []) }
    public static func buildEither<C: Commands>(first c: C) -> _CommandsGroup { _CommandsGroup(c._commandMenus) }
    public static func buildEither<C: Commands>(second c: C) -> _CommandsGroup { _CommandsGroup(c._commandMenus) }
    public static func buildExpression<C: Commands>(_ c: C) -> C { c }
}

/// Command menus that are added to the app's main menu.
public struct CommandMenu<Content: View>: Commands {
    package let name: String
    package let content: Content

    public init(_ nameKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        name = Text(nameKey).resolvedString
        self.content = content()
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ name: S, @ViewBuilder content: () -> Content) {
        self.name = String(name)
        self.content = content()
    }

    public init(_ name: Text, @ViewBuilder content: () -> Content) {
        self.name = name.resolvedString
        self.content = content()
    }

    public var body: Never { fatalError("CommandMenu has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { MainActor.assumeIsolated { [_CommandMenuData(title: name, placement: nil, position: .menu, content: AnyView(content))] } }
}

/// Groups of controls that you can add to existing command menus.
public struct CommandGroup<Content: View>: Commands {
    package let placement: CommandGroupPlacement
    package let position: _CommandMenuData.Position
    package let content: Content

    public init(before placement: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        self.placement = placement; position = .before; content = addition()
    }
    public init(after placement: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        self.placement = placement; position = .after; content = addition()
    }
    public init(replacing placement: CommandGroupPlacement, @ViewBuilder addition: () -> Content) {
        self.placement = placement; position = .replacing; content = addition()
    }

    public var body: Never { fatalError("CommandGroup has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { MainActor.assumeIsolated { [_CommandMenuData(title: nil, placement: placement, position: position, content: AnyView(content))] } }
}

/// Identifier types for standard locations that new command groups can be placed relative to.
public struct CommandGroupPlacement: Hashable, Sendable {
    package let name: String
    package init(_ name: String) { self.name = name }

    public static let appInfo = CommandGroupPlacement("appInfo")
    public static let appSettings = CommandGroupPlacement("appSettings")
    public static let systemServices = CommandGroupPlacement("systemServices")
    public static let appVisibility = CommandGroupPlacement("appVisibility")
    public static let appTermination = CommandGroupPlacement("appTermination")
    public static let newItem = CommandGroupPlacement("newItem")
    public static let saveItem = CommandGroupPlacement("saveItem")
    public static let importExport = CommandGroupPlacement("importExport")
    public static let printItem = CommandGroupPlacement("printItem")
    public static let undoRedo = CommandGroupPlacement("undoRedo")
    public static let pasteboard = CommandGroupPlacement("pasteboard")
    public static let textEditing = CommandGroupPlacement("textEditing")
    public static let textFormatting = CommandGroupPlacement("textFormatting")
    public static let toolbar = CommandGroupPlacement("toolbar")
    public static let sidebar = CommandGroupPlacement("sidebar")
    public static let windowSize = CommandGroupPlacement("windowSize")
    public static let windowArrangement = CommandGroupPlacement("windowArrangement")
    public static let windowList = CommandGroupPlacement("windowList")
    public static let singleWindowList = CommandGroupPlacement("singleWindowList")
    public static let help = CommandGroupPlacement("help")

    /// The standard menu a placement lives in (the native host's menu bar).
    public var menuTitle: String {
        switch name {
        case "newItem", "saveItem", "importExport", "printItem": return "File"
        case "undoRedo", "pasteboard", "textEditing", "textFormatting": return "Edit"
        case "toolbar", "sidebar": return "View"
        case "windowSize", "windowArrangement", "windowList", "singleWindowList": return "Window"
        case "help": return "Help"
        default: return "App"
        }
    }
}

/// The standard toolbar commands (Show/Hide Toolbar, Customize Toolbar…): the native host's
/// menu bar carries them for the painted chrome; nothing to add elsewhere.
public struct ToolbarCommands: Commands {
    public init() {}
    public var body: Never { fatalError("ToolbarCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// The standard sidebar command (Show/Hide Sidebar, ⌃⌘S): the runtime handles the shortcut.
public struct SidebarCommands: Commands {
    public init() {}
    public var body: Never { fatalError("SidebarCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// The standard text editing commands (the responder edit actions handle them).
public struct TextEditingCommands: Commands {
    public init() {}
    public var body: Never { fatalError("TextEditingCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// The standard text formatting commands (accepted).
public struct TextFormattingCommands: Commands {
    public init() {}
    public var body: Never { fatalError("TextFormattingCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// Importing from devices (accepted: no devices on the web).
public struct ImportFromDevicesCommands: Commands {
    public init() {}
    public var body: Never { fatalError("ImportFromDevicesCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}

/// The inspector commands (accepted).
public struct InspectorCommands: Commands {
    public init() {}
    public var body: Never { fatalError("InspectorCommands has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] { [] }
}
