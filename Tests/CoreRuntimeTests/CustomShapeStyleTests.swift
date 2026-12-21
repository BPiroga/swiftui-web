// ShapeStyle has Resolved and resolve(in:): an app's style resolves to another style in the
// current environment, and fills and colours paint what it resolves to (a gradient too); the
// system styles stay primitive.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
/// Red in light mode, blue in dark mode.
private struct SchemeStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.colorScheme == .dark ? Color.blue : Color.red
    }
}

/// An app style over another app style.
private struct Nested: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> SchemeStyle { SchemeStyle() }
}

private struct Fade: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)
    }
}

@Suite @MainActor struct CustomShapeStyleTests {
    @Test func appStylesResolveInTheirEnvironment() {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        #expect(SchemeStyle().resolveColor(in: light) == Color.red.resolve(in: light))
        #expect(SchemeStyle().resolveColor(in: dark) == Color.blue.resolve(in: dark))
        #expect(Nested().resolveColor(in: dark) == Color.blue.resolve(in: dark))
        // The system styles are primitive.
        #expect(FillShapeStyle.Resolved.self == Never.self)
        #expect(SelectionShapeStyle()._resolvedCustomStyle(in: light) == nil)
    }

    private func painted<V: View>(_ view: V) -> [String] {
        let runtime = Runtime()
        runtime.mount(view.environment(\.colorScheme, .dark))
        runtime.layout(in: CGSize(width: 100, height: 100))
        return runtime.render(scale: 1).commands.map(\.description)
    }

    @Test func fillsPaintWhatTheStyleResolvesTo() {
        let custom = painted(Rectangle().fill(SchemeStyle()).frame(width: 40, height: 40))
        let plain = painted(Rectangle().fill(Color.blue).frame(width: 40, height: 40))
        #expect(!custom.isEmpty && custom == plain)
        let fade = painted(Rectangle().fill(Fade()).frame(width: 40, height: 40))
        #expect(fade.contains { $0.hasPrefix("fillGradient") })
    }
}
#endif
