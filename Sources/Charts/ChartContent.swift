// Chart content: marks and what composes them (the builder, `ForEach`, conditionals) and the
// mark modifiers. Content resolves to `_MarkRecord`s the chart lays out; a record carries the
// mark's kind, its plotted values per dimension, its series (`foregroundStyle(by:)`) and its
// styling.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// A type that represents the content that you draw on a chart.
public protocol ChartContent {
    associatedtype Body: ChartContent
    @ChartContentBuilder @MainActor @preconcurrency var body: Body { get }
    /// Appends the records this content stands for.
    @MainActor func _collect(into records: inout [_MarkRecord])
}

extension ChartContent {
    @MainActor public func _collect(into records: inout [_MarkRecord]) { body._collect(into: &records) }
}

extension Never: ChartContent {
    public var body: Never { fatalError("Never has no body") }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {}
}

/// The kinds of mark.
public enum _MarkKind: Sendable { case bar, line, point, area, rule, rectangle, sector }

/// A mark's resolved values and style.
public struct _MarkRecord {
    public var kind: _MarkKind
    package var x: _PlotValue?
    package var xStart: _PlotValue?
    package var xEnd: _PlotValue?
    package var y: _PlotValue?
    package var yStart: _PlotValue?
    package var yEnd: _PlotValue?
    package var xLabel: String?
    package var yLabel: String?
    package var xUnit: Calendar.Component?
    package var yUnit: Calendar.Component?
    /// The series the mark belongs to (`foregroundStyle(by:)`): the scale's label and the value.
    package var seriesLabel: String?
    package var series: String?
    /// The series value as plotted, so a date or number comes back as one from the proxy.
    package var seriesValue: _PlotValue?
    /// `position(by:)`: the value marks are dodged by within a band.
    package var dodge: String?
    package var style: AnyShapeStyle?
    package var opacity: Double = 1
    package var cornerRadius: CGFloat = 0
    package var lineStyle: StrokeStyle?
    package var interpolation: InterpolationMethod = .linear
    package var symbol: _SymbolShape = .circle
    package var symbolSize: CGFloat?
    /// An app's symbol shape (`symbol(_:)` with its own `ChartSymbolShape`).
    package var customSymbol: _CustomSymbol?
    /// A view drawn at the point in place of the symbol (`symbol { … }`).
    package var symbolView: AnyView?
    package var width: MarkDimension?
    package var height: MarkDimension?
    package var offset: CGSize = .zero
    /// `offset(xStart:xEnd:yStart:yEnd:)`: each edge of a bar or rectangle moved on its own.
    package var edges = _EdgeOffsets()
    /// A bar's extent across the axis it has no value on, in points from the plot's leading or
    /// top edge (`BarMark(x:yStart:yEnd:)` with points): nil runs to the plot's edge.
    package var pointStart: CGFloat?
    package var pointEnd: CGFloat?
    package var annotations: [_Annotation] = []
    package var zIndex: Double = 0
    /// A sector's share of the circle and its radii and inset (`SectorMark`).
    package var angle: _PlotValue?
    package var innerRadius: MarkDimension = .automatic
    package var outerRadius: MarkDimension = .automatic
    package var angularInset: CGFloat?
    /// Where the record came from, for stable annotation ids.
    package var index = 0
    /// A function plot's samples, made once the chart knows its x domain
    /// (`LinePlot(x:y:domain:function:)`): the record stands for the whole curve until then.
    package var sampler: _FunctionSampler?
    /// The samples of one function plot join into their own line or area.
    package var lineGroup: Int?
    /// What assistive technology reads for the mark (`accessibilityLabel`, `accessibilityValue`,
    /// `accessibilityIdentifier`, `accessibilityHidden`).
    package var accessibility = _MarkAccessibility()

    package init(kind: _MarkKind) { self.kind = kind }
}

/// A mark's accessibility element: given a label, value or identifier and not hidden, the
/// chart lays an element for it over the mark.
package struct _MarkAccessibility {
    package var label: String?
    package var value: String?
    package var identifier: String?
    package var hidden = false

    package var isElement: Bool { !hidden && (label != nil || value != nil || identifier != nil) }
}

/// How a function plot is sampled: over its own domain, or the chart's x domain when it has none.
package struct _FunctionSampler {
    package let domain: ClosedRange<Double>?
    /// The samples over a domain, at the given count: x, and y (or yStart) with yEnd for a band.
    package let sample: (ClosedRange<Double>, Int) -> [(x: Double, y: Double, yEnd: Double?)]
}

