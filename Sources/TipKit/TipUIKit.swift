// UIKit's tip views: `TipUIView`, `TipUICollectionViewCell`, `TipUICollectionReusableView` and
// `TipUIPopoverViewController`. Each hosts the tip `TipView` draws (its image, title, message,
// close button and actions, while the tip may show), with the appearance set on the view in
// place of the SwiftUI modifiers (`tipBackground`, `tipCornerRadius`, `tipImageSize`,
// `tipImageStyle`, `tipViewStyle`).
import WebFoundation
import SwiftUI

/// The appearance a UIKit tip view gives its hosted tip.
@MainActor
struct _TipUIAppearance {
    var viewStyle: any TipViewStyle = _DefaultTipViewStyle()
    var backgroundStyle: (any ShapeStyle)?
    var backgroundColor: UIColor?
    var cornerRadius: CGFloat = 13
    var imageSize: CGSize = .zero
    var imageStyle: (any ShapeStyle)?
    var imageColor: UIColor?

    /// The SwiftUI appearance: a background style wins over a background colour; a zero image
    /// size keeps the image's own size.
    @MainActor var resolved: _TipAppearance {
        var appearance = _TipAppearance()
        if !(viewStyle is _DefaultTipViewStyle) { appearance.style = Self.eraseViewStyle(viewStyle) }
        if let backgroundStyle {
            appearance.background = Self.eraseShapeStyle(backgroundStyle)
        } else if let backgroundColor {
            appearance.background = AnyShapeStyle(Color(uiColor: backgroundColor))
        }
        appearance.cornerRadius = cornerRadius
        if imageSize != .zero { appearance.imageSize = imageSize }
        if let imageStyle {
            appearance.imageStyle = Self.eraseShapeStyle(imageStyle)
        } else if let imageColor {
            appearance.imageStyle = AnyShapeStyle(Color(uiColor: imageColor))
        }
        return appearance
    }

    @MainActor private static func eraseViewStyle<S: TipViewStyle>(_ style: S) -> _AnyTipViewStyle {
        _AnyTipViewStyle { configuration in AnyView(style.makeBody(configuration: configuration)) }
    }

    private static func eraseShapeStyle<S: ShapeStyle>(_ style: S) -> AnyShapeStyle { AnyShapeStyle(style) }
}

/// The SwiftUI content a UIKit tip view hosts.
struct _TipUIContent: View {
    var tip: AnyTip?
    var arrowEdge: Edge?
    var action: (Tips.Action) -> Void
    var appearance: _TipAppearance

    var body: some View {
        Group {
            if let tip {
                TipView(tip, arrowEdge: arrowEdge, action: action)
            }
        }
        .environment(\._tipAppearance, appearance)
    }
}

/// The hosting controller behind a UIKit tip view, rebuilt as the tip or its appearance change.
@MainActor
final class _TipUIHost {
    var tip: AnyTip? { didSet { refresh() } }
    var arrowEdge: Edge? { didSet { refresh() } }
    var actionHandler: (Tips.Action) -> Void = { _ in } { didSet { refresh() } }
    var appearance = _TipUIAppearance() { didSet { refresh() } }
    let controller: UIHostingController<_TipUIContent>

    init() {
        controller = UIHostingController(rootView: _TipUIContent(tip: nil, arrowEdge: nil, action: { _ in }, appearance: _TipAppearance()))
        controller.sizingOptions = [.intrinsicContentSize]
    }

    var content: _TipUIContent {
        _TipUIContent(tip: tip, arrowEdge: arrowEdge, action: actionHandler, appearance: appearance.resolved)
    }

    func refresh() { controller.rootView = content }

    /// Puts the hosted tip in the view, filling it.
    func install(in view: UIView) {
        let hosted: UIView = controller.view
        hosted.frame = view.bounds
        hosted.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hosted.backgroundColor = nil
        view.addSubview(hosted)
    }

    /// The tip's size within the width given (its ideal width when none is given).
    func size(fitting size: CGSize) -> CGSize {
        let width = size.width > 0 && size.width < UIView.layoutFittingExpandedSize.width ? size.width : UIView.layoutFittingExpandedSize.width
        return controller.sizeThatFits(in: CGSize(width: width, height: UIView.layoutFittingExpandedSize.height))
    }
}

// MARK: - TipUIView

/// A tip shown inline in a UIKit layout while its status is available.
open class TipUIView: UIView {
    let host = _TipUIHost()

