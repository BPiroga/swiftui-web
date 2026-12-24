/// The iOS navigation bar's title as a control (#649): a title bound to a string, or one with a
/// `toolbarTitleMenu`, shows a chevron; pressing it opens the title menu, whose Rename (the
/// system's, or the app's `RenameButton`) turns the title into a field that edits the binding as
/// the user types and goes back to the title on submit or when focus leaves.

/// A `toolbarTitleMenu` the navigation stack finds in its top screen's subtree.
@MainActor
package protocol _ToolbarTitleMenuProviding: _Declaring {
    var _titleMenu: AnyView { get }
}

/// Records a `toolbarTitleMenu`; transparent for layout.
@MainActor
package final class ToolbarTitleMenuNode<Content: View>: UnaryLayoutModifierNode<Content, _ToolbarTitleMenuModifier>, _ToolbarTitleMenuProviding {
    package var _titleMenu: AnyView { modifier.content }
}

/// The title control the stack mounts in the inline band.
struct _IOSBarTitleView: View {
    let title: String
    let binding: Binding<String>?
    let menu: AnyView?
    let renaming: Bool
    let setRenaming: @MainActor (Bool) -> Void

    var body: some View {
        if renaming, let binding {
            _IOSBarRenameField(text: binding, finish: { setRenaming(false) })
        } else {
            let setRenaming = setRenaming
            Menu {
                if let menu { menu } else { RenameButton() }
            } label: {
                HStack(spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .environment(\.rename, binding == nil ? nil : RenameAction { setRenaming(true) })
        }
    }
}

/// The rename field: focused when it appears, done on submit or when it loses focus.
struct _IOSBarRenameField: View {
    let text: Binding<String>
    let finish: @MainActor () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        let finish = finish
        TextField("Title", text: text)
            .font(.headline)
            .multilineTextAlignment(.center)
            .focused($focused)
            .onSubmit { finish() }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { finish() }
            }
            .onAppear { focused = true }
    }
}