/// An annotation a mark carries: a view placed against the mark's frame.
public struct _Annotation {
    package var position: AnnotationPosition
    package var alignment: Alignment
    package var spacing: CGFloat?
    package var overflow: AnnotationOverflowResolution
    package var content: AnyView
}

// MARK: - Builder

@resultBuilder
public struct ChartContentBuilder {
    public static func buildBlock() -> EmptyChartContent { EmptyChartContent() }
    public static func buildBlock<C: ChartContent>(_ content: C) -> C { content }
    public static func buildBlock<each C: ChartContent>(_ content: repeat each C) -> _TupleChartContent<repeat each C> {
        _TupleChartContent(content: (repeat each content))
    }
    public static func buildExpression<C: ChartContent>(_ content: C) -> C { content }
    public static func buildOptional<C: ChartContent>(_ content: C?) -> _OptionalChartContent<C> { _OptionalChartContent(content: content) }
    public static func buildEither<T: ChartContent, F: ChartContent>(first: T) -> _ConditionalChartContent<T, F> { .init(storage: .first(first)) }
    public static func buildEither<T: ChartContent, F: ChartContent>(second: F) -> _ConditionalChartContent<T, F> { .init(storage: .second(second)) }
    public static func buildArray<C: ChartContent>(_ components: [C]) -> _ArrayChartContent<C> { _ArrayChartContent(contents: components) }
    @MainActor public static func buildLimitedAvailability<C: ChartContent>(_ content: C) -> AnyChartContent { AnyChartContent(content) }
}

/// Content with no marks.
public struct EmptyChartContent: ChartContent {
    public init() {}
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {}
}

public struct _TupleChartContent<each C: ChartContent>: ChartContent {
    let content: (repeat each C)
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        for element in repeat each content { element._collect(into: &records) }
    }
}

public struct _OptionalChartContent<C: ChartContent>: ChartContent {
    let content: C?
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) { content?._collect(into: &records) }
}

public struct _ConditionalChartContent<T: ChartContent, F: ChartContent>: ChartContent {
    enum Storage { case first(T), second(F) }
    let storage: Storage
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        switch storage {
        case .first(let c): c._collect(into: &records)
        case .second(let c): c._collect(into: &records)
        }
    }
}

public struct _ArrayChartContent<C: ChartContent>: ChartContent {
    let contents: [C]
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        for c in contents { c._collect(into: &records) }
    }
}

/// Groups marks so modifiers apply to all of them (Swift Charts uses it to give a group one
/// accessibility label).
public struct Plot<Content: ChartContent>: ChartContent {
    let content: Content
    public init(@ChartContentBuilder content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) { content._collect(into: &records) }
}

/// Content shown through the marks of a mask: the mask's marks drawn in the content's style,
/// with the mask's opacity (an alpha mask over a fill that covers them).
public struct _MaskedChartContent<C: ChartContent, M: ChartContent>: ChartContent {
    let content: C
    let mask: M
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        var own: [_MarkRecord] = []
        content._collect(into: &own)
        var shapes: [_MarkRecord] = []
        mask._collect(into: &shapes)
        let style = own.first(where: { $0.style != nil })?.style
        let opacity = own.first?.opacity ?? 1
        for var shape in shapes {
            if let style { shape.style = style }
            shape.opacity *= opacity
            shape.index = records.count
            records.append(shape)
        }
    }
}

/// A type-erased chart content.
public struct AnyChartContent: ChartContent {
    let collect: @MainActor (inout [_MarkRecord]) -> Void
    @MainActor public init<C: ChartContent>(_ content: C) { collect = { content._collect(into: &$0) } }
    /// Wraps chart content, as `init(_:)`.
    @MainActor public init(erasing content: some ChartContent) { self.init(content) }
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) { collect(&records) }
}

/// Plots a mark for every element of a collection.
extension ForEach: ChartContent where Content: ChartContent {
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        for element in data { content(element)._collect(into: &records) }
    }
}

extension ForEach where ID == Data.Element.ID, Content: ChartContent, Data.Element: Identifiable {
    public init(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(data: data, id: \.id, content: content)
    }
}

extension ForEach where Content: ChartContent {
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(data: data, id: id, content: content)
    }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: ChartContent {
    public init(_ data: Range<Int>, @ChartContentBuilder content: @escaping (Int) -> Content) {
        self.init(data: data, id: \.self, content: content)
    }
}

