#if !os(WASI)
import Foundation   // Thread's dictionary keeps the container shape per thread off the browser
#endif

// The built-in shapes and their insets. Path element order matches SwiftUI's (measured in
// `Docs/elements/Shape.md`) so `trim` and `description` agree with it.

/// Insetting hook: the built-ins define what "inset" means (rounded rectangles also shrink their
/// corner radii, as SwiftUI does).
public protocol _InsetPathProviding: Shape {
    nonisolated func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path
}

extension _InsetPathProviding {
    nonisolated public func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path {
        path(in: rect.insetBy(dx: amount, dy: amount))
    }
}

/// A built-in shape inset by an amount; insetting again accumulates. Lays out like a plain
/// shape (an inset circle takes the whole proposal, measured in `Docs/elements/Shape.md`).
@frozen
public struct _InsetShape<Base: _InsetPathProviding> {
    public var shape: Base
    public var amount: CGFloat

    @inlinable public init(shape: Base, amount: CGFloat) {
        self.shape = shape
        self.amount = amount
    }
}

extension _InsetShape: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path { shape._insetPath(in: rect, by: amount) }
    nonisolated public func _insetPath(in rect: CGRect, by extra: CGFloat) -> Path { shape._insetPath(in: rect, by: amount + extra) }
    nonisolated public func inset(by extra: CGFloat) -> _InsetShape<Base> { _InsetShape(shape: shape, amount: amount + extra) }

    public typealias AnimatableData = AnimatablePair<Base.AnimatableData, CGFloat>
    public var animatableData: AnimatableData {
        get { .init(shape.animatableData, amount) }
        set { shape.animatableData = newValue.first; amount = newValue.second }
    }
}

extension _InsetShape: Sendable where Base: Sendable {}

// MARK: - Rectangle

/// A rectangular shape aligned inside the frame of the view containing it.
@frozen
public struct Rectangle: Sendable {
    @inlinable nonisolated public init() {}
}

extension Rectangle: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path { Path(rect) }
    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<Rectangle> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<Rectangle>
    public typealias AnimatableData = EmptyAnimatableData
}

// MARK: - RoundedRectangle

/// A rectangular shape with rounded corners, aligned inside the frame of the view containing it.
@frozen
public struct RoundedRectangle: Sendable {
    public var cornerSize: CGSize
    public var style: RoundedCornerStyle

    @inlinable nonisolated public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }

    @inlinable nonisolated public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }
}

extension RoundedRectangle: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerSize: cornerSize, style: style)
    }

    /// Insetting shrinks the corner radii by the same amount.
    nonisolated public func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path {
        let size = CGSize(width: max(0, cornerSize.width - amount), height: max(0, cornerSize.height - amount))
        return Path(roundedRect: rect.insetBy(dx: amount, dy: amount), cornerSize: size, style: style)
    }

    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<RoundedRectangle> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<RoundedRectangle>

    public typealias AnimatableData = CGSize.AnimatableData
    public var animatableData: AnimatableData {
        get { cornerSize.animatableData }
        set { cornerSize.animatableData = newValue }
    }
}

// MARK: - UnevenRoundedRectangle

/// A rectangular shape with rounded corners of different radii.
@frozen
public struct UnevenRoundedRectangle: Sendable {
    public var cornerRadii: RectangleCornerRadii
    public var style: RoundedCornerStyle

    @inlinable nonisolated public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.cornerRadii = cornerRadii
        self.style = style
    }

    @inlinable nonisolated public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0,
                           topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {
        self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius,
                                                    bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }
}

extension UnevenRoundedRectangle: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadii: cornerRadii, style: style)
    }

    nonisolated public func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path {
        let r = cornerRadii
        let radii = RectangleCornerRadii(topLeading: max(0, r.topLeading - amount), bottomLeading: max(0, r.bottomLeading - amount),
                                         bottomTrailing: max(0, r.bottomTrailing - amount), topTrailing: max(0, r.topTrailing - amount))
        return Path(roundedRect: rect.insetBy(dx: amount, dy: amount), cornerRadii: radii, style: style)
    }

    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<UnevenRoundedRectangle> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<UnevenRoundedRectangle>

    public typealias AnimatableData = RectangleCornerRadii.AnimatableData
    public var animatableData: AnimatableData {
        get { cornerRadii.animatableData }
        set { cornerRadii.animatableData = newValue }
    }
}

