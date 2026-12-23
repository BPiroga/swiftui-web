// Transaction.scrollTargetAnchor: a scroll position written in a transaction with an anchor
// aligns its target to that anchor instead of scrolling the least distance.
import Testing
import SwiftUI

@Observable
private final class AnchorModel {
    var id: Int? = 0
}

private struct AnchoredRows: View {
    let model: AnchorModel
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<30, id: \.self) { index in
                    Color.blue.frame(width: 100, height: 20)._probe("row\(index)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: Binding(get: { model.id }, set: { model.id = $0 }))
    }
}

@MainActor
private final class ProxyHolder {
    var proxy: ScrollViewProxy?
}

/// The same rows driven through a ScrollViewReader's proxy instead of a binding.
private struct ReaderRows: View {
    let holder: ProxyHolder
    var body: some View {
        ScrollViewReader { proxy in
            let _ = { holder.proxy = proxy }()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<30, id: \.self) { index in
                        Color.blue.frame(width: 100, height: 20)._probe("row\(index)").id(index)
                    }
                }
            }
        }
    }
}

@Suite @MainActor struct ScrollTargetAnchorTests {
    private let size = CGSize(width: 300, height: 200)

    @Test func aTransactionAnchorAlignsTheTarget() {
        let model = AnchorModel()
        let runtime = Runtime()
        runtime.mount(AnchoredRows(model: model))
        runtime.layout(in: size)
        var transaction = Transaction()
        transaction.scrollTargetAnchor = .top
        withTransaction(transaction) { model.id = 20 }
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row20"]?.minY == 0)
        // Without one the next write scrolls the least distance again: row 27, already in view,
        // stays where it is rather than moving to the top.
        model.id = 27
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row27"]?.minY == 140)
    }

    private func scrolled(_ scroll: (ScrollViewProxy) -> Void) -> CGRect? {
        let holder = ProxyHolder()
        let runtime = Runtime()
        runtime.mount(ReaderRows(holder: holder))
        runtime.layout(in: size)
        guard let proxy = holder.proxy else { return nil }
        scroll(proxy)
        runtime.layout(in: size)
        return runtime.probeFrames["row20"]
    }

    @Test func aTransactionAnchorAlignsAProxyScroll() {
        // Unanchored, row 20 scrolls the least distance: its bottom meets the viewport's.
        #expect(scrolled { $0.scrollTo(20) }?.minY == 180)
        // The transaction's anchor aligns it to the top, like an explicit anchor does.
        #expect(scrolled { proxy in withTransaction(\.scrollTargetAnchor, .top) { proxy.scrollTo(20) } }?.minY == 0)
        #expect(scrolled { $0.scrollTo(20, anchor: .top) }?.minY == 0)
        // An explicit anchor wins over the transaction's.
        #expect(scrolled { proxy in withTransaction(\.scrollTargetAnchor, .top) { proxy.scrollTo(20, anchor: .bottom) } }?.minY == 180)
    }
}
