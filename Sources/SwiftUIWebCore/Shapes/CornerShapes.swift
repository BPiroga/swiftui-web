// Corner styles and rounded rectangular shapes (iOS 26): `Edge.Corner.Set`, the literal and
// animatable forms of `Edge.Corner.Style`, `RoundedRectangularShapeCorners`, the
// `RoundedRectangularShape` protocol the built-in rectangular shapes adopt, `RectangleCornerInsets`
// and the pairwise `ConcentricRectangle` forms.

// MARK: - Edge.Corner

extension Edge.Corner: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .topLeading: return "topLeading"
        case .topTrailing: return "topTrailing"
        case .bottomLeading: return "bottomLeading"
        case .bottomTrailing: return "bottomTrailing"
        }
    }
}

extension Edge.Corner {
    /// A set of corners of a rectangle.
    @frozen
    public struct Set: OptionSet, Sendable, CustomDebugStringConvertible {
        public let rawValue: Int8

        public init(rawValue: Int8) { self.rawValue = rawValue }

        /// The set holding one corner.
        public init(_ corner: Edge.Corner) { self.init(rawValue: 1 << corner.rawValue) }

        /// Whether the set holds the corner.
        public func contains(_ corner: Edge.Corner) -> Bool { contains(Set(corner)) }

        public static let topLeading = Set(.topLeading)
        public static let topTrailing = Set(.topTrailing)
        public static let bottomLeading = Set(.bottomLeading)
        public static let bottomTrailing = Set(.bottomTrailing)
        /// The two top corners.
        public static let top: Set = [.topLeading, .topTrailing]
        /// The two bottom corners.
        public static let bottom: Set = [.bottomLeading, .bottomTrailing]
        /// The two leading corners.
        public static let leading: Set = [.topLeading, .bottomLeading]
        /// The two trailing corners.
        public static let trailing: Set = [.topTrailing, .bottomTrailing]
        /// Every corner.
        public static let all: Set = [.top, .bottom]
        /// No corner.
        public static let none: Set = []

        public var debugDescription: String {
            let names = Edge.Corner.allCases.compactMap { contains(Set($0)) ? $0.debugDescription : nil }
            return "[" + names.joined(separator: ", ") + "]"
        }
    }
}

// MARK: - Edge.Corner.Style

extension Edge.Corner.Style: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    public typealias FloatLiteralType = Double
    public typealias IntegerLiteralType = Int

    /// A corner with a fixed radius of the literal's value.
    public init(floatLiteral value: Double) { self.init(kind: .fixed(CGFloat(value))) }

    /// A corner with a fixed radius of the literal's value.
    public init(integerLiteral value: Int) { self.init(kind: .fixed(CGFloat(value))) }
}

extension Edge.Corner.Style: Animatable {
    /// The radius of a fixed corner or the minimum of a concentric one, as an animatable value.
    public struct AnimatableData: VectorArithmetic, Sendable {
        package var radius: CGFloat
        package init(radius: CGFloat) { self.radius = radius }

        public static var zero: AnimatableData { AnimatableData(radius: 0) }
        public static func + (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData { AnimatableData(radius: lhs.radius + rhs.radius) }
        public static func - (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData { AnimatableData(radius: lhs.radius - rhs.radius) }
        public static func == (lhs: AnimatableData, rhs: AnimatableData) -> Bool { lhs.radius == rhs.radius }
        public mutating func scale(by rhs: Double) { radius *= CGFloat(rhs) }
        public var magnitudeSquared: Double { Double(radius * radius) }
    }

    /// The fixed radius, or the concentric minimum: animating a style changes that radius and
    /// keeps the kind of corner.
    public var animatableData: AnimatableData {
        get { AnimatableData(radius: fallbackRadius) }
        set {
            switch kind {
            case .fixed: kind = .fixed(newValue.radius)
            case .concentric: kind = .concentric(minimum: newValue.radius)
            }
        }
    }
}

// MARK: - RectangleCornerRadii

extension RectangleCornerRadii {
    /// The radius of one corner.
    public subscript(corner: Edge.Corner) -> CGFloat {
        get {
            switch corner {
            case .topLeading: return topLeading
            case .topTrailing: return topTrailing
            case .bottomLeading: return bottomLeading
            case .bottomTrailing: return bottomTrailing
            }
        }
        set {
            switch corner {
            case .topLeading: topLeading = newValue
            case .topTrailing: topTrailing = newValue
            case .bottomLeading: bottomLeading = newValue
            case .bottomTrailing: bottomTrailing = newValue
            }
        }
    }
}

// MARK: - RectangleCornerInsets

/// How far a view sits from each corner of its container, as a width and a height.
@frozen
public struct RectangleCornerInsets: Hashable, Sendable {
    public var topLeading: CGSize
    public var topTrailing: CGSize
    public var bottomLeading: CGSize
    public var bottomTrailing: CGSize

