// The iOS 27 alert and confirmation dialog as measured on the simulator (ios/alert/basic,
// ios/alert/stacked, ios/dialog/basic; Docs/elements/iOS.md): two alert buttons share a row as
// 140 pt capsules 8 apart, 16 from the card's sides; the texts sit 30 in; a dialog leaves its
// cancel button out and draws nothing for it.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct IOSAlertLooksTests {
    private func present(_ view: some View, drawsText: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        #if !os(WASI)
        if drawsText { runtime.textEngine = MetricsTextEngine() }
        #endif
        runtime.mount(ZStack { Color.white; view })
        runtime.layout(in: CGSize(width: 375, height: 667))
        return runtime
    }

    private func texts(_ runtime: Runtime) -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for presentation in runtime.presentations {
            for node in presentation.content.descendants(where: { $0 is TextNode }) {
                if let text = node as? TextNode { frames[text.view.resolvedString] = node.frameInRoot }
            }
        }
        return frames
    }

    @Test func twoAlertButtonsShareARowEightApart() {
        let runtime = present(Text("root").alert("Delete the item?", isPresented: .constant(true)) {
            Button("Delete", role: .destructive) {}
            Button("Cancel", role: .cancel) {}
        } message: { Text("This cannot be undone.") })
        let panel = runtime.presentations.first?.panel ?? .zero
        let frames = texts(runtime)
        #expect(panel.width == 320 && panel.minX == 27.5)
        // The capsules: 16 in, 140 wide, 8 apart; the cancel button first. Their titles are centred.
        #expect(abs((frames["Cancel"]?.midX ?? 0) - (panel.minX + 16 + 70)) <= 0.25)
        #expect(abs((frames["Delete"]?.midX ?? 0) - (panel.minX + 16 + 140 + 8 + 70)) <= 0.25)
        // The title and the message start 30 in, the title 26 below the card's top.
        #expect(frames["Delete the item?"]?.minX == panel.minX + 30)
        #expect(frames["This cannot be undone."]?.minX == panel.minX + 30)
        #expect(frames["Delete the item?"]?.minY == panel.minY + 26)
    }

    @Test func threeAlertButtonsStackWithCancelLast() {
        let runtime = present(Text("root").alert("Unsaved changes", isPresented: .constant(true)) {
            Button("Save") {}
            Button("Discard", role: .destructive) {}
            Button("Cancel", role: .cancel) {}
        })
        let panel = runtime.presentations.first?.panel ?? .zero
        let frames = texts(runtime)
        for title in ["Save", "Discard", "Cancel"] { #expect(abs((frames[title]?.midX ?? 0) - panel.midX) <= 0.25) }
        // 48 pt capsules 8 apart.
        #expect(abs((frames["Discard"]?.midY ?? 0) - (frames["Save"]?.midY ?? 0) - 56) <= 0.25)
        #expect(abs((frames["Cancel"]?.midY ?? 0) - (frames["Discard"]?.midY ?? 0) - 56) <= 0.25)
    }

    #if !os(WASI)   // MetricsTextEngine (ChartsTests) is not built for WASI
    @Test func aDialogDrawsNothingForItsCancelButton() {
        let runtime = present(Text("root").confirmationDialog("Item options", isPresented: .constant(true), titleVisibility: .visible) {
            Button("Copy") {}
            Button("Cancel", role: .cancel) {}
        }, drawsText: true)
        let drawn = runtime.render(scale: 2).commands.compactMap { command -> String? in
            if case .drawText(let string, _, _, _) = command { return string }
            return nil
        }
        #expect(drawn.contains("Copy") && drawn.contains("Item options"))
        #expect(!drawn.contains("Cancel") && !drawn.contains("C"))
    }
    #endif
}
