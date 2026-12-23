// Where iOS 27 puts a confirmation dialog (ios/dialog/source, top-trailing, bottom-leading,
// measured on the simulator): above its source, else below it, 13 away and 9.5 inside the
// window's sides; centred on a source that leaves room on neither side (ios/dialog/basic).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct IOSDialogPlacementTests {
    private func panel(_ alignment: Alignment, onButton: Bool = true) -> (panel: CGRect, source: CGRect) {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [:])
        let button = Button("Options") {}
        runtime.mount(ZStack(alignment: alignment) {
            Color.white
            if onButton {
                button.confirmationDialog("Item options", isPresented: .constant(true), titleVisibility: .visible) { Button("Copy") {} }
            } else {
                button
            }
        }
        .confirmationDialog("Whole", isPresented: .constant(!onButton), titleVisibility: .visible) { Button("Copy") {} })
        runtime.layout(in: CGSize(width: 375, height: 667))
        let source = runtime.root.descendants(where: { $0 is TextNode }).first?.frameInRoot ?? .zero
        return (runtime.presentations.first?.panel ?? .zero, source)
    }

    @Test func aDialogSitsAboveItsSourceWhenThereIsRoom() {
        let (panel, source) = panel(.center)
        #expect(panel.width == 241)
        #expect(panel.midX == 187.5)
        #expect(abs(source.minY - 13 - panel.maxY) <= 0.25)
    }

    @Test func aDialogUnderTheTopEdgeGoesBelowItsSourceAndStaysInsideTheWindow() {
        let (panel, source) = panel(.topTrailing)
        #expect(panel.maxX == 365.5)
        #expect(abs(panel.minY - source.maxY - 13) <= 0.25)
    }

    @Test func aDialogAtTheLeadingEdgeKeepsItsMargin() {
        let (panel, source) = panel(.bottomLeading)
        #expect(panel.minX == 9.5)
        #expect(abs(source.minY - 13 - panel.maxY) <= 0.25)
    }

    @Test func aSourceFillingTheWindowCentresTheDialog() {
        let (panel, _) = panel(.center, onButton: false)
        #expect(panel.midX == 187.5)
        #expect(abs(panel.midY - 333.5) <= 0.5)
    }
}
