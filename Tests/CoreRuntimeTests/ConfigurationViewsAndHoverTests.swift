// A custom label or form style that wraps the standard view (`Label(configuration)`,
// `Form(configuration)`) draws it in the default style instead of recursing into itself; a hover
// effect made from a custom effect keeps the pointer look its body resolves to.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct Framed: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration).padding(3)._probe("label")
    }
}

private struct Padded: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        Form(configuration).padding(5)._probe("form")
    }
}

private struct Lifted: CustomHoverEffect {
    func body(content: Content) -> some CustomHoverEffect { LiftHoverEffect() }
}

@Suite @MainActor struct ConfigurationViewsAndHoverTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 300))
        return runtime
    }

    @Test func configurationInitializersDrawTheDefaultLabelAndForm() {
        let r = runtime(VStack {
            Label("Inbox", systemImage: "tray").labelStyle(Framed())
            Form { Text("Row") }.formStyle(Padded())
        })
        #expect(r.probeFrames["label"] != nil)
        #expect(r.probeFrames["form"] != nil)
    }

    @Test func aHoverEffectKeepsItsCustomEffectsLook() {
        #expect(HoverEffect(Lifted()) == .lift)
        #expect(HoverEffect(HighlightHoverEffect()) == .highlight)
        #expect(HoverEffect(EmptyHoverEffect()) != .automatic)
        #expect(HoverEffect(LiftHoverEffect().hoverEffectDisabled()) == HoverEffect(EmptyHoverEffect()))
    }

    @Test func smallFormsAreAccepted() {
        let r = runtime(VStack {
            Text("A").backgroundExtensionEffect(isEnabled: false)._probe("extension")
            Text("B").allowsWindowActivationEvents()._probe("activation")
        })
        #expect(r.probeFrames["extension"] != nil && r.probeFrames["activation"] != nil)
        #expect(GaugeStyleConfiguration.MarkedValueLabel.self != GaugeStyleConfiguration.Label.self as Any.Type)
    }
}
#endif
