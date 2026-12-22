// Swipe actions and editing controls (Docs/elements/UIKit/TableView.md): the contextual
// actions a row reveals when swiped, and the delete / insert controls and reorder grip of a
// table in editing mode. Measured on the iPhone SE simulator (uikit/table/editing).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// An action a swiped row shows as a button.
@preconcurrency @MainActor
open class UIContextualAction {
    public enum Style: Int, Sendable { case normal = 0, destructive }
    public typealias Handler = (UIContextualAction, UIView, @escaping (Bool) -> Void) -> Void
    public let style: Style
    open var title: String?
    open var image: UIImage?
    open var backgroundColor: UIColor?
    let handler: Handler
    public init(style: Style, title: String?, handler: @escaping Handler) {
        self.style = style
        self.title = title
        self.handler = handler
        backgroundColor = style == .destructive ? .systemRed : .systemGray
    }
}

/// The actions a row shows on one side.
@preconcurrency @MainActor
open class UISwipeActionsConfiguration {
    public let actions: [UIContextualAction]
    open var performsFirstActionWithFullSwipe = true
    public init(actions: [UIContextualAction]) { self.actions = actions }
}

/// A revealed action's button: its colour behind a 17 pt white title (under the action's image,
/// drawn in white), at least 74 wide.
@preconcurrency @MainActor
final class SwipeActionButton: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    let action: UIContextualAction
    static let font = UIFont.systemFont(ofSize: 17)
    static let minimumWidth: CGFloat = 74
    init(action: UIContextualAction) {
        self.action = action
        super.init(frame: .zero)
        accessibilityLabel = action.title
    }
    var preferredWidth: CGFloat {
        let text = action.title.map { UILabel.measuredWidth(of: $0, font: Self.font) } ?? 0
        let image = action.image.map { Self.imageSize($0).width } ?? 0
        return max(Self.minimumWidth, max(text, image) + 32)
    }
    /// The image's size in the button: its own, scaled down to fit 30 pt (approximate).
    static func imageSize(_ image: UIImage) -> CGSize {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return .zero }
        let fit = min(1, 30 / max(size.width, size.height))
        return CGSize(width: (size.width * fit).rounded(), height: (size.height * fit).rounded())
    }

    /// The colour, then the image in white (centred, or above the title with 4 pt between) and
    /// the white title.
    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        list.append(.fillRect(rect, (action.backgroundColor ?? .systemGray).rgba(for: style)))
        let white = RGBA(r: 255, g: 255, b: 255)
        let font = Self.font
        let title = action.title.flatMap { $0.isEmpty ? nil : $0 }
        let imageSize = action.image.map(Self.imageSize) ?? .zero
        let gap: CGFloat = title != nil && imageSize.height > 0 ? 4 : 0
        let contentHeight = imageSize.height + gap + (title != nil ? font.lineHeight : 0)
        let top = ((bounds.height - contentHeight) / 2).rounded()
        if let image = action.image, imageSize.height > 0 {
            let frame = CGRect(x: ((bounds.width - imageSize.width) / 2).rounded(), y: top, width: imageSize.width, height: imageSize.height)
            UIImageView.paint(image, in: context.absoluteRect(frame), tint: white, scale: context.scale, style: style, into: &list)
        }
        guard let title else { return }
        let width = UILabel.measuredWidth(of: title, font: font)
        let baseline = context.origin.y + top + imageSize.height + gap + font.ascender
        list.append(.drawText(title, DisplayFont(font.resolved), origin: CGPoint(x: context.origin.x + ((bounds.width - width) / 2).rounded(), y: baseline), white))
    }
}
