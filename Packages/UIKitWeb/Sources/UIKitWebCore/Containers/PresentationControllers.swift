// Presentation controllers (Docs/elements/UIKit/Presentation.md): `UISheetPresentationController`
// holds a sheet's detents, grabber and corner radius; `UIPopoverPresentationController` a
// popover's source and arrow directions (a popover adapts to a sheet on the iPhone unless its
// delegate says otherwise). The presentation container reads them when it lays the presented
// view out (Containers/UIAlertController.swift).

/// The delegate of an adaptive presentation (dismissal callbacks and the adapted style).
@preconcurrency @MainActor
public protocol UIAdaptivePresentationControllerDelegate: AnyObject {
    func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle
    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool
    func presentationControllerWillDismiss(_ presentationController: UIPresentationController)
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController)
    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController)
}

extension UIAdaptivePresentationControllerDelegate {
    public func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle { .automatic }
    public func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        adaptivePresentationStyle(for: controller)
    }
    public func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool { true }
    public func presentationControllerWillDismiss(_ presentationController: UIPresentationController) {}
    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {}
    public func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {}
}

extension UIPresentationController {
    /// The presented view's container, once presented.
    public var containerView: UIView? { presentedViewController.presentationContainer }
    public var presentedView: UIView? { presentedViewController.viewIfLoaded }

    /// The delegate hearing of dismissals (a sheet's or a popover's).
    var adaptiveDelegate: (any UIAdaptivePresentationControllerDelegate)? { delegate }
}

/// A sheet's detents, grabber and corners.
@preconcurrency @MainActor
open class UISheetPresentationController: UIPresentationController {
    /// A height a sheet rests at.
    public struct Detent: Hashable, Sendable {
        public struct Identifier: Hashable, Sendable, RawRepresentable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public init(_ rawValue: String) { self.rawValue = rawValue }
            public static let medium = Identifier("com.apple.UIKit.medium")
            public static let large = Identifier("com.apple.UIKit.large")
        }
        public let identifier: Identifier
        /// The height for a custom detent, given the container's maximum detent value.
        package let resolver: (@MainActor (CGFloat) -> CGFloat?)?

        package init(identifier: Identifier, resolver: (@MainActor (CGFloat) -> CGFloat?)?) {
            self.identifier = identifier
            self.resolver = resolver
        }

        public static func medium() -> Detent { Detent(identifier: .medium, resolver: nil) }
        public static func large() -> Detent { Detent(identifier: .large, resolver: nil) }
        /// A detent whose height `resolver` gives from the context: the sheet's largest height
        /// (`maximumDetentValue`) and the container's traits. Nil leaves the detent out.
        @MainActor
        public static func custom(identifier: Identifier? = nil, resolver: @escaping @MainActor (any UISheetPresentationControllerDetentResolutionContext) -> CGFloat?) -> Detent {
            customCount += 1
            return Detent(identifier: identifier ?? Identifier("custom-\(customCount)"), resolver: { maximum in
                resolver(_DetentResolutionContext(maximumDetentValue: maximum, containerTraitCollection: UIScreen.main.traitCollection))
            })
        }

        /// The detent's height in a context: a custom detent's resolver's, the medium detent's
        /// half and the large detent's whole of the maximum.
        @MainActor
        public func resolvedValue(in context: any UISheetPresentationControllerDetentResolutionContext) -> CGFloat? {
            if let resolver { return resolver(context.maximumDetentValue) }
            return identifier == .medium ? context.maximumDetentValue / 2 : context.maximumDetentValue
        }
        @MainActor private static var customCount = 0

