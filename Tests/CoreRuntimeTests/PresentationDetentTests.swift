// PresentationDetent is a struct, as in SwiftUI (CriticalMaps imports
// `struct SwiftUI.PresentationDetent`), with custom detents told apart by their type.
import Testing
import struct SwiftUI.PresentationDetent
import SwiftUI
import SwiftUIWebCore

@Suite struct PresentationDetentTests {
    struct Third: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { context.maxDetentValue / 3 }
    }
    struct Compact: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { context.isEnabled ? 120 : nil }
    }

    @Test func detentsAreValuesFromStaticMembers() {
        let set: Set<PresentationDetent> = [.medium, .large, .fraction(0.25), .height(200), .custom(Third.self)]
        #expect(set.count == 5)
        #expect(set.contains(.medium) && set.contains(.large))
        #expect(PresentationDetent.fraction(0.25) == .fraction(0.25))
        #expect(PresentationDetent.fraction(0.25) != .fraction(0.5))
        #expect(PresentationDetent.height(200) != .fraction(200))
        #expect(PresentationDetent.custom(Third.self) == .custom(Third.self))
        #expect(PresentationDetent.custom(Third.self) != .custom(Compact.self))
    }

    @Test func customDetentsReadTheirContext() {
        var environment = EnvironmentValues()
        let context = PresentationDetent.Context(maxDetentValue: 600, environment: environment)
        #expect(Third.height(in: context) == 200)
        #expect(Compact.height(in: context) == 120)
        environment.isEnabled = false
        #expect(Compact.height(in: PresentationDetent.Context(maxDetentValue: 600, environment: environment)) == nil)
    }
}

#if !os(WASI)
/// An iOS sheet that offers no `large` detent rests at the smallest of its detents' heights,
/// counted up from the window's bottom edge; a custom detent's `height(in:)` gets the large
/// detent's height (the window less the sheet's top inset) as `maxDetentValue`, and one that
/// returns nil is left out (issue #642).
@Suite @MainActor struct SheetDetentHeightTests {
    struct Third: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { context.maxDetentValue / 3 }
    }
    struct Hidden: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { nil }
    }

    struct Presenter: View {
        let detents: Set<PresentationDetent>
        var body: some View {
            Color.clear.sheet(isPresented: .constant(true)) {
                Text("Sheet").presentationDetents(detents)
            }
        }
    }

    /// The sheet card's top edge in a 375×667 iOS window.
    private func cardTop(_ detents: Set<PresentationDetent>) throws -> CGFloat {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.mount(Presenter(detents: detents))
        runtime.layout(in: CGSize(width: 375, height: 667))
        runtime.layout(in: CGSize(width: 375, height: 667))
        let sheet = try #require(runtime.presentations.first)
        return sheet.panel.minY
    }

    @Test func aCustomDetentSetsTheSheetsHeight() throws {
        let largest: CGFloat = 667 - 21
        #expect(try cardTop([.custom(Third.self)]) == 667 - largest / 3)
    }

    @Test func aCustomDetentThatReturnsNilIsLeftOut() throws {
        #expect(try cardTop([.custom(Hidden.self)]) == 21)
        #expect(try cardTop([.custom(Third.self), .custom(Hidden.self)]) == 667 - (667 - 21) / 3)
    }

    @Test func theSmallestDetentIsWhereTheSheetRests() throws {
        #expect(try cardTop([.medium, .height(200)]) == 667 - 200)
        #expect(try cardTop([.medium]) == 667 - (667 * 351.0 / 667).rounded())
        #expect(try cardTop([.fraction(0.5)]) == 667 - (646 * 0.5).rounded())
        // The smallest wins even with `.large` in the set: the card opens at medium and grows.
        #expect(try cardTop([.medium, .large]) == 667 - (667 * 351.0 / 667).rounded())
    }
}
#endif
