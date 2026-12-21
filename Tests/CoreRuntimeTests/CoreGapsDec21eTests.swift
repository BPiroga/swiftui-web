// EnvironmentValues.backgroundStyle reads what backgroundStyle(_:) set, and a transaction
// carries a scroll target anchor.
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct CoreGapsDec21eTests {
    @Test func theEnvironmentReadsTheBackgroundStyle() {
        var environment = EnvironmentValues()
        #expect(environment.backgroundStyle == nil)
        environment.backgroundStyle = AnyShapeStyle(Color.red)
        #expect(environment._backgroundStyle != nil)
    }

    @Test func aTransactionCarriesAScrollTargetAnchor() {
        var transaction = Transaction()
        #expect(transaction.scrollTargetAnchor == nil)
        transaction.scrollTargetAnchor = .bottom
        #expect(transaction.scrollTargetAnchor == .bottom)
    }

    @Test func theKerningKeyHasApplesName() {
        #expect(AttributeScopes.SwiftUIAttributes.KerningAttribute.name == AttributeScopes.SwiftUIAttributes.KernAttribute.name)
    }
}
