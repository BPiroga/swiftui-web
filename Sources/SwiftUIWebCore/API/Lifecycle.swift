/// Appearance actions and tasks tied to a view's time in the tree (`Docs/elements/Lifecycle.md`).
///
/// `onAppear` runs after the update pass that inserts the view, `onDisappear` after the one that
/// removes it; `task` starts a `Task` when the view appears and cancels it when the view
/// disappears or its `id` changes.
public struct _AppearanceActionModifier {
    package let appear: _ActionBox?
    package let disappear: _ActionBox?

    package init(appear: (() -> Void)?, disappear: (() -> Void)?) {
        self.appear = appear.map { _ActionBox(plain: $0) }
        self.disappear = disappear.map { _ActionBox(plain: $0) }
    }
}

extension _AppearanceActionModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        AppearanceActionNode(context)
    }
}

/// Holds a task's async body (a class so the runtime's field reflection ignores it).
package final class _AsyncActionBox: Sendable {
    package let run: @MainActor @Sendable () async -> Void
    package init(_ run: @escaping @MainActor @Sendable () async -> Void) { self.run = run }
}

public struct _TaskModifier {
    package let id: AnyHashable?
    package let priority: TaskPriority
    package let action: _AsyncActionBox

    package init(id: AnyHashable?, priority: TaskPriority, action: @escaping @MainActor @Sendable () async -> Void) {
        self.id = id
        self.priority = priority
        self.action = _AsyncActionBox(action)
    }
}

extension _TaskModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        TaskNode(context)
    }
}

extension View {
    /// Adds an action to perform before this view appears.
    nonisolated public func onAppear(perform action: (() -> Void)? = nil) -> some View {
        modifier(_AppearanceActionModifier(appear: action, disappear: nil))
    }

    /// Adds an action to perform after this view disappears.
    nonisolated public func onDisappear(perform action: (() -> Void)? = nil) -> some View {
        modifier(_AppearanceActionModifier(appear: nil, disappear: action))
    }

    /// Adds an asynchronous task to perform before this view appears.
    nonisolated public func task(priority: TaskPriority = .userInitiated, _ action: @escaping @MainActor @Sendable () async -> Void) -> some View {
        modifier(_TaskModifier(id: nil, priority: priority, action: action))
    }

    /// Adds a task to perform before this view appears or when a specified value changes.
    nonisolated public func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated,
                                               _ action: @escaping @MainActor @Sendable () async -> Void) -> some View {
        modifier(_TaskModifier(id: AnyHashable(_EquatableBox(value)), priority: priority, action: action))
    }

    /// A named task with an executor preference: the page has one thread, so the task runs as
    /// `task(id:priority:_:)` does and the name and executor are kept by no one.
    @available(macOS 15.0, *)
    nonisolated public func task<T: Equatable>(id value: T, name: String? = nil, executorPreference taskExecutor: any TaskExecutor,
                                               priority: TaskPriority = .userInitiated, file: String = #fileID, line: Int = #line,
                                               _ action: sending @escaping @isolated(any) () async -> Void) -> some View {
        let box = _IsolatedAction(action)
        return modifier(_TaskModifier(id: AnyHashable(_EquatableBox(value)), priority: priority, action: { await box.run() }))
    }

    /// Custom actions for a section, shown after its content (iOS shows them as items after the
    /// section's rows; here they follow the section).
    /// Disfavored: a tab section's `sectionActions` (TabContent) wins where both apply.
    @_disfavoredOverload
    nonisolated public func sectionActions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        _SectionActions(section: self, actions: content())
    }
}

/// A section and its `sectionActions`, one after the other.
public struct _SectionActions<Owner: View, Actions: View> {
    package let section: Owner
    package let actions: Actions
    package init(section: Owner, actions: Actions) {
        self.section = section
        self.actions = actions
    }
}

extension _SectionActions: View {
    public var body: some View {
        section
        actions
    }
}

/// To a container reading sections, the actions belong to the section (its `actions`); other
/// pieces keep them after them, as the body does.
extension _SectionActions: _StructuralView {
    package func _structure() -> [_Structural] {
        let pieces = _Subviews.structure(of: section)
        guard pieces.count == 1, case .section(let id, let header, let content, let footer, var values) = pieces[0] else {
            return pieces + _Subviews.structure(of: actions)
        }
        values[_SectionActionsKey.self] = AnyView(actions)
        return [.section(id: id, header: header, content: content, footer: footer, values: values)]
    }
}

/// An action whose isolation travels with it, handed to the task modifier's main-actor runner.
package final class _IsolatedAction: @unchecked Sendable {
    package let run: @isolated(any) () async -> Void
    package init(_ run: sending @escaping @isolated(any) () async -> Void) { self.run = run }
}

/// Wraps an `Equatable` value so it can be compared through `AnyHashable`.
package struct _EquatableBox<T: Equatable>: Hashable {
    package let value: T
    package init(_ value: T) { self.value = value }
    package func hash(into hasher: inout Hasher) {}
    package static func == (lhs: Self, rhs: Self) -> Bool { lhs.value == rhs.value }
}