// MARK: - Mark modifiers

/// A mark with a modifier applied: the record changed after the mark makes it.
public struct _ModifiedChartContent<C: ChartContent>: ChartContent {
    let content: C
    let modify: (inout _MarkRecord) -> Void
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        var own: [_MarkRecord] = []
        content._collect(into: &own)
        for var record in own {
            modify(&record)
            record.index = records.count
            records.append(record)
        }
    }
}

/// How a line or area connects its points.
public enum InterpolationMethod: Hashable, Sendable, CustomStringConvertible {
    case linear, monotone, catmullRom, cardinal, stepStart, stepCenter, stepEnd

    /// The method's name ("linear", "catmullRom").
    public var description: String {
        switch self {
        case .linear: return "linear"
        case .monotone: return "monotone"
        case .catmullRom: return "catmullRom"
        case .cardinal: return "cardinal"
        case .stepStart: return "stepStart"
        case .stepCenter: return "stepCenter"
        case .stepEnd: return "stepEnd"
        }
    }
}

/// How far each edge of a bar or rectangle moves (`offset(xStart:xEnd:yStart:yEnd:)`).
package struct _EdgeOffsets {
    package var xStart: CGFloat = 0
    package var xEnd: CGFloat = 0
    package var yStart: CGFloat = 0
    package var yEnd: CGFloat = 0

    package init() {}

    /// A rectangle with its edges moved: x from the leading edge, y from the top.
    package func applied(to rect: CGRect) -> CGRect {
        let minX = rect.minX + xStart, maxX = rect.maxX + xEnd
        let minY = rect.minY + yStart, maxY = rect.maxY + yEnd
        return CGRect(x: min(minX, maxX), y: min(minY, maxY), width: abs(maxX - minX), height: abs(maxY - minY))
    }
}

/// The shape of a point mark or a line's symbols.
public enum _SymbolShape: Hashable, Sendable {
    case circle, square, triangle, diamond, cross, plus, asterisk, pentagon
}

/// The width or height of a bar, in points or as a fraction of the band.
public enum MarkDimension: Hashable, Sendable {
    case automatic
    case fixed(CGFloat)
    case ratio(CGFloat)
    case inset(CGFloat)

    public init(floatLiteral value: Double) { self = .fixed(CGFloat(value)) }
    public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }

    public typealias FloatLiteralType = Double
    public typealias IntegerLiteralType = Int
}

extension MarkDimension: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {}

/// Where an annotation sits against its mark.
public enum AnnotationPosition: Hashable, Sendable {
    case automatic, overlay, top, bottom, leading, trailing, topLeading, topTrailing, bottomLeading, bottomTrailing
}

/// What an annotation does past the plot's edge (accepted; annotations are not moved).
public struct AnnotationOverflowResolution: Sendable {
    /// How an annotation that overflows is resolved along one axis.
    public struct Strategy: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case automatic, fit(Boundary), disabled, padScale }
        let kind: Kind
        public static var automatic: Strategy { Strategy(kind: .automatic) }
        /// Moves the annotation back inside the automatic boundary.
        public static var fit: Strategy { Strategy(kind: .fit(.automatic)) }
        /// Moves the annotation back inside `boundary`.
        public static func fit(to boundary: Boundary) -> Strategy { Strategy(kind: .fit(boundary)) }
        public static var disabled: Strategy { Strategy(kind: .disabled) }
        public static var padScale: Strategy { Strategy(kind: .padScale) }
    }

    /// The edge an annotation is fitted inside: the plot area or the whole chart.
    public struct Boundary: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case automatic, plot, chart }
        let kind: Kind
        public static var automatic: Boundary { Boundary(kind: .automatic) }
        public static var plot: Boundary { Boundary(kind: .plot) }
        public static var chart: Boundary { Boundary(kind: .chart) }
    }

    public var x: Strategy
    public var y: Strategy
    public init(x: Strategy = .automatic, y: Strategy = .automatic) { self.x = x; self.y = y }
    public static let automatic = AnnotationOverflowResolution()
}

