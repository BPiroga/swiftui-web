// UIColorWell: a 28 pt round swatch of the selected colour (a light grey disc when none is
// selected). Tapping it presents a UIColorPickerViewController on the selected colour (the host's
// colour chooser, Containers/SystemSheets.swift); each colour picked there becomes
// `selectedColor`, and `.valueChanged` fires, as it does when an app sets the colour.
import WebFoundation   // NSCoder, for init?(coder:)

/// A control that displays a color picker.
@preconcurrency @MainActor
open class UIColorWell: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open var title: String?
    open var supportsAlpha = true
    open var selectedColor: UIColor? {
        didSet {
            setNeedsDisplay()
            sendActions(for: .valueChanged)
        }
    }

    static let size = CGSize(width: 28, height: 28)

    /// The picker the well presented, while it is open.
    private(set) var presentedPicker: UIColorPickerViewController?
    private lazy var pickerRelay = _ColorWellPickerRelay(well: self)

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        setContentHuggingPriority(.defaultHigh, for: .horizontal)
        setContentHuggingPriority(.defaultHigh, for: .vertical)
    }

    override open func sizeThatFits(_ size: CGSize) -> CGSize { Self.size }
    override open var intrinsicContentSize: CGSize { Self.size }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let side = min(bounds.width, bounds.height, Self.size.width)
        guard side > 0 else { return }
        let origin = CGPoint(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2)
        let disc = context.absoluteRect(CGRect(origin: origin, size: CGSize(width: side, height: side)))
        let empty = UIColor(_light: RGBA(r: 120, g: 120, b: 128, a: 0.2), _dark: RGBA(r: 120, g: 120, b: 128, a: 0.36))
        list.append(.fillRRect(disc, cornerRadius: side / 2, (selectedColor ?? empty).rgba(for: style)))
    }

    /// A tap (or assistive activation) opens the picker, after the app's own actions run.
    override open func sendActions(for controlEvents: UIControl.Event) {
        super.sendActions(for: controlEvents)
        if controlEvents.contains(.primaryActionTriggered) { presentPicker() }
    }

    /// Presents the colour picker on the selected colour from the well's view controller (the
    /// topmost one it presents), once at a time.
    private func presentPicker() {
        guard isEnabled, presentedPicker == nil, var presenter = nearestViewController ?? window?.rootViewController else { return }
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed { presenter = presented }
        let picker = UIColorPickerViewController()
        picker.selectedColor = selectedColor ?? .white
        picker.supportsAlpha = supportsAlpha
        picker.title = title
        picker.delegate = pickerRelay
        presentedPicker = picker
        presenter.present(picker, animated: true)
    }

    /// The nearest view controller up the responder chain.
    private var nearestViewController: UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }

    /// The picker picked (the well takes the colour) or closed (the well can open it again).
    fileprivate func pickerDidSelect(_ color: UIColor) { selectedColor = color }
    fileprivate func pickerDidFinish() { presentedPicker = nil }

    override func decorateSemantics(_ node: inout SemanticsNode) {
        if node.label.isEmpty { node.label = title ?? "Color" }
    }
}

/// The delegate of the picker a well presents: picks go to the well, and its closing lets the
/// well open another.
@MainActor
final class _ColorWellPickerRelay: NSObject, UIColorPickerViewControllerDelegate {
    private weak var well: UIColorWell?

    init(well: UIColorWell) {
        self.well = well
        super.init()
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        well?.pickerDidSelect(color)
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        well?.pickerDidFinish()
    }
}
