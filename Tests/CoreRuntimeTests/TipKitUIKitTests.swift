// TipKit's UIKit views keep the appearance set on them and host the tip, the popover tip points
// at its source item, the identifiers carry their ID types, and a notification service
// extension's subclass edits a request's content.
#if !os(WASI)
import Foundation
import Testing
import SwiftUI
import TipKit
import UserNotifications

private struct BookmarkTip: Tip {
    var title: Text { Text("Bookmark this post") }
    var message: Text? { Text("Find it later under Saved.") }
    var image: Image? { Image(systemName: "bookmark") }
}

@Suite @MainActor
struct TipKitUIKitTests {
    @Test func tipViewKeepsItsAppearance() {
        let view = TipUIView(BookmarkTip(), arrowEdge: .top)
        #expect(view.cornerRadius == 13)
        #expect(view.imageSize == .zero)
        #expect(view.imageStyle == nil)
        #expect(view.backgroundStyle == nil)
        #expect(!(view.viewStyle is MiniTipViewStyle))
        view.cornerRadius = 20
        view.imageSize = CGSize(width: 32, height: 32)
        view.imageStyle = Color.orange   // any ShapeStyle, as on Apple's TipUIView
        view.backgroundColor = .systemGray6
        view.backgroundStyle = Color.blue
        view.viewStyle = MiniTipViewStyle()
        #expect(view.cornerRadius == 20)
        #expect(view.imageSize == CGSize(width: 32, height: 32))
        #expect(view.imageStyle != nil)
        #expect(view.backgroundColor != nil)
        #expect(view.backgroundStyle != nil)
        #expect(view.viewStyle is MiniTipViewStyle)
        // The tip is hosted in the view.
        #expect(!view.subviews.isEmpty)
    }

    @Test func collectionViewsTakeATip() {
        let cell = TipUICollectionViewCell(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        cell.configureTip(BookmarkTip(), arrowEdge: .bottom) { _ in }
        cell.cornerRadius = 8
        cell.backgroundColor = .white
        cell.imageStyle = LinearGradient(colors: [.orange, .red], startPoint: .top, endPoint: .bottom)
        #expect(cell.imageStyle is LinearGradient)
        #expect(cell.cornerRadius == 8)
        #expect(cell.backgroundColor != nil)
        #expect(!cell.contentView.subviews.isEmpty)
        cell.configureTip(nil)

        let header = TipUICollectionReusableView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        header.configureTip(BookmarkTip())
        header.imageSize = CGSize(width: 24, height: 24)
        #expect(header.imageSize == CGSize(width: 24, height: 24))
        #expect(!header.subviews.isEmpty)
    }

    @Test func popoverPointsAtItsSource() {
        let button = UIView(frame: CGRect(x: 10, y: 10, width: 44, height: 44))
        let controller = TipUIPopoverViewController(BookmarkTip(), sourceItem: button) { _ in }
        #expect(controller.modalPresentationStyle == .popover)
        #expect(controller.sourceItem === button)
        #expect(controller.popoverPresentationController?.sourceView === button)
        controller.backgroundColor = .systemBackground
        #expect(controller.popoverPresentationController?.backgroundColor != nil)

        let other = UIView(frame: .zero)
        controller.sourceItem = other
        #expect(controller.popoverPresentationController?.sourceView === other)

        let empty = TipUIPopoverViewController(nibName: nil, bundle: nil)
        #expect(empty.modalPresentationStyle == .popover)
    }

    @Test func identifiersAreStrings() {
        let tipID: AnyTip.ID = AnyTip(BookmarkTip()).id
        let eventID: Tips.Event<Tips.EmptyDonation>.ID = Tips.Event(id: "opened").id
        #expect(tipID.hasSuffix("BookmarkTip"))
        #expect(eventID == "opened")
    }
}

@Suite struct NotificationServiceExtensionTests {
    final class Decrypting: UNNotificationServiceExtension, @unchecked Sendable {
        override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
            let content = request.content.mutableCopy()
            content.title = "Decrypted: " + content.title
            contentHandler(content)
        }
    }

    @Test func subclassEditsTheContent() {
        let content = UNMutableNotificationContent()
        content.title = "New reply"
        let request = UNNotificationRequest(identifier: "reply", content: content, trigger: nil)
        var delivered: UNNotificationContent?
        Decrypting().didReceive(request) { delivered = $0 }
        #expect(delivered?.title == "Decrypted: New reply")

        var unchanged: UNNotificationContent?
        UNNotificationServiceExtension().didReceive(request) { unchanged = $0 }
        #expect(unchanged?.title == "New reply")
        UNNotificationServiceExtension().serviceExtensionTimeWillExpire()
    }
}
#endif
