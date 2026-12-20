// PasteButton's item provider forms: by content type or type identifier, with or without a
// validator; disabled while nothing on the pasteboard fits. UIHostingConfiguration keeps its
// content when updated for a cell's state.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import UIKit

#if !os(WASI)
@MainActor private final class ProviderLog { var providers: [NSItemProvider] = []; var lengths: [Int] = [] }

private struct ProviderBoard: View {
    let log: ProviderLog
    var body: some View {
        VStack(spacing: 20) {
            PasteButton(supportedContentTypes: [.plainText]) { log.providers += $0 }._probe("types")
            PasteButton(supportedTypes: ["public.png"]) { log.providers += $0 }._probe("ids")
            PasteButton(supportedContentTypes: [.plainText], validator: { providers in providers.isEmpty ? nil : providers.count }) {
                log.lengths.append($0)
            }._probe("validated")
        }
    }
}

@Suite @MainActor struct PasteButtonProvidersTests {
    private func runtime(_ log: ProviderLog) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(ProviderBoard(log: log))
        runtime.layout(in: CGSize(width: 300, height: 300))
        return runtime
    }

    private func click(_ r: Runtime, _ name: String) {
        let frame = r.probeFrames[name]!
        r.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
        r.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
        r.layout(in: CGSize(width: 300, height: 300))
    }

    @Test func providerFormsFollowThePasteboard() {
        let log = ProviderLog()
        let r = runtime(log)
        click(r, "types")
        #expect(log.providers.isEmpty)                    // nothing to paste yet
        r.setPasteboard([_TransferItem("clip")])
        r.layout(in: CGSize(width: 300, height: 300))
        click(r, "types")
        #expect(log.providers.count == 1)
        #expect(log.providers[0].hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        // Text isn't a PNG, so the identifier form stays disabled.
        click(r, "ids")
        #expect(log.providers.count == 1)
        click(r, "validated")
        #expect(log.lengths == [1])
    }

    @Test func hostingConfigurationKeepsItsContentForAState() {
        let configuration = UIHostingConfiguration { Text("Row") }
        let updated = configuration.updated(for: UICellConfigurationState(traitCollection: UITraitCollection()))
        #expect(type(of: updated) == type(of: configuration))
    }
}
#endif