    /// Insets of zero at every corner.
    public init() { self.init(topLeading: .zero, topTrailing: .zero, bottomLeading: .zero, bottomTrailing: .zero) }

    public init(topLeading: CGSize, topTrailing: CGSize, bottomLeading: CGSize, bottomTrailing: CGSize) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }
}

extension GeometryProxy {
    /// The container's corner insets. A page measures no device or window corners, so they are
    /// zero (decision 0021: unmeasured).
    public var containerCornerInsets: RectangleCornerInsets { RectangleCornerInsets() }
}

// MARK: - RoundedRectangularShapeCorners

/// The styles of a rounded rectangular shape's four corners.
@frozen
public struct RoundedRectangularShapeCorners: Hashable, Sendable {
    public var topLeading: Edge.Corner.Style
    public var topTrailing: Edge.Corner.Style
    public var bottomLeading: Edge.Corner.Style
    public var bottomTrailing: Edge.Corner.Style

    /// Every corner with the same style.
    public init(all: Edge.Corner.Style) {
        self.init(topLeading: all, topTrailing: all, bottomLeading: all, bottomTrailing: all)
    }

    public init(topLeading: Edge.Corner.Style, topTrailing: Edge.Corner.Style,
                bottomLeading: Edge.Corner.Style, bottomTrailing: Edge.Corner.Style) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }

    /// Every corner concentric with the container's.
    public static var concentric: RoundedRectangularShapeCorners { RoundedRectangularShapeCorners(all: .concentric) }

    /// Every corner concentric with the container's, rounded at least as much as `minimum`.
    public static func concentric(minimum: Edge.Corner.Style?) -> RoundedRectangularShapeCorners {
        RoundedRectangularShapeCorners(all: .concentric(minimum: minimum))
    }

    /// Every corner with the same fixed radius.
    public static func fixed(_ radius: CGFloat) -> RoundedRectangularShapeCorners {
        RoundedRectangularShapeCorners(all: .fixed(radius))
    }

    /// The style of one corner.
    public subscript(corner: Edge.Corner) -> Edge.Corner.Style {
        get {
            switch corner {
            case .topLeading: return topLeading
            case .topTrailing: return topTrailing
            case .bottomLeading: return bottomLeading
            case .bottomTrailing: return bottomTrailing
            }
        }
        set {
            switch corner {
            case .topLeading: topLeading = newValue
            case .topTrailing: topTrailing = newValue
            case .bottomLeading: bottomLeading = newValue
            case .bottomTrailing: bottomTrailing = newValue
            }
        }
    }

    /// The fixed radii, with each concentric corner at its minimum.
    package var fallbackRadii: RectangleCornerRadii {
        RectangleCornerRadii(topLeading: topLeading.fallbackRadius, bottomLeading: bottomLeading.fallbackRadius,
                             bottomTrailing: bottomTrailing.fallbackRadius, topTrailing: topTrailing.fallbackRadius)
    }
}

extension RoundedRectangularShapeCorners: Animatable {
    /// The four corners' radii, as an animatable value.
    public struct AnimatableData: VectorArithmetic, Sendable {
        package var topLeading: CGFloat
        package var topTrailing: CGFloat
        package var bottomLeading: CGFloat
        package var bottomTrailing: CGFloat

        package init(topLeading: CGFloat, topTrailing: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat) {
            self.topLeading = topLeading
            self.topTrailing = topTrailing
            self.bottomLeading = bottomLeading
            self.bottomTrailing = bottomTrailing
        }

