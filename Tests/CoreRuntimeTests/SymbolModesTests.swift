// Symbol colour and variable-value modes, material active appearance, window activation
// events, Assistive Access icons, the in-app open-URL action and variable-value image forms.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Seen {
    var color: SymbolColorRenderingMode??
    var variable: SymbolVariableValueMode??
    var material: MaterialActiveAppearance?
    var activation: Bool??
    var openURL: OpenURLAction?
}

private struct Probe: View {
    let seen: Seen
    @Environment(\.symbolColorRenderingMode) private var color
    @Environment(\.symbolVariableValueMode) private var variable
    @Environment(\.materialActiveAppearance) private var material
    @Environment(\._allowsWindowActivationEvents) private var activation
    @Environment(\.openURL) private var openURL
    var body: some View {
        seen.color = .some(color)
        seen.variable = .some(variable)
        seen.material = material
        seen.activation = .some(activation)
        seen.openURL = openURL
        return Color.clear
    }
}

@Suite @MainActor struct SymbolModesTests {
    private func mount<V: View>(_ view: V) {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 100, height: 100))
    }

    @Test func defaultsAreAutomatic() {
        let seen = Seen()
        mount(Probe(seen: seen))
        #expect(seen.color == .some(nil) && seen.variable == .some(nil))
        #expect(seen.material == .automatic && seen.activation == .some(nil))
    }

    @Test func modifiersSetTheModes() {
        let seen = Seen()
        mount(Probe(seen: seen).symbolColorRenderingMode(.gradient).symbolVariableValueMode(.draw).materialActiveAppearance(.matchWindow))
        #expect(seen.color == .some(.gradient) && seen.variable == .some(.draw) && seen.material == .matchWindow)
        #expect(SymbolColorRenderingMode.flat != .gradient && SymbolVariableValueMode.color != .draw)
        #expect(Set([MaterialActiveAppearance.automatic, .active, .inactive, .matchWindow].map(\.tag)).count == 4)
    }

    @Test func theOutermostWindowActivationValueWins() {
        let seen = Seen()
        mount(Probe(seen: seen).allowsWindowActivationEvents(true).allowsWindowActivationEvents(false))
        #expect(seen.activation == .some(false))
        // nil leaves the choice to an inner value.
        mount(Probe(seen: seen).allowsWindowActivationEvents(true).allowsWindowActivationEvents(nil))
        #expect(seen.activation == .some(true))
    }

    @Test func inAppOpenURLAsksTheSystem() throws {
        let seen = Seen()
        mount(Probe(seen: seen).onOpenURL(prefersInApp: true).assistiveAccessNavigationIcon(systemImage: "star")
            .assistiveAccessNavigationIcon(Image(systemName: "star")))
        let handler = try #require(seen.openURL?.handler)
        let url = try #require(URL(string: "https://example.com"))
        guard case .systemAction(let other) = handler(url).kind else { Issue.record("not a system action"); return }
        #expect(other == nil)
        guard case .systemAction(let modified) = OpenURLAction.Result.systemAction(url, prefersInApp: false).kind else { Issue.record("not a system action"); return }
        #expect(modified == url)
    }

    @Test func backgroundExtensionKeepsTheViewsFrame() {
        let runtime = Runtime()
        runtime.mount(VStack(spacing: 0) {
            Color.red.frame(width: 40, height: 20).backgroundExtensionEffect()._probe("extended")
            Color.blue.frame(width: 40, height: 20)._probe("next")
        })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["extended"] == CGRect(x: 80, y: 30, width: 40, height: 20))
        #expect(runtime.probeFrames["next"] == CGRect(x: 80, y: 50, width: 40, height: 20))
    }

    @Test func cornerOffsetAndDefaultGlassShapeKeepTheViewsFrame() {
        let runtime = Runtime()
        runtime.mount(VStack(spacing: 0) {
            Color.red.frame(width: 40, height: 20).containerCornerOffset([.top, .leading], sizeToFit: true)._probe("offset")
            Color.blue.frame(width: 40, height: 20).glassEffect(.regular, in: DefaultGlassEffectShape())._probe("glass")
        })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["offset"] == CGRect(x: 80, y: 30, width: 40, height: 20))
        #expect(runtime.probeFrames["glass"] == CGRect(x: 80, y: 50, width: 40, height: 20))
        let rect = CGRect(x: 0, y: 0, width: 100, height: 40)
        #expect(DefaultGlassEffectShape().path(in: rect).boundingRect == Capsule().path(in: rect).boundingRect)
    }

    @Test func textVariantsKeepTheWidestText() {
        #expect(Text("Fifteen minutes").textVariant(.sizeDependent).resolvedString == "Fifteen minutes")
        #expect(Text("Fifteen minutes").textVariant(.fixed).resolvedString == "Fifteen minutes")
    }

    @Test func variableValueImageForms() {
        let labeled = Image("gauge", variableValue: 0.5, label: Text("Level"))
        #expect(labeled._accessibilityName == "Level")
        let decorative = Image(decorative: "gauge", variableValue: 0.5)
        #expect(decorative._accessibilityName == "" && decorative.isDecorative)
        let symbol = Image(systemName: "speaker.wave.3", variableValue: 0.4).symbolColorRenderingMode(.gradient).symbolVariableValueMode(.draw)
        #expect(symbol.variableValue == 0.4)
    }
}
#endif