    /// A view showing the tip, pointing at `arrowEdge` (drawn in place here), calling the
    /// handler with the action the person picks.
    public init(_ tip: some Tip, arrowEdge: Edge? = nil, actionHandler: @escaping (Tips.Action) -> Void = { _ in }) {
        super.init(frame: .zero)
        host.tip = AnyTip(tip)
        host.arrowEdge = arrowEdge
        host.actionHandler = actionHandler
        host.install(in: self)
    }

    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    /// How the view draws its tip.
    open var viewStyle: any TipViewStyle {
        get { host.appearance.viewStyle }
        set { host.appearance.viewStyle = newValue }
    }
    /// The panel behind the tip (wins over `backgroundColor`).
    open var backgroundStyle: (any ShapeStyle)? {
        get { host.appearance.backgroundStyle }
        set { host.appearance.backgroundStyle = newValue }
    }
    /// The colour of the panel behind the tip.
    open override var backgroundColor: UIColor? {
        get { host.appearance.backgroundColor }
        set { host.appearance.backgroundColor = newValue }
    }
    /// The corner radius of the tip's panel.
    open var cornerRadius: CGFloat {
        get { host.appearance.cornerRadius }
        set { host.appearance.cornerRadius = newValue }
    }
    /// The size of the tip's image (zero: the image's own size).
    open var imageSize: CGSize {
        get { host.appearance.imageSize }
        set { host.appearance.imageSize = newValue }
    }
    /// The style of the tip's image, a colour or a gradient (nil: the tint).
    open var imageStyle: (any ShapeStyle)? {
        get { host.appearance.imageStyle }
        set { host.appearance.imageStyle = newValue }
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { host.size(fitting: size) }
    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: host.size(fitting: bounds.size).height)
    }
}

// MARK: - Collection views

/// A collection view cell that shows a tip while its status is available.
open class TipUICollectionViewCell: UICollectionViewCell {
    let host = _TipUIHost()

    #if canImport(ObjectiveC)
    public override init(frame: CGRect) {
        super.init(frame: frame)
        host.install(in: contentView)
    }
    #else
    public required init(frame: CGRect) {
        super.init(frame: frame)
        host.install(in: contentView)
    }
    #endif

    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    /// Shows the tip (nothing for nil), pointing at `arrowEdge`, calling the handler with the
    /// action the person picks.
    open func configureTip(_ tip: (any Tip)?, arrowEdge: Edge? = nil, actionHandler: @escaping (Tips.Action) -> Void = { _ in }) {
        host.arrowEdge = arrowEdge
        host.actionHandler = actionHandler
        host.tip = tip.map(AnyTip.init)
    }

    /// How the cell draws its tip.
    open var viewStyle: any TipViewStyle {
        get { host.appearance.viewStyle }
        set { host.appearance.viewStyle = newValue }
    }
    /// The panel behind the tip (wins over `backgroundColor`).
    open var backgroundStyle: (any ShapeStyle)? {
        get { host.appearance.backgroundStyle }
        set { host.appearance.backgroundStyle = newValue }
    }
    /// The colour of the panel behind the tip.
    open override var backgroundColor: UIColor? {
        get { host.appearance.backgroundColor }
        set { host.appearance.backgroundColor = newValue }
    }
    /// The corner radius of the tip's panel.
    open var cornerRadius: CGFloat {
        get { host.appearance.cornerRadius }
        set { host.appearance.cornerRadius = newValue }
    }
    /// The size of the tip's image (zero: the image's own size).
    open var imageSize: CGSize {
        get { host.appearance.imageSize }
        set { host.appearance.imageSize = newValue }
    }
    /// The style of the tip's image, a colour or a gradient (nil: the tint).
    open var imageStyle: (any ShapeStyle)? {
        get { host.appearance.imageStyle }
        set { host.appearance.imageStyle = newValue }
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { host.size(fitting: size) }
}

/// A collection view header, footer or other supplementary view that shows a tip while its
/// status is available.
open class TipUICollectionReusableView: UICollectionReusableView {
    let host = _TipUIHost()

    #if canImport(ObjectiveC)
    public override init(frame: CGRect) {
        super.init(frame: frame)
        host.install(in: self)
    }
    #else
    public required init(frame: CGRect) {
        super.init(frame: frame)
        host.install(in: self)
    }
    #endif

    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    /// Shows the tip (nothing for nil), pointing at `arrowEdge`, calling the handler with the
    /// action the person picks.
    open func configureTip(_ tip: (any Tip)?, arrowEdge: Edge? = nil, actionHandler: @escaping (Tips.Action) -> Void = { _ in }) {
        host.arrowEdge = arrowEdge
        host.actionHandler = actionHandler
        host.tip = tip.map(AnyTip.init)
    }