        public static var zero: AnimatableData { AnimatableData(topLeading: 0, topTrailing: 0, bottomLeading: 0, bottomTrailing: 0) }
        public static func + (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData {
            AnimatableData(topLeading: lhs.topLeading + rhs.topLeading, topTrailing: lhs.topTrailing + rhs.topTrailing,
                           bottomLeading: lhs.bottomLeading + rhs.bottomLeading, bottomTrailing: lhs.bottomTrailing + rhs.bottomTrailing)
        }
        public static func - (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData {
            AnimatableData(topLeading: lhs.topLeading - rhs.topLeading, topTrailing: lhs.topTrailing - rhs.topTrailing,
                           bottomLeading: lhs.bottomLeading - rhs.bottomLeading, bottomTrailing: lhs.bottomTrailing - rhs.bottomTrailing)
        }
        public static func == (lhs: AnimatableData, rhs: AnimatableData) -> Bool {
            lhs.topLeading == rhs.topLeading && lhs.topTrailing == rhs.topTrailing
                && lhs.bottomLeading == rhs.bottomLeading && lhs.bottomTrailing == rhs.bottomTrailing
        }
        public mutating func scale(by rhs: Double) {
            let factor = CGFloat(rhs)
            topLeading *= factor
            topTrailing *= factor
            bottomLeading *= factor
            bottomTrailing *= factor
        }
        public var magnitudeSquared: Double {
            Double(topLeading * topLeading + topTrailing * topTrailing + bottomLeading * bottomLeading + bottomTrailing * bottomTrailing)
        }
    }

    public var animatableData: AnimatableData {
        get {
            AnimatableData(topLeading: topLeading.animatableData.radius, topTrailing: topTrailing.animatableData.radius,
                           bottomLeading: bottomLeading.animatableData.radius, bottomTrailing: bottomTrailing.animatableData.radius)
        }
        set {
            topLeading.animatableData = .init(radius: newValue.topLeading)
            topTrailing.animatableData = .init(radius: newValue.topTrailing)
            bottomLeading.animatableData = .init(radius: newValue.bottomLeading)
            bottomTrailing.animatableData = .init(radius: newValue.bottomTrailing)
        }
    }
}

// MARK: - RoundedRectangularShape

/// An insettable shape with four corners that can say how each is rounded. A container shape
/// (`containerShape`) of this kind gives a `ConcentricRectangle` inside it the radii to follow.
@MainActor @preconcurrency
public protocol RoundedRectangularShape: InsettableShape {
    /// The styles of a shape's corners.
    typealias Corners = RoundedRectangularShapeCorners

    /// The styles of the shape's corners at `size`, or its best guess when `size` is nil (not
    /// yet known).
    nonisolated func corners(in size: CGSize?) -> Corners?
}

/// A fixed radius no larger than half the shorter side of `size`, when there is one.
private func _clamped(_ radius: CGFloat, to size: CGSize?) -> CGFloat {
    guard let size else { return radius }
    return min(radius, min(size.width, size.height) / 2)
}

extension Rectangle: RoundedRectangularShape {
    nonisolated public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? { .fixed(0) }
}

extension RoundedRectangle: RoundedRectangularShape {
    nonisolated public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        .fixed(_clamped(min(cornerSize.width, cornerSize.height), to: size))
    }
}

extension UnevenRoundedRectangle: RoundedRectangularShape {
    nonisolated public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        let r = cornerRadii
        return RoundedRectangularShapeCorners(topLeading: .fixed(_clamped(r.topLeading, to: size)),
                                              topTrailing: .fixed(_clamped(r.topTrailing, to: size)),
                                              bottomLeading: .fixed(_clamped(r.bottomLeading, to: size)),
                                              bottomTrailing: .fixed(_clamped(r.bottomTrailing, to: size)))
    }
}

extension Capsule: RoundedRectangularShape {
    /// Half the shorter side; without a size, an unbounded radius.
    nonisolated public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        guard let size else { return .fixed(.infinity) }
        return .fixed(min(size.width, size.height) / 2)
    }
}