// MARK: - ConcentricRectangle

/// A rectangle whose corners are concentric with its container's (`containerShape`): each
/// concentric corner takes the container's radius at that corner less the view's distance from
/// it, no less than its minimum, and a fixed corner keeps its radius; `isUniform` gives every
/// corner the largest. Inside a container shape without corner radii (a circle, a custom shape)
/// all-concentric corners draw that shape inset, as `ContainerRelativeShape` does; without a
/// container a concentric corner takes its minimum (decision 0021: unmeasured).
@frozen
public struct ConcentricRectangle: Sendable {
    public var topLeadingCorner: Edge.Corner.Style
    public var topTrailingCorner: Edge.Corner.Style
    public var bottomLeadingCorner: Edge.Corner.Style
    public var bottomTrailingCorner: Edge.Corner.Style
    public var isUniform: Bool

    /// A rectangle with every corner concentric with its container's.
    nonisolated public init() { self.init(corners: .concentric, isUniform: false) }

    nonisolated public init(corners: Edge.Corner.Style = .concentric, isUniform: Bool = false) {
        self.init(topLeadingCorner: corners, topTrailingCorner: corners, bottomLeadingCorner: corners,
                  bottomTrailingCorner: corners, isUniform: isUniform)
    }

    nonisolated public init(topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                            bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: bottomLeadingCorner,
                  bottomTrailingCorner: bottomTrailingCorner, isUniform: false)
    }

    nonisolated init(topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style,
                     bottomTrailingCorner: Edge.Corner.Style, isUniform: Bool) {
        self.topLeadingCorner = topLeadingCorner
        self.topTrailingCorner = topTrailingCorner
        self.bottomLeadingCorner = bottomLeadingCorner
        self.bottomTrailingCorner = bottomTrailingCorner
        self.isUniform = isUniform
    }

    nonisolated package var corners: [Edge.Corner.Style] { [topLeadingCorner, topTrailingCorner, bottomLeadingCorner, bottomTrailingCorner] }

    /// The corner radii, inset by `amount`: a concentric corner takes the container's radius at
    /// that corner less the view's distance from that corner (`container`, the container's radii
    /// and each corner's distance: top leading, top trailing, bottom leading, bottom trailing), at
    /// least its minimum; without a container, its minimum. A corner further from the container's
    /// than its radius comes out square, whatever the near corners do.
    nonisolated func radii(insetBy amount: CGFloat, container: (radii: RectangleCornerRadii, insets: [CGFloat])? = nil) -> RectangleCornerRadii {
        let outer = container.map { [$0.radii.topLeading, $0.radii.topTrailing, $0.radii.bottomLeading, $0.radii.bottomTrailing] }
        var r = corners.enumerated().map { index, style -> CGFloat in
            switch style.kind {
            case .fixed(let radius): return max(0, radius - amount)
            case .concentric(let minimum):
                guard let outer, let container else { return max(0, minimum - amount) }
                return max(0, max(minimum, outer[index] - container.insets[index]) - amount)
            }
        }
        if isUniform, let largest = r.max() { r = Array(repeating: largest, count: 4) }
        return RectangleCornerRadii(topLeading: r[0], bottomLeading: r[2], bottomTrailing: r[3], topTrailing: r[1])
    }
}