        public static func == (lhs: Detent, rhs: Detent) -> Bool { lhs.identifier == rhs.identifier }
        public func hash(into hasher: inout Hasher) { hasher.combine(identifier) }
    }

    open var detents: [Detent] = [.large()] { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var selectedDetentIdentifier: Detent.Identifier? { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var largestUndimmedDetentIdentifier: Detent.Identifier? { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var prefersGrabberVisible = false { didSet { presentedViewController.presentationContainer?.setNeedsDisplay() } }
    open var preferredCornerRadius: CGFloat? { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var prefersScrollingExpandsWhenScrolledToEdge = true
    open var prefersEdgeAttachedInCompactHeight = false
    open var widthFollowsPreferredContentSizeWhenEdgeAttached = false
    open var prefersPageSizing = true

    /// The detent the sheet rests at: the selected one, else the first.
    var currentDetent: Detent? {
        if let selectedDetentIdentifier, let detent = detents.first(where: { $0.identifier == selectedDetentIdentifier }) { return detent }
        return detents.first
    }

    /// Runs `changes` (detent selection and the like) and lays the sheet out again.
    open func animateChanges(_ changes: () -> Void) {
        changes()
        presentedViewController.presentationContainer?.setNeedsLayout()
    }
}

/// What a custom detent's resolver is told: the largest height a sheet can have and the traits
/// of the container it is in.
@preconcurrency @MainActor
public protocol UISheetPresentationControllerDetentResolutionContext: AnyObject {
    var containerTraitCollection: UITraitCollection { get }
    var maximumDetentValue: CGFloat { get }
}

@MainActor final class _DetentResolutionContext: UISheetPresentationControllerDetentResolutionContext {
    let maximumDetentValue: CGFloat
    let containerTraitCollection: UITraitCollection
    init(maximumDetentValue: CGFloat, containerTraitCollection: UITraitCollection) {
        self.maximumDetentValue = maximumDetentValue
        self.containerTraitCollection = containerTraitCollection
    }
}

@preconcurrency @MainActor
public protocol UISheetPresentationControllerDelegate: UIAdaptivePresentationControllerDelegate {
    func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheetPresentationController: UISheetPresentationController)
}

extension UISheetPresentationControllerDelegate {
    public func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheetPresentationController: UISheetPresentationController) {}
}

/// The directions a popover's arrow may point.
public struct UIPopoverArrowDirection: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let up = UIPopoverArrowDirection(rawValue: 1 << 0)
    public static let down = UIPopoverArrowDirection(rawValue: 1 << 1)
    public static let left = UIPopoverArrowDirection(rawValue: 1 << 2)
    public static let right = UIPopoverArrowDirection(rawValue: 1 << 3)
    public static let any: UIPopoverArrowDirection = [.up, .down, .left, .right]
    public static let unknown = UIPopoverArrowDirection(rawValue: UInt.max)
}

/// A popover's source and arrow.
@preconcurrency @MainActor
open class UIPopoverPresentationController: UIPresentationController {
    open weak var sourceView: UIView? { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var sourceRect = CGRect.null { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    /// A bar button item (or any item) the popover is anchored to.
    open weak var barButtonItem: UIBarButtonItem? { didSet { presentedViewController.presentationContainer?.setNeedsLayout() } }
    open var permittedArrowDirections: UIPopoverArrowDirection = .any
    open var canOverlapSourceViewRect = false
    open var passthroughViews: [UIView]?
    open var backgroundColor: UIColor?
    open var popoverLayoutMargins = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
    /// The direction the arrow points once presented.
    public internal(set) var arrowDirection: UIPopoverArrowDirection = .unknown

    /// The rectangle the popover points at, in `container` (the presentation container over the
    /// window). A bar button item is found among the window's bars (a navigation bar or a
    /// toolbar), not inside the container, which holds only the presented card.
    func sourceFrame(in container: UIView) -> CGRect? {
        if let sourceView {
            let rect = sourceRect.isNull ? sourceView.bounds : sourceRect
            return sourceView.convert(rect, to: container)
        }
        if let barButtonItem {
            // An item with a custom view points at that view, not at the slot holding it.
            if let custom = barButtonItem.customView, custom.window != nil, !custom.isDescendant(of: container) {
                return custom.convert(custom.bounds, to: container)
            }
            let root = container.window ?? container
            let platter = root.firstDescendant { view in
                !view.isDescendant(of: container) && (view as? BarPlatterButton)?.item === barButtonItem
            }
            if let platter { return platter.convert(platter.bounds, to: container) }
        }
        return nil
    }

    /// Whether the popover stays a popover on the iPhone (the delegate answers `.none`).
    var staysPopover: Bool {
        guard let delegate else { return false }
        return delegate.adaptivePresentationStyle(for: self, traitCollection: presentedViewController.traitCollection) == .none
    }
}

@preconcurrency @MainActor
public protocol UIPopoverPresentationControllerDelegate: UIAdaptivePresentationControllerDelegate {
    func prepareForPopoverPresentation(_ popoverPresentationController: UIPopoverPresentationController)
    func popoverPresentationControllerShouldDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) -> Bool
    func popoverPresentationControllerDidDismissPopover(_ popoverPresentationController: UIPopoverPresentationController)
}

extension UIPopoverPresentationControllerDelegate {
    public func prepareForPopoverPresentation(_ popoverPresentationController: UIPopoverPresentationController) {}
    public func popoverPresentationControllerShouldDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) -> Bool { true }
    public func popoverPresentationControllerDidDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) {}
}

extension UIView {
    /// The first view in the subtree (depth first) satisfying `predicate`.
    func firstDescendant(where predicate: (UIView) -> Bool) -> UIView? {
        for subview in subviews {
            if predicate(subview) { return subview }
            if let found = subview.firstDescendant(where: predicate) { return found }
        }
        return nil
    }
}
