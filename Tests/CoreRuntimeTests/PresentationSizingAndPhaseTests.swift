// A presentation sizing proposes a size from its content (the fitted one its content's ideal size
// along the dimensions it fits, the others the platform's), scene phases order from hidden to
// focused, hand gesture shortcuts compare, and a button border shape names its inset shape.
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
private struct HalfWidth: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: root.sizeThatFits(.unspecified).width / 2, height: nil)
    }
}

@Suite struct PresentationSizingAndPhaseTests {
    private let root = PresentationSizingRoot(measure: { proposal in
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 480)
    })

    @Test func sizingsProposeFromTheirContent() {
        let context = PresentationSizingContext()
        #expect(FittedPresentationSizing().proposedSize(for: root, context: context) == ProposedViewSize(width: 320, height: 480))
        #expect(FittedPresentationSizing().fitted(horizontal: false, vertical: true).proposedSize(for: root, context: context) == ProposedViewSize(width: nil, height: 480))
        #expect(AutomaticPresentationSizing().proposedSize(for: root, context: context) == .unspecified)
        #expect(PagePresentationSizing().proposedSize(for: root, context: context) == .unspecified)
        #expect(FormPresentationSizing().proposedSize(for: root, context: context) == .unspecified)
        #expect(HalfWidth().proposedSize(for: root, context: context) == ProposedViewSize(width: 160, height: nil))
    }

    @Test func scenePhasesOrderFromHiddenToFocused() {
        #expect(ScenePhase.background < .inactive && ScenePhase.inactive < .active)
        #expect([ScenePhase.active, .background, .inactive].sorted() == [.background, .inactive, .active])
        #expect(ScenePhase.active > .background)
    }

    @Test func smallDeclarationsCompare() {
        #expect(HandGestureShortcut.primaryAction == .primaryAction)
        #expect(ButtonBorderShape.InsetShape.self == _InsetShape<ButtonBorderShape>.self)
    }
}
#endif