extension ConcentricRectangle: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path { _insetPath(in: rect, by: 0) }

    nonisolated public func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path {
        if let resolution = ContainerRelativeShape._resolution {
            if let outer = resolution.radii {
                return Path(roundedRect: rect.insetBy(dx: amount, dy: amount),
                            cornerRadii: radii(insetBy: amount, container: (outer, resolution.cornerInsets)), style: .continuous)
            }
            // A container shape without corner radii (a circle, a custom shape): its inset shape.
            if !isUniform, corners.allSatisfy({ $0 == .concentric }) {
                return ContainerRelativeShape()._insetPath(in: rect, by: amount)
            }
        }
        return Path(roundedRect: rect.insetBy(dx: amount, dy: amount), cornerRadii: radii(insetBy: amount), style: .continuous)
    }

    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<ConcentricRectangle> { _InsetShape(shape: self, amount: amount) }

    /// The corners' fixed radii and concentric minimums.
    public typealias AnimatableData = RoundedRectangularShapeCorners.AnimatableData
    public var animatableData: AnimatableData {
        get {
            RoundedRectangularShapeCorners(topLeading: topLeadingCorner, topTrailing: topTrailingCorner,
                                           bottomLeading: bottomLeadingCorner, bottomTrailing: bottomTrailingCorner).animatableData
        }
        set {
            var corners = RoundedRectangularShapeCorners(topLeading: topLeadingCorner, topTrailing: topTrailingCorner,
                                                         bottomLeading: bottomLeadingCorner, bottomTrailing: bottomTrailingCorner)
            corners.animatableData = newValue
            topLeadingCorner = corners.topLeading
            topTrailingCorner = corners.topTrailing
            bottomLeadingCorner = corners.bottomLeading
            bottomTrailingCorner = corners.bottomTrailing
        }
    }
}

// MARK: - Circle, Ellipse, Capsule

/// A circle centered on the frame of the view containing it.
@frozen
public struct Circle: Sendable {
    @inlinable nonisolated public init() {}
}

extension Circle: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        return Path(ellipseIn: square)
    }

    /// A circle is as wide as it is tall: the smaller proposed dimension.
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let size = proposal.replacingUnspecifiedDimensions()
        let side = min(size.width, size.height)
        return CGSize(width: side, height: side)
    }

    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<Circle> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<Circle>
    public typealias AnimatableData = EmptyAnimatableData
}

/// An ellipse aligned inside the frame of the view containing it.
@frozen
public struct Ellipse: Sendable {
    @inlinable nonisolated public init() {}
}

extension Ellipse: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path { Path(ellipseIn: rect) }
    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<Ellipse> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<Ellipse>
    public typealias AnimatableData = EmptyAnimatableData
}

/// A capsule shape aligned inside the frame of the view containing it.
@frozen
public struct Capsule: Sendable {
    public var style: RoundedCornerStyle
    @inlinable nonisolated public init(style: RoundedCornerStyle = .continuous) { self.style = style }
}

extension Capsule: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        return Path(roundedRect: rect, cornerRadius: radius, style: style)
    }
    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<Capsule> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<Capsule>
    public typealias AnimatableData = EmptyAnimatableData
}

// MARK: - ContainerRelativeShape, AnyShape

/// A shape that is replaced by an inset version of the current container shape (`containerShape`):
/// the container's shape inset by the smallest distance between the view's edges and the
/// container's, drawn in the view's rect (a 30 pt rounded container with a view padded 10 gives
/// a 20 pt rounded rect; a view padded horizontally only keeps the 30; measured 2026-10-11).
/// Without a container shape it is a rectangle.
@frozen
public struct ContainerRelativeShape: Sendable {
    @inlinable nonisolated public init() {}

    /// The container shape in force while a node resolves its paths (`_withContainerShape`).
    /// `radii` are the container's own corner radii where its shape has them (a rounded, uneven
    /// or capsule rectangle), which concentric corners follow.
    /// A struct rather than a tuple: the objc SDK's assertions build crashes in LoadableByAddress
    /// on the setter of an optional tuple holding a closure and an optional `RectangleCornerRadii`.
    /// Off the browser, paths resolve on many threads at once (the native test suite), so each
    /// thread keeps its own resolution in its thread dictionary; the browser has a single thread
    /// and keeps one stored value (issue 829).
    package static var _resolution: _ContainerResolution? {
        get {
            #if os(WASI)
            return _resolutionStorage
            #else
            return (Thread.current.threadDictionary[_resolutionKey] as? _ContainerResolutionBox)?.resolution
            #endif
        }
        set {
            #if os(WASI)
            _resolutionStorage = newValue
            #else
            Thread.current.threadDictionary[_resolutionKey] = newValue.map(_ContainerResolutionBox.init)
            #endif
        }
    }
    #if os(WASI)
    nonisolated(unsafe) private static var _resolutionStorage: _ContainerResolution?
    #else
    private static let _resolutionKey = "SwiftUIWeb.ContainerRelativeShape.resolution"
    #endif
}