/// A shape a point mark or a line draws at each of its points: one of the basic symbols or an
/// app's own `Shape`, scaled so its `perceptualUnitRect` fills the symbol's size.
public protocol ChartSymbolShape: Shape {
    /// The part of the unit square that should look as big as the other symbols.
    var perceptualUnitRect: CGRect { get }
    /// The basic symbol this is, if it is one (the legend and the symbol scale draw those).
    var _symbol: _SymbolShape? { get }
    /// The width of the line the symbol is drawn with, when it is outlined rather than filled.
    var _strokeWidth: CGFloat? { get }
    /// The whole line the symbol is outlined with (dashes, caps, joins), when it is outlined.
    var _strokeStyle: StrokeStyle? { get }
}

extension ChartSymbolShape {
    public var _symbol: _SymbolShape? { nil }
    public var _strokeWidth: CGFloat? { nil }
    public var _strokeStyle: StrokeStyle? { _strokeWidth.map { StrokeStyle(lineWidth: $0) } }

    /// The symbol outlined inside its frame with a line `lineWidth` wide, in place of filled.
    /// Works on any symbol shape, an erased or generic one included.
    public func strokeBorder(lineWidth: CGFloat = 1) -> some ChartSymbolShape {
        _StrokedChartSymbolShape(base: AnyChartSymbolShape(self), style: StrokeStyle(lineWidth: lineWidth))
    }

    /// The symbol outlined inside its frame with `style`'s line (its width, dashes, caps and
    /// joins), in place of filled.
    public func strokeBorder(style: StrokeStyle) -> some ChartSymbolShape {
        _StrokedChartSymbolShape(base: AnyChartSymbolShape(self), style: style)
    }
}

public struct BasicChartSymbolShape: ChartSymbolShape, Sendable {
    let shape: _SymbolShape
    init(_symbol: _SymbolShape) { shape = _symbol }
    public var _symbol: _SymbolShape? { shape }
    public func path(in rect: CGRect) -> Path { _symbolPath(shape, in: rect) }
    public var perceptualUnitRect: CGRect {
        switch shape {
        case .circle: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .square: return CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        default: return CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
        }
    }
    public static let circle = BasicChartSymbolShape(_symbol: .circle)
    public static let square = BasicChartSymbolShape(_symbol: .square)
    public static let triangle = BasicChartSymbolShape(_symbol: .triangle)
    public static let diamond = BasicChartSymbolShape(_symbol: .diamond)
    public static let cross = BasicChartSymbolShape(_symbol: .cross)
    public static let plus = BasicChartSymbolShape(_symbol: .plus)
    public static let asterisk = BasicChartSymbolShape(_symbol: .asterisk)
    public static let pentagon = BasicChartSymbolShape(_symbol: .pentagon)
}

/// A symbol shape outlined inside its frame (`strokeBorder(lineWidth:)` or `(style:)`): its
/// path is the base shape inset by half the line so the line stays within the symbol's size.
public struct _StrokedChartSymbolShape: ChartSymbolShape, @unchecked Sendable {
    let base: AnyChartSymbolShape
    let style: StrokeStyle
    public var _strokeWidth: CGFloat? { style.lineWidth }
    public var _strokeStyle: StrokeStyle? { style }
    public var perceptualUnitRect: CGRect { base.perceptualUnitRect }
    public func path(in rect: CGRect) -> Path {
        let inset = min(max(style.lineWidth, 0) / 2, min(rect.width, rect.height) / 2)
        return base.path(in: rect.insetBy(dx: inset, dy: inset))
    }
}

/// A type-erased symbol shape: draws, sizes and outlines as the shape it wraps.
@frozen public struct AnyChartSymbolShape: ChartSymbolShape, @unchecked Sendable {
    private let base: any ChartSymbolShape
    /// Wraps a symbol shape.
    public init(_ shape: any ChartSymbolShape) { base = (shape as? AnyChartSymbolShape)?.base ?? shape }
    public typealias AnimatableData = EmptyAnimatableData
    public func path(in rect: CGRect) -> Path { base.path(in: rect) }
    public var perceptualUnitRect: CGRect { base.perceptualUnitRect }
    public var _symbol: _SymbolShape? { base._symbol }
    public var _strokeWidth: CGFloat? { base._strokeWidth }
    public var _strokeStyle: StrokeStyle? { base._strokeStyle }
}