extension Circle: RoundedRectangularShape {
    /// Half the shorter side; without a size, an unbounded radius.
    nonisolated public func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? {
        guard let size else { return .fixed(.infinity) }
        return .fixed(min(size.width, size.height) / 2)
    }
}

// MARK: - ConcentricRectangle

extension ConcentricRectangle {
    /// The top corners share one style; each bottom corner has its own.
    nonisolated public init(uniformTopCorners: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style,
                            bottomTrailingCorner: Edge.Corner.Style) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners,
                  bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner, isUniform: false)
    }

    /// The bottom corners share one style; each top corner has its own.
    nonisolated public init(uniformBottomCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style,
                            topTrailingCorner: Edge.Corner.Style) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner,
                  bottomLeadingCorner: uniformBottomCorners, bottomTrailingCorner: uniformBottomCorners, isUniform: false)
    }

    /// The leading corners share one style; each trailing corner has its own.
    nonisolated public init(uniformLeadingCorners: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style,
                            bottomTrailingCorner: Edge.Corner.Style) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: topTrailingCorner,
                  bottomLeadingCorner: uniformLeadingCorners, bottomTrailingCorner: bottomTrailingCorner, isUniform: false)
    }

    /// The trailing corners share one style; each leading corner has its own.
    nonisolated public init(uniformTrailingCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style,
                            bottomLeadingCorner: Edge.Corner.Style) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: uniformTrailingCorners,
                  bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: uniformTrailingCorners, isUniform: false)
    }

    /// The top corners share one style and the bottom corners another.
    nonisolated public init(uniformTopCorners: Edge.Corner.Style, uniformBottomCorners: Edge.Corner.Style) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners,
                  bottomLeadingCorner: uniformBottomCorners, bottomTrailingCorner: uniformBottomCorners, isUniform: false)
    }

    /// The leading corners share one style and the trailing corners another.
    nonisolated public init(uniformLeadingCorners: Edge.Corner.Style, uniformTrailingCorners: Edge.Corner.Style) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: uniformTrailingCorners,
                  bottomLeadingCorner: uniformLeadingCorners, bottomTrailingCorner: uniformTrailingCorners, isUniform: false)
    }
}

extension Shape where Self == ConcentricRectangle {
    /// A rectangle with each corner's own style.
    public static func rect(topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style,
                            bottomLeadingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner,
                            bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }

    /// A rectangle whose top corners share one style.
    public static func rect(uniformTopCorners: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style,
                            bottomTrailingCorner: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformTopCorners: uniformTopCorners, bottomLeadingCorner: bottomLeadingCorner,
                            bottomTrailingCorner: bottomTrailingCorner)
    }

    /// A rectangle whose bottom corners share one style.
    public static func rect(uniformBottomCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style,
                            topTrailingCorner: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformBottomCorners: uniformBottomCorners, topLeadingCorner: topLeadingCorner,
                            topTrailingCorner: topTrailingCorner)
    }

    /// A rectangle whose leading corners share one style.
    public static func rect(uniformLeadingCorners: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style,
                            bottomTrailingCorner: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformLeadingCorners: uniformLeadingCorners, topTrailingCorner: topTrailingCorner,
                            bottomTrailingCorner: bottomTrailingCorner)
    }

    /// A rectangle whose trailing corners share one style.
    public static func rect(uniformTrailingCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style,
                            bottomLeadingCorner: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformTrailingCorners: uniformTrailingCorners, topLeadingCorner: topLeadingCorner,
                            bottomLeadingCorner: bottomLeadingCorner)
    }

    /// A rectangle whose top corners share one style and bottom corners another.
    public static func rect(uniformTopCorners: Edge.Corner.Style, uniformBottomCorners: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformTopCorners: uniformTopCorners, uniformBottomCorners: uniformBottomCorners)
    }

    /// A rectangle whose leading corners share one style and trailing corners another.
    public static func rect(uniformLeadingCorners: Edge.Corner.Style, uniformTrailingCorners: Edge.Corner.Style) -> ConcentricRectangle {
        ConcentricRectangle(uniformLeadingCorners: uniformLeadingCorners, uniformTrailingCorners: uniformTrailingCorners)
    }
}