#if !os(WASI)
/// A thread dictionary holds objects.
private final class _ContainerResolutionBox {
    let resolution: _ContainerResolution
    init(_ resolution: _ContainerResolution) { self.resolution = resolution }
}
#endif

/// The container shape in force while a node resolves its paths.
package struct _ContainerResolution {
    package var path: (CGRect, CGFloat) -> Path
    package var inset: CGFloat
    package var radii: RectangleCornerRadii?
    /// How far the view sits from each of the container's corners (top leading, top trailing,
    /// bottom leading, bottom trailing): the larger of its two edges' gaps there.
    package var cornerInsets: [CGFloat] = [0, 0, 0, 0]

    package init(path: @escaping (CGRect, CGFloat) -> Path, inset: CGFloat, radii: RectangleCornerRadii?, cornerInsets: [CGFloat] = [0, 0, 0, 0]) {
        self.path = path
        self.inset = inset
        self.radii = radii
        self.cornerInsets = cornerInsets
    }
}

extension ContainerRelativeShape: InsettableShape, _InsetPathProviding {
    nonisolated public func path(in rect: CGRect) -> Path { _insetPath(in: rect, by: 0) }
    nonisolated public func _insetPath(in rect: CGRect, by amount: CGFloat) -> Path {
        guard let resolution = Self._resolution else { return Path(rect.insetBy(dx: amount, dy: amount)) }
        return resolution.path(rect, resolution.inset + amount)
    }
    nonisolated public func inset(by amount: CGFloat) -> _InsetShape<ContainerRelativeShape> { _InsetShape(shape: self, amount: amount) }
    public typealias InsetShape = _InsetShape<ContainerRelativeShape>
    public typealias AnimatableData = EmptyAnimatableData
}

/// The container shape a `containerShape` modifier sets for its subtree, with the node whose
/// frame is the container's.
@MainActor
package final class _ContainerShapeContext {
    package var path: (CGRect, CGFloat) -> Path
    /// The container shape's corner radii in a rect of the container's size, where it has them.
    package var radii: (CGRect) -> RectangleCornerRadii?
    package weak var node: ViewNode?

    package init<S: InsettableShape>(_ shape: S) {
        path = Self.path(of: shape)
        radii = Self.radii(of: shape)
    }

    package func set<S: InsettableShape>(_ shape: S) {
        path = Self.path(of: shape)
        radii = Self.radii(of: shape)
    }

    private static func radii<S: InsettableShape>(of shape: S) -> (CGRect) -> RectangleCornerRadii? {
        switch shape {
        case let rounded as RoundedRectangle:
            let r = min(rounded.cornerSize.width, rounded.cornerSize.height)
            return { _ in RectangleCornerRadii(topLeading: r, bottomLeading: r, bottomTrailing: r, topTrailing: r) }
        case let uneven as UnevenRoundedRectangle:
            return { _ in uneven.cornerRadii }
        case is Capsule:
            return { rect in
                let r = min(rect.width, rect.height) / 2
                return RectangleCornerRadii(topLeading: r, bottomLeading: r, bottomTrailing: r, topTrailing: r)
            }
        case is Rectangle:
            return { _ in RectangleCornerRadii() }
        case is Circle:
            return { _ in nil }
        case let rounded as any RoundedRectangularShape:
            // A shape of the app's own that says how its corners are rounded.
            return { rect in rounded.corners(in: rect.size)?.fallbackRadii }
        default:
            return { _ in nil }
        }
    }

    /// The shape inset by the amount but drawn in `rect` itself (the view's rect already sits
    /// that far inside the container): a rounded rectangle keeps its size and loses radius.
    private static func path<S: InsettableShape>(of shape: S) -> (CGRect, CGFloat) -> Path {
        { rect, inset in shape.inset(by: inset).path(in: rect.insetBy(dx: -inset, dy: -inset)) }
    }

    /// The inset a view whose frame (in root space) is `frame` takes from the container.
    package func inset(for frame: CGRect) -> CGFloat {
        guard let container = node?.frameInRoot else { return 0 }
        return min(frame.minX - container.minX, frame.minY - container.minY, container.maxX - frame.maxX, container.maxY - frame.maxY)
    }

    /// How far a view whose frame (in root space) is `frame` sits from each of the container's
    /// corners: top leading, top trailing, bottom leading, bottom trailing.
    package func cornerInsets(for frame: CGRect) -> [CGFloat] {
        guard let container = node?.frameInRoot else { return [0, 0, 0, 0] }
        let leading = frame.minX - container.minX, top = frame.minY - container.minY
        let trailing = container.maxX - frame.maxX, bottom = container.maxY - frame.maxY
        return [max(top, leading), max(top, trailing), max(bottom, leading), max(bottom, trailing)]
    }
}