    /// How the view draws its tip.
    open var viewStyle: any TipViewStyle {
        get { host.appearance.viewStyle }
        set { host.appearance.viewStyle = newValue }
    }
    /// The panel behind the tip.
    open var backgroundStyle: (any ShapeStyle)? {
        get { host.appearance.backgroundStyle }
        set { host.appearance.backgroundStyle = newValue }
    }
    /// The corner radius of the tip's panel.
    open var cornerRadius: CGFloat {
        get { host.appearance.cornerRadius }
        set { host.appearance.cornerRadius = newValue }
    }
    /// The size of the tip's image (zero: the image's own size).
    open var imageSize: CGSize {
        get { host.appearance.imageSize }
        set { host.appearance.imageSize = newValue }
    }
    /// The colour of the tip's image (nil: the tint).
    open var imageStyle: UIColor? {
        get { host.appearance.imageColor }
        set { host.appearance.imageColor = newValue }
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { host.size(fitting: size) }
}

// MARK: - TipUIPopoverViewController

/// A tip presented in a popover from a view or bar button item, with `present(_:animated:)`.
open class TipUIPopoverViewController: UIViewController {
    let host = _TipUIHost()

    /// The view or bar button item the popover points at.
    open var sourceItem: AnyObject? { didSet { applySource() } }
    /// The popover's delegate (`.none` from its adaptive style keeps it a popover on the iPhone).
    open weak var presentationDelegate: (any UIPopoverPresentationControllerDelegate)? { didSet { applySource() } }

    /// A popover showing the tip from `sourceItem` (a view or a bar button item), calling the
    /// handler with the action the person picks.
    public init(_ tip: some Tip, sourceItem: AnyObject? = nil, actionHandler: @escaping (Tips.Action) -> Void = { _ in }) {
        super.init(nibName: nil, bundle: nil)
        host.tip = AnyTip(tip)
        host.actionHandler = actionHandler
        self.sourceItem = sourceItem
        modalPresentationStyle = .popover
        applySource()
    }

    /// A popover with no tip (the app sets none here; it shows nothing).
    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        super.init(nibName: nibName, bundle: bundle)
        modalPresentationStyle = .popover
    }

    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open override func loadView() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 120))
        host.install(in: view)
        self.view = view
        updatePreferredSize()
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applySource()
        updatePreferredSize()
    }

    /// How the popover draws its tip.
    open var viewStyle: any TipViewStyle {
        get { host.appearance.viewStyle }
        set { host.appearance.viewStyle = newValue; updatePreferredSize() }
    }
    /// The panel behind the tip (wins over `backgroundColor`).
    open var backgroundStyle: (any ShapeStyle)? {
        get { host.appearance.backgroundStyle }
        set { host.appearance.backgroundStyle = newValue }
    }
    /// The colour of the panel behind the tip (and of the popover).
    open var backgroundColor: UIColor? {
        get { host.appearance.backgroundColor }
        set {
            host.appearance.backgroundColor = newValue
            if modalPresentationStyle == .popover { popoverPresentationController?.backgroundColor = newValue }
        }
    }
    /// The size of the tip's image (zero: the image's own size).
    open var imageSize: CGSize {
        get { host.appearance.imageSize }
        set { host.appearance.imageSize = newValue; updatePreferredSize() }
    }
    /// The colour of the tip's image (nil: the tint).
    open var imageStyle: UIColor? {
        get { host.appearance.imageColor }
        set { host.appearance.imageColor = newValue }
    }

    private func applySource() {
        guard modalPresentationStyle == .popover, let popover = popoverPresentationController else { return }
        if let view = sourceItem as? UIView {
            popover.sourceView = view
            popover.barButtonItem = nil
        } else if let item = sourceItem as? UIBarButtonItem {
            popover.barButtonItem = item
            popover.sourceView = nil
        }
        if let presentationDelegate { popover.delegate = presentationDelegate }
    }

    private func updatePreferredSize() {
        let size = host.size(fitting: CGSize(width: 320, height: 0))
        if size.width > 0, size.height > 0 { preferredContentSize = size }
    }
}