/// A symbol drawn by an app's shape: the path for the symbol's frame, scaled from the shape's
/// perceptual unit rectangle.
public struct _CustomSymbol {
    package let path: @Sendable (CGRect) -> Path
    /// The outline for a stroked symbol; nil fills the path.
    package let style: StrokeStyle?
    package var lineWidth: CGFloat? { style?.lineWidth }
    package init<S: ChartSymbolShape>(_ shape: S) {
        style = shape._strokeStyle
        let unit = shape.perceptualUnitRect
        path = { rect in
            let w = unit.width > 0 ? rect.width / unit.width : rect.width
            let h = unit.height > 0 ? rect.height / unit.height : rect.height
            return shape.path(in: CGRect(x: rect.minX - unit.minX * w, y: rect.minY - unit.minY * h, width: w, height: h))
        }
    }
}

extension ChartSymbolShape where Self == BasicChartSymbolShape {
    public static var circle: BasicChartSymbolShape { .circle }
    public static var square: BasicChartSymbolShape { .square }
    public static var triangle: BasicChartSymbolShape { .triangle }
    public static var diamond: BasicChartSymbolShape { .diamond }
    public static var cross: BasicChartSymbolShape { .cross }
    public static var plus: BasicChartSymbolShape { .plus }
    public static var asterisk: BasicChartSymbolShape { .asterisk }
    public static var pentagon: BasicChartSymbolShape { .pentagon }
}

extension ChartContent {
    func _modified(_ modify: @escaping (inout _MarkRecord) -> Void) -> _ModifiedChartContent<Self> {
        _ModifiedChartContent(content: self, modify: modify)
    }

    /// Colours the mark by a category: every distinct value gets the next palette colour and a
    /// legend entry.
    public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent {
        let label = value.label
        let plotted = value.plotValue, series = plotted.seriesName
        return _modified { $0.seriesLabel = label; $0.series = series; $0.seriesValue = plotted }
    }

    /// Colours the mark with a style (a colour, a gradient, a material).
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some ChartContent {
        let erased = AnyShapeStyle(style)
        return _modified { $0.style = erased }
    }

    /// Masks the content by other marks: it shows where they are drawn.
    public func mask<M: ChartContent>(@ChartContentBuilder content: () -> M) -> some ChartContent {
        _MaskedChartContent(content: self, mask: content())
    }

    public func opacity(_ opacity: Double) -> some ChartContent {
        _modified { $0.opacity *= opacity }
    }