package struct ContainerShapeKey: EnvironmentKey { package static let defaultValue: _ContainerShapeContext? = nil }

extension EnvironmentValues {
    package var _containerShape: _ContainerShapeContext? {
        get { self[ContainerShapeKey.self] }
        set { self[ContainerShapeKey.self] = newValue }
    }
}

/// Runs `body` with `ContainerRelativeShape` resolving against `node`'s container, if any.
@MainActor
package func _withContainerShape<R>(for node: ViewNode, _ body: () -> R) -> R {
    guard let context = node.environment._containerShape else { return body() }
    let container = context.node?.frameInRoot ?? node.frameInRoot
    ContainerRelativeShape._resolution = _ContainerResolution(path: context.path, inset: context.inset(for: node.frameInRoot), radii: context.radii(container),
                                                              cornerInsets: context.cornerInsets(for: node.frameInRoot))
    defer { ContainerRelativeShape._resolution = nil }
    return body()
}

/// Sets the container shape for the modified view's subtree. Produced by `View.containerShape(_:)`.
public struct _ContainerShapeModifier<S: InsettableShape> {
    public var shape: S
    public init(shape: S) { self.shape = shape }
}

extension _ContainerShapeModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        ContainerShapeNode(context)
    }
}

extension View {
    /// Sets the container shape `ContainerRelativeShape` resolves to inside this view.
    nonisolated public func containerShape<T: InsettableShape>(_ shape: T) -> some View {
        modifier(_ContainerShapeModifier(shape: shape))
    }
}

@MainActor
package final class ContainerShapeNode<Content: View, S: InsettableShape>: UnaryLayoutModifierNode<Content, _ContainerShapeModifier<S>> {
    private let shapeContext: _ContainerShapeContext

    override package init(_ context: _NodeContext<ModifiedContent<Content, _ContainerShapeModifier<S>>>) {
        shapeContext = _ContainerShapeContext(context.view.modifier.shape)
        var environment = context.environment
        environment._containerShape = shapeContext
        super.init(_NodeContext(view: context.view, parent: context.parent, environment: environment))
        shapeContext.node = self
    }

    override package func update(view: ModifiedContent<Content, _ContainerShapeModifier<S>>, environment: EnvironmentValues, force: Bool) {
        shapeContext.set(view.modifier.shape)
        var environment = environment
        environment._containerShape = shapeContext
        super.update(view: view, environment: environment, force: force)
    }

    override package var nodeDescription: String { "ContainerShape" }
}

/// A type-erased shape value.
public struct AnyShape: @unchecked Sendable {
    private let base: any Shape

    public init<S: Shape>(_ shape: S) {
        base = shape
    }
}

extension AnyShape: Shape {
    nonisolated public func path(in rect: CGRect) -> Path { base.path(in: rect) }
    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { base.sizeThatFits(proposal) }
    public typealias AnimatableData = EmptyAnimatableData
}
