// The iOS 26 drag and drop values (sessions, configurations, operation sets, proposals) and the
// session form of dropDestination, which a disabled destination turns away.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite struct DragDropSessionValueTests {
    final class Drag {}

    @Test func operationSetsCombine() {
        let set: DropOperation.Set = [.copy, .move]
        #expect(set.contains(.copy) && set.contains(.move) && !set.contains(.delete))
        #expect(set.description == "[copy, move]")
        #expect(DropOperation.Set(rawValue: set.rawValue) == set)
        #expect(DropOperation.Set.forbidden != .cancel)
    }

    @Test func proposalsKeepBothOperations() {
        let plain = DropProposal(operation: .move)
        #expect(plain.operation == .move && plain.operationOutsideApplication == nil)
        let split = DropProposal(withinApplication: .move, outsideApplication: .copy)
        #expect(split.operation == .move && split.operationOutsideApplication == .copy)
        #expect(split.debugDescription == "DropProposal(withinApplication: move, outsideApplication: copy)")
    }

    @Test func phasesDescribeThemselves() {
        #expect(DragSession.Phase.ended(.move).description == "ended(move)")
        #expect(DragSession.Phase.initial != .active)
        #expect(DropSession.Phase.entering.description == "entering")
        #expect(DropSession.Phase.ended(.copy) == .ended(.copy))
        #expect(DropSession.Phase.ended(.copy) != .ended(.move))
    }

    @Test func configurationsAlwaysAllowCopy() {
        let move = DragConfiguration(allowMove: true)
        #expect(move.operationsWithinApp.allowAlias == false)
        #expect(move.debugDescription == "DragConfiguration(withinApp: [copy, move])")
        var within = DragConfiguration.OperationsWithinApp(allowCopy: false, allowMove: true, allowDelete: true)
        within.allowAlias = true
        let custom = DragConfiguration(operationsWithinApp: within, operationsOutsideApp: .init(allowCopy: false))
        #expect(custom.debugDescription == "DragConfiguration(withinApp: [move, delete, alias])")
        var drop = DropConfiguration(operation: .move)
        #expect(drop.operation == .move && drop.acceptedItemCount == nil)
        drop.acceptedItemCount = 2
        #expect(drop.acceptedItemCount == 2)
    }

    @Test func sessionIDsNeverMatchAppKitDrags() {
        let id = DropSession.ID(rawValue: 3)
        #expect(id == DropSession.ID(rawValue: 3) && !id.matches(Drag()))
        #expect(!DragSession.ID(rawValue: 1).matches(Drag()))
    }
}

#if !os(WASI)
@Suite @MainActor struct DropSessionDestinationTests {
    final class Log {
        var dropped: [(String, DropSession)] = []
    }

    struct Board: View {
        let log: Log
        let enabled: Bool
        var body: some View {
            HStack(spacing: 40) {
                Color.red.frame(width: 40, height: 40).draggable("hello")._probe("source")
                Color.blue.frame(width: 80, height: 80)
                    .dropDestination(for: String.self, isEnabled: enabled) { items, session in
                        log.dropped.append((items[0], session))
                    }
                    ._probe("target")
            }
        }
    }

    private func drop(enabled: Bool) -> Log {
        let log = Log()
        let r = Runtime()
        r.mount(Board(log: log, enabled: enabled))
        r.layout(in: CGSize(width: 320, height: 200))
        let source = r.probeFrames["source"]!, target = r.probeFrames["target"]!
        r.pointerDown(at: CGPoint(x: source.midX, y: source.midY))
        r.pointerMoved(to: CGPoint(x: source.midX + 10, y: source.midY + 10))
        r.pointerMoved(to: CGPoint(x: target.minX + 30, y: target.minY + 20))
        r.pointerUp(at: CGPoint(x: target.minX + 30, y: target.minY + 20))
        return log
    }

    @Test func sessionFormDeliversTheValueAndSession() {
        let log = drop(enabled: true)
        #expect(log.dropped.count == 1)
        guard let first = log.dropped.first else { return }
        let value = first.0, session = first.1
        #expect(value == "hello")
        #expect(session.location == CGPoint(x: 30, y: 20))
        #expect(session.size == CGSize(width: 80, height: 80))
        #expect(session.itemsCount == 1 && session.phase == .ended(.copy))
        // The drag started on the board, so the session knows it is the app's own.
        #expect(session.suggestedOperations == .copy && session.localSession != nil)
    }

    @Test func eachDropIsASessionOfItsOwn() {
        // Two drags from the board, then one from outside the page: three ids, and only the
        // board's drags have a local session.
        let log = Log()
        let r = Runtime()
        r.mount(Board(log: log, enabled: true))
        r.layout(in: CGSize(width: 320, height: 200))
        let source = r.probeFrames["source"]!, target = r.probeFrames["target"]!
        for _ in 0..<2 {
            r.pointerDown(at: CGPoint(x: source.midX, y: source.midY))
            r.pointerMoved(to: CGPoint(x: source.midX + 10, y: source.midY + 10))
            r.pointerMoved(to: CGPoint(x: target.minX + 30, y: target.minY + 20))
            r.pointerUp(at: CGPoint(x: target.minX + 30, y: target.minY + 20))
        }
        #expect(r.externalDrop(items: [ExternalDragItem(type: "text/plain", text: "outside")], at: CGPoint(x: target.midX, y: target.midY)))
        #expect(log.dropped.map(\.0) == ["hello", "hello", "outside"])
        guard log.dropped.count == 3 else { return }
        let ids = log.dropped.map(\.1.id)
        #expect(Set(ids).count == 3)
        #expect(log.dropped[0].1.localSession != nil && log.dropped[1].1.localSession != nil)
        #expect(log.dropped[2].1.localSession == nil)
    }

    @Test func disabledDestinationTakesNothing() {
        #expect(drop(enabled: false).dropped.isEmpty)
    }

    @Test func dragModifiersLeaveTheViewAsItIs() {
        let r = Runtime()
        r.mount(Color.red.frame(width: 40, height: 40)
            .dragConfiguration(DragConfiguration(allowMove: true))
            .onDragSessionUpdated { _ in }
            ._probe("box"))
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(r.probeFrames["box"]?.size == CGSize(width: 40, height: 40))
    }
}
#endif