    public func cornerRadius(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> some ChartContent {
        _modified { $0.cornerRadius = radius }
    }

    public func lineStyle(_ style: StrokeStyle) -> some ChartContent {
        _modified { $0.lineStyle = style }
    }

    /// Line styles by a series value (accepted; the line keeps its own style).
    public func lineStyle<P: Plottable>(by value: PlottableValue<P>) -> some ChartContent {
        _modified { _ in }
    }

    public func interpolationMethod(_ method: InterpolationMethod) -> some ChartContent {
        _modified { $0.interpolation = method }
    }

    /// Shows a symbol at each point of a line (`PointMark` draws one already).
    public func symbol<S: ChartSymbolShape>(_ shape: S) -> some ChartContent {
        let basic = shape._symbol
        let custom = basic == nil ? _CustomSymbol(shape) : nil
        return _modified {
            if let basic { $0.symbol = basic }
            $0.customSymbol = custom
            $0.symbolView = nil
            if $0.kind == .line, $0.symbolSize == nil { $0.symbolSize = _defaultSymbolArea }
        }
    }

    /// Draws a view at each point (centred on it) in place of a symbol shape.
    public func symbol<V: View>(@ViewBuilder symbol: () -> V) -> some ChartContent {
        let view = AnyView(symbol())
        return _modified {
            $0.symbolView = view
            $0.customSymbol = nil
            if $0.kind == .line, $0.symbolSize == nil { $0.symbolSize = _defaultSymbolArea }
        }
    }

    /// Draws a view at each point, as `symbol(symbol:)` with the view given directly.
    public func symbol<V: View>(_ symbol: V) -> some ChartContent {
        self.symbol { symbol }
    }

    public func symbol(by value: PlottableValue<some Plottable>) -> some ChartContent {
        _modified { if $0.kind == .line, $0.symbolSize == nil { $0.symbolSize = _defaultSymbolArea } }
    }

    /// The symbol's area in square points (Swift Charts' default is about 50: an 8 pt circle).
    public func symbolSize(_ area: CGFloat) -> some ChartContent {
        _modified { $0.symbolSize = area }
    }

    public func symbolSize(_ size: CGSize) -> some ChartContent {
        _modified { $0.symbolSize = size.width * size.height * .pi / 4 }
    }

    public func symbolSize(by value: PlottableValue<some Plottable>) -> some ChartContent {
        _modified { _ in }
    }

    /// Dodges marks sharing a band by a category (bars side by side instead of stacked).
    public func position<P: Plottable>(by value: PlottableValue<P>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some ChartContent {
        let dodge = value.plotValue.seriesName
        return _modified { $0.dodge = dodge }
    }

    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent {
        _modified { $0.offset.width += x; $0.offset.height += y }
    }

    public func offset(_ value: CGSize) -> some ChartContent { offset(x: value.width, y: value.height) }

    /// Moves a bar's or rectangle's edges on their own: the leading and trailing edges by
    /// `xStart` and `xEnd`, the top and bottom by `yStart` and `yEnd` (points, y down).
    public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> some ChartContent {
        _modified { $0.edges.xStart += xStart; $0.edges.xEnd += xEnd; $0.edges.yStart += yStart; $0.edges.yEnd += yEnd }
    }

    /// The mixed forms take every argument (Swift Charts defaults them to zero), so a call
    /// naming only some edges, `offset(x:)` or `offset(y:)` stays unambiguous.
    public func offset(x: CGFloat, yStart: CGFloat, yEnd: CGFloat) -> some ChartContent {
        _modified { $0.offset.width += x; $0.edges.yStart += yStart; $0.edges.yEnd += yEnd }
    }

    public func offset(xStart: CGFloat, xEnd: CGFloat, y: CGFloat) -> some ChartContent {
        _modified { $0.edges.xStart += xStart; $0.edges.xEnd += xEnd; $0.offset.height += y }
    }

    /// Accepted; marks draw straight into the chart without a separate layer.
    public func compositingLayer() -> some ChartContent { self }

    public func compositingLayer<V: View>(@ViewBuilder style: (PlaceholderContentView<Self>) -> V) -> some ChartContent { self }

    public func zIndex(_ value: Double) -> some ChartContent {
        _modified { $0.zIndex = value }
    }

    /// Places a view against the mark.
    public func annotation<V: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil,
                                    overflowResolution: AnnotationOverflowResolution = .automatic, @ViewBuilder content: () -> V) -> some ChartContent {
        let annotation = _Annotation(position: position, alignment: alignment, spacing: spacing, overflow: overflowResolution, content: AnyView(content()))
        return _modified { $0.annotations.append(annotation) }
    }

    public func annotation<V: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil,
                                    overflowResolution: AnnotationOverflowResolution = .automatic, @ViewBuilder content: (AnnotationContext) -> V) -> some ChartContent {
        annotation(position: position, alignment: alignment, spacing: spacing, overflowResolution: overflowResolution) { content(AnnotationContext()) }
    }

    /// The label assistive technology reads for the mark.
    public func accessibilityLabel(_ label: String) -> some ChartContent { _modified { $0.accessibility.label = label } }
    /// The value assistive technology reads after the mark's label.
    public func accessibilityValue(_ value: String) -> some ChartContent { _modified { $0.accessibility.value = value } }
    public func accessibilityLabel(_ label: LocalizedStringKey) -> some ChartContent { accessibilityLabel(Text(label)) }
    public func accessibilityValue(_ value: LocalizedStringKey) -> some ChartContent { accessibilityValue(Text(value)) }
    public func accessibilityLabel(_ label: Text) -> some ChartContent {
        let text = label.resolvedString
        return _modified { $0.accessibility.label = text }
    }
    public func accessibilityValue(_ value: Text) -> some ChartContent {
        let text = value.resolvedString
        return _modified { $0.accessibility.value = text }
    }
    /// Leaves the mark out of what assistive technology reads.
    public func accessibilityHidden(_ hidden: Bool) -> some ChartContent { _modified { $0.accessibility.hidden = hidden } }
    public func accessibilityIdentifier(_ identifier: String) -> some ChartContent { _modified { $0.accessibility.identifier = identifier } }
    public func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some ChartContent { _modified { _ in } }
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent { _modified { _ in } }
    public func blur(radius: CGFloat) -> some ChartContent { _modified { _ in } }
    public func alignsMarkStylesWithPlotArea(_ aligns: Bool = true) -> some ChartContent { _modified { _ in } }
}

/// Passed to an annotation's content closure (the context's members are reserved).
public struct AnnotationContext {
    public var targetSize: CGSize = .zero
}

/// The area of the default symbol: an 8 pt circle.
let _defaultSymbolArea: CGFloat = 16 * .pi
