// A control style's body when the style has dynamic properties of its own (`@Environment` in a
// `ButtonStyle`, `@State` in a `ToggleStyle`): a node holds the style and gives its properties
// their values before it asks for the body, as SwiftUI does.

/// The body `make` builds from `style`: as it is when the style reads nothing, through a
/// `_StyleBody` otherwise.
@MainActor
package func _styleBody<Style, Body: View>(_ style: Style, _ make: @escaping @MainActor (Style) -> Body) -> AnyView {
    if _DynamicPropertyFields<Style>.shared.fields.isEmpty { return AnyView(make(style)) }
    return AnyView(_StyleBody(style: style, make: make))
}

package struct _StyleBody<Style, Made: View>: View {
    package typealias Body = Never
    package var style: Style
    package let make: @MainActor (Style) -> Made
    package var body: Never { fatalError("_StyleBody is a primitive") }

    package static func _makeNode(_ context: _NodeContext<_StyleBody<Style, Made>>) -> TypedNode<_StyleBody<Style, Made>> {
        StyleBodyNode(context)
    }
}

@MainActor
package final class StyleBodyNode<Style, Made: View>: TypedNode<_StyleBody<Style, Made>> {
    private var child: TypedNode<Made>?
    private var propertyStorage: AnyObject?

    package init(_ context: _NodeContext<_StyleBody<Style, Made>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        evaluateBody()
    }

    /// The configuration in `make` cannot be compared: the body follows every update.
    override package func update(view: _StyleBody<Style, Made>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        evaluateBody()
    }

    private func evaluateBody() {
        _DynamicPropertyFields<Style>.installAll(into: &view.style, node: self, slot: &propertyStorage)
        let view = view
        let body = _trackingObservation(for: self) { view.make(view.style) }
        if let child {
            child.update(view: body, environment: environment)
        } else {
            child = Made._makeNode(_NodeContext(view: body, parent: self, environment: environment))
        }
    }

    override package var structuralChildren: [ViewNode] { child.map { [$0] } ?? [] }
    override package var layoutChildren: [ViewNode] { child?.layoutChildren ?? [] }
    override package var nodeDescription: String { "Style<\(_shortTypeName(Style.self))>" }
}
