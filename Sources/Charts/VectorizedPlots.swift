// Vectorized plots (charts/vectorized-plots): one plot for a whole collection, in place of a
// `ForEach` of marks. Each plot makes the same record its mark would for every element, and the
// key path modifiers (`foregroundStyle(by:)`, `opacity(_:)` with a key path, …) style each
// element's record from the element itself.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - Projections and dimensions

/// A labelled value read from each data element (`.value("Sales", \.sales)`), or one value for
/// every element.
public struct PlottableProjection<DataElement, DataValue: Plottable> {
    let label: String
    let unit: Calendar.Component?
    let project: (DataElement) -> DataValue

    func plottable(_ element: DataElement) -> PlottableValue<DataValue> {
        PlottableValue(label: label, value: project(element), unit: unit)
    }

    public static func value(_ label: String, _ keyPath: KeyPath<DataElement, DataValue>) -> PlottableProjection {
        PlottableProjection(label: label, unit: nil) { $0[keyPath: keyPath] }
    }

    public static func value<S: StringProtocol>(_ label: S, _ keyPath: KeyPath<DataElement, DataValue>) -> PlottableProjection {
        .value(String(label), keyPath)
    }

    public static func value(_ label: String, _ value: DataValue) -> PlottableProjection {
        PlottableProjection(label: label, unit: nil) { _ in value }
    }

    public static func value<S: StringProtocol>(_ label: S, _ value: DataValue) -> PlottableProjection {
        .value(String(label), value)
    }

    /// A date read from each element that stands for a calendar unit: a bar spans the unit.
    public static func value(_ label: String, _ keyPath: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection {
        PlottableProjection(label: label, unit: unit) { $0[keyPath: keyPath] }
    }

    public static func value<S: StringProtocol>(_ label: S, _ keyPath: KeyPath<DataElement, DataValue>, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableProjection {
        .value(String(label), keyPath, unit: unit, calendar: calendar)
    }
}

/// A mark's width or height for each data element: a constant, or read from the element.
public struct MarkDimensions<DataElement>: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    let resolve: (DataElement) -> MarkDimension

    init(_ resolve: @escaping (DataElement) -> MarkDimension) { self.resolve = resolve }

    public init(floatLiteral value: Double) { self = .fixed(CGFloat(value)) }
    public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }

    public static var automatic: MarkDimensions { MarkDimensions { _ in .automatic } }
    public static func fixed(_ value: CGFloat) -> MarkDimensions { MarkDimensions { _ in .fixed(value) } }
    public static func fixed(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions { MarkDimensions { .fixed($0[keyPath: keyPath]) } }
    public static func inset(_ value: CGFloat) -> MarkDimensions { MarkDimensions { _ in .inset(value) } }
    public static func inset(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions { MarkDimensions { .inset($0[keyPath: keyPath]) } }
    public static func ratio(_ value: CGFloat) -> MarkDimensions { MarkDimensions { _ in .ratio(value) } }
    public static func ratio(_ keyPath: KeyPath<DataElement, CGFloat>) -> MarkDimensions { MarkDimensions { .ratio($0[keyPath: keyPath]) } }
}

// MARK: - Vectorized content

/// Chart content drawn from a collection, one mark per element, that key path modifiers can
/// style element by element.
public protocol VectorizedChartContent<DataElement>: ChartContent {
    associatedtype DataElement
    /// Appends a record per element, each changed by `modify` with its element.
    @MainActor func _collectElements(into records: inout [_MarkRecord], _ modify: (DataElement, inout _MarkRecord) -> Void)
}

/// The records of a plot: the mark each element makes.
public struct _VectorizedPlotContent<Data: RandomAccessCollection>: VectorizedChartContent {
    public typealias DataElement = Data.Element
    let data: Data
    let make: (Data.Element) -> _MarkRecord

    public var body: Never { fatalError("Vectorized plot content has no body") }

    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        _collectElements(into: &records) { _, _ in }
    }

    @MainActor public func _collectElements(into records: inout [_MarkRecord], _ modify: (Data.Element, inout _MarkRecord) -> Void) {
        for element in data {
            var record = make(element)
            modify(element, &record)
            record.index = records.count
            records.append(record)
        }
    }
}

public typealias VectorizedPointPlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedLinePlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedBarPlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedAreaPlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedRulePlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedRectanglePlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>
public typealias VectorizedSectorPlotContent<Data: RandomAccessCollection> = _VectorizedPlotContent<Data>

/// A plot: vectorized content whose body is the records its elements make.
public protocol _VectorizedPlot: VectorizedChartContent where Body: VectorizedChartContent, Body.DataElement == DataElement {}

extension _VectorizedPlot {
    @MainActor public func _collectElements(into records: inout [_MarkRecord], _ modify: (DataElement, inout _MarkRecord) -> Void) {
        body._collectElements(into: &records, modify)
    }
}

/// Vectorized content with a key path modifier applied to each element's record.
public struct _VectorizedModifiedContent<Base: VectorizedChartContent>: VectorizedChartContent {
    public typealias DataElement = Base.DataElement
    let base: Base
    let modify: (Base.DataElement, inout _MarkRecord) -> Void

    public var body: Never { fatalError("Modified vectorized content has no body") }

    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        _collectElements(into: &records) { _, _ in }
    }

    @MainActor public func _collectElements(into records: inout [_MarkRecord], _ outer: (DataElement, inout _MarkRecord) -> Void) {
        base._collectElements(into: &records) { element, record in
            modify(element, &record)
            outer(element, &record)
        }
    }
}

extension VectorizedChartContent {
    func _vectorized(_ modify: @escaping (DataElement, inout _MarkRecord) -> Void) -> _VectorizedModifiedContent<Self> {
        _VectorizedModifiedContent(base: self, modify: modify)
    }

    /// Colours each mark by its element's category: each distinct value gets the next palette
    /// colour and a legend entry.
    public func foregroundStyle(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> {
        let label = value.label
        return _vectorized { element, record in
            record.seriesLabel = label
            let plotted = value.plottable(element).plotValue
            record.series = plotted.seriesName
            record.seriesValue = plotted
        }
    }

    /// Colours each mark with the style its element gives.
    public func foregroundStyle(_ keyPath: KeyPath<DataElement, some ShapeStyle>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.style = AnyShapeStyle(element[keyPath: keyPath]) }
    }

    public func opacity(_ keyPath: KeyPath<DataElement, CGFloat>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.opacity *= Double(element[keyPath: keyPath]) }
    }

    public func lineStyle(_ keyPath: KeyPath<DataElement, StrokeStyle>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.lineStyle = element[keyPath: keyPath] }
    }

    /// Line styles by a category (accepted; each line keeps its own style, as `lineStyle(by:)`).
    public func lineStyle(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> {
        _vectorized { _, _ in }
    }

    /// Dodges marks that share a band by their element's category.
    public func position(by value: PlottableProjection<DataElement, some Plottable>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.dodge = value.plottable(element).plotValue.seriesName }
    }

    public func symbol(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> {
        _vectorized { _, record in
            if record.kind == .line, record.symbolSize == nil { record.symbolSize = _defaultSymbolArea }
        }
    }

    /// Each symbol's area in square points, read from its element.
    public func symbolSize(_ keyPath: KeyPath<DataElement, CGFloat>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.symbolSize = element[keyPath: keyPath] }
    }

    public func symbolSize(_ keyPath: KeyPath<DataElement, CGSize>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in
            let size = element[keyPath: keyPath]
            record.symbolSize = size.width * size.height * .pi / 4
        }
    }

    /// Symbol sizes by a category (accepted; symbols keep their size, as `symbolSize(by:)`).
    public func symbolSize(by value: PlottableProjection<DataElement, some Plottable>) -> some VectorizedChartContent<DataElement> {
        _vectorized { _, _ in }
    }

    /// Leaves out of what assistive technology reads each mark whose element says so.
    public func accessibilityHidden(_ keyPath: KeyPath<DataElement, Bool>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.hidden = element[keyPath: keyPath] }
    }

    public func accessibilityIdentifier(_ keyPath: KeyPath<DataElement, String>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.identifier = element[keyPath: keyPath] }
    }

    /// Each mark's label for assistive technology, read from its element.
    public func accessibilityLabel(_ keyPath: KeyPath<DataElement, some StringProtocol>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.label = String(element[keyPath: keyPath]) }
    }

    public func accessibilityLabel(_ keyPath: KeyPath<DataElement, Text>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.label = element[keyPath: keyPath].resolvedString }
    }

    public func accessibilityLabel(_ keyPath: KeyPath<DataElement, LocalizedStringKey>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.label = Text(element[keyPath: keyPath]).resolvedString }
    }

    /// Each mark's value for assistive technology, read from its element.
    public func accessibilityValue(_ keyPath: KeyPath<DataElement, some StringProtocol>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.value = String(element[keyPath: keyPath]) }
    }

    public func accessibilityValue(_ keyPath: KeyPath<DataElement, Text>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.value = element[keyPath: keyPath].resolvedString }
    }

    public func accessibilityValue(_ keyPath: KeyPath<DataElement, LocalizedStringKey>) -> some VectorizedChartContent<DataElement> {
        _vectorized { element, record in record.accessibility.value = Text(element[keyPath: keyPath]).resolvedString }
    }
}

// MARK: - Plots

/// Points for a whole collection, as a `PointMark` per element.
public struct PointPlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension PointPlot {
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedPointPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { PointMark(x: x.plottable($0), y: y.plottable($0))._record }
    }
}

/// A line through a whole collection, as a `LineMark` per element.
public struct LinePlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension LinePlot {
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedLinePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { LineMark(x: x.plottable($0), y: y.plottable($0))._record }
    }

    /// One line per series value.
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedLinePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { LineMark(x: x.plottable($0), y: y.plottable($0), series: series.plottable($0))._record }
    }
}

/// Bars for a whole collection, as a `BarMark` per element.
public struct BarPlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension BarPlot {
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, width: MarkDimensions<Data.Element> = .automatic, height: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            BarMark(x: x.plottable($0), y: y.plottable($0), width: width.resolve($0), height: height.resolve($0), stacking: stacking)._record
        }
    }

    public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedBarPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            BarMark(x: x.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0), width: width.resolve($0))._record
        }
    }

    public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedBarPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            BarMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), y: y.plottable($0), height: height.resolve($0))._record
        }
    }

    /// A bar per element over the whole y axis, or between two heights in points from the top.
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            BarMark(x: x.plottable($0), yStart: yStart, yEnd: yEnd, width: width.resolve($0), stacking: stacking)._record
        }
    }

    /// A bar per element across the whole x axis, or between two points from the leading edge.
    public init<Data: RandomAccessCollection>(_ data: Data, xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic, stacking: MarkStackingMethod = .standard) where Content == VectorizedBarPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            BarMark(xStart: xStart, xEnd: xEnd, y: y.plottable($0), height: height.resolve($0), stacking: stacking)._record
        }
    }
}

/// Areas for a whole collection, as an `AreaMark` per element.
public struct AreaPlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension AreaPlot {
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, stacking: MarkStackingMethod = .standard) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { AreaMark(x: x.plottable($0), y: y.plottable($0), stacking: stacking)._record }
    }

    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>, stacking: MarkStackingMethod = .standard) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            AreaMark(x: x.plottable($0), y: y.plottable($0), series: series.plottable($0), stacking: stacking)._record
        }
    }

    public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { AreaMark(x: x.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0))._record }
    }

    public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            AreaMark(x: x.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0), series: series.plottable($0))._record
        }
    }

    public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { AreaMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), y: y.plottable($0))._record }
    }

    public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, series: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedAreaPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            AreaMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), y: y.plottable($0), series: series.plottable($0))._record
        }
    }
}

/// Rules for a whole collection, as a `RuleMark` per element.
public struct RulePlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension RulePlot {
    /// A vertical rule per element across the plot's whole height.
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { RuleMark(x: x.plottable($0))._record }
    }

    /// A horizontal rule per element across the plot's whole width.
    public init<Data: RandomAccessCollection>(_ data: Data, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { RuleMark(y: y.plottable($0))._record }
    }

    public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRulePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { RuleMark(x: x.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0))._record }
    }

    public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>) where Content == VectorizedRulePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) { RuleMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), y: y.plottable($0))._record }
    }
}

/// Rectangles for a whole collection, as a `RectangleMark` per element.
public struct RectanglePlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension RectanglePlot {
    public init<Data: RandomAccessCollection>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, y: PlottableProjection<Data.Element, some Plottable>, width: MarkDimensions<Data.Element> = .automatic, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            RectangleMark(x: x.plottable($0), y: y.plottable($0), width: width.resolve($0), height: height.resolve($0))._record
        }
    }

    public init<Data: RandomAccessCollection, Y: Plottable>(_ data: Data, x: PlottableProjection<Data.Element, some Plottable>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>, width: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            RectangleMark(x: x.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0), width: width.resolve($0))._record
        }
    }

    public init<Data: RandomAccessCollection, X: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, y: PlottableProjection<Data.Element, some Plottable>, height: MarkDimensions<Data.Element> = .automatic) where Content == VectorizedRectanglePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            RectangleMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), y: y.plottable($0), height: height.resolve($0))._record
        }
    }

    public init<Data: RandomAccessCollection, X: Plottable, Y: Plottable>(_ data: Data, xStart: PlottableProjection<Data.Element, X>, xEnd: PlottableProjection<Data.Element, X>, yStart: PlottableProjection<Data.Element, Y>, yEnd: PlottableProjection<Data.Element, Y>) where Content == VectorizedRectanglePlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            RectangleMark(xStart: xStart.plottable($0), xEnd: xEnd.plottable($0), yStart: yStart.plottable($0), yEnd: yEnd.plottable($0))._record
        }
    }
}

/// The sectors of a pie or donut for a whole collection, as a `SectorMark` per element.
public struct SectorPlot<Content: VectorizedChartContent>: _VectorizedPlot {
    public typealias DataElement = Content.DataElement
    let content: Content
    public var body: Content { content }
}

extension SectorPlot {
    public init<Data: RandomAccessCollection>(_ data: Data, angle: PlottableProjection<Data.Element, some Plottable>, innerRadius: MarkDimensions<Data.Element> = .automatic, outerRadius: MarkDimensions<Data.Element> = .automatic, angularInset: CGFloat? = nil) where Content == VectorizedSectorPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            SectorMark(angle: angle.plottable($0), innerRadius: innerRadius.resolve($0), outerRadius: outerRadius.resolve($0), angularInset: angularInset)._record
        }
    }

    public init<Data: RandomAccessCollection>(_ data: Data, angle: PlottableProjection<Data.Element, some Plottable>, innerRadius: MarkDimensions<Data.Element> = .automatic, outerRadius: MarkDimensions<Data.Element> = .automatic, angularInset: KeyPath<Data.Element, CGFloat>) where Content == VectorizedSectorPlotContent<Data> {
        content = _VectorizedPlotContent(data: data) {
            SectorMark(angle: angle.plottable($0), innerRadius: innerRadius.resolve($0), outerRadius: outerRadius.resolve($0), angularInset: $0[keyPath: angularInset])._record
        }
    }
}

// MARK: - Function plots

/// A curve drawn from a function rather than data: sampled across its domain, or the chart's x
/// domain, when the chart lays out.
public struct FunctionLinePlotContent: VectorizedChartContent {
    public typealias DataElement = Never
    let template: _MarkRecord

    public var body: Never { fatalError("Function plot content has no body") }

    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        var record = template
        record.index = records.count
        records.append(record)
    }

    @MainActor public func _collectElements(into records: inout [_MarkRecord], _ modify: (Never, inout _MarkRecord) -> Void) {
        _collect(into: &records)
    }
}

/// An area drawn from a function: under a curve, or between two.
public typealias FunctionAreaPlotContent = FunctionLinePlotContent

/// A resource's string, as `Text(_:)` shows it.
private func _label(_ resource: LocalizedStringResource) -> String {
    #if os(WASI) || os(Linux)
    resource.description
    #else
    String(localized: resource)
    #endif
}

/// Samples of `function` across a domain, at `count` intervals.
private func _samples(_ range: ClosedRange<Double>, _ count: Int, _ point: (Double) -> (x: Double, y: Double, yEnd: Double?)) -> [(x: Double, y: Double, yEnd: Double?)] {
    let steps = Swift.max(count, 1)
    let width = range.upperBound - range.lowerBound
    return (0...steps).map { point(range.lowerBound + width * Double($0) / Double(steps)) }
}

private func _functionRecord(_ kind: _MarkKind, x: String, y: String, domain: ClosedRange<Double>?,
                             sample: @escaping (ClosedRange<Double>, Int) -> [(x: Double, y: Double, yEnd: Double?)]) -> FunctionLinePlotContent {
    var record = _MarkRecord(kind: kind)
    record.xLabel = x
    record.yLabel = y
    record.sampler = _FunctionSampler(domain: domain, sample: sample)
    return FunctionLinePlotContent(template: record)
}

extension LinePlot where Content == FunctionLinePlotContent {
    /// The curve y = f(x), across the domain or else the chart's x domain.
    public init<S1: StringProtocol, S2: StringProtocol>(x: S1, y: S2, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        content = _functionRecord(.line, x: String(x), y: String(y), domain: domain) { range, count in
            _samples(range, count) { ($0, function($0), nil) }
        }
    }

    public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: x.key, y: y.key, domain: domain, function: function)
    }

    public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: x.resolvedString, y: y.resolvedString, domain: domain, function: function)
    }

    @_disfavoredOverload
    public init(x: LocalizedStringResource, y: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: _label(x), y: _label(y), domain: domain, function: function)
    }

    /// The parametric curve (x, y) = f(t), for t across the domain.
    public init<S1: StringProtocol, S2: StringProtocol, S3: StringProtocol>(x: S1, y: S2, t: S3, domain: ClosedRange<Double>, function: @escaping (Double) -> (x: Double, y: Double)) {
        content = _functionRecord(.line, x: String(x), y: String(y), domain: domain) { range, count in
            _samples(range, count) { let p = function($0); return (p.x, p.y, nil) }
        }
    }

    public init(x: LocalizedStringKey, y: LocalizedStringKey, t: LocalizedStringKey, domain: ClosedRange<Double>, function: @escaping (Double) -> (x: Double, y: Double)) {
        self.init(x: x.key, y: y.key, t: t.key, domain: domain, function: function)
    }

    public init(x: Text, y: Text, t: Text, domain: ClosedRange<Double>, function: @escaping (Double) -> (x: Double, y: Double)) {
        self.init(x: x.resolvedString, y: y.resolvedString, t: t.resolvedString, domain: domain, function: function)
    }

    @_disfavoredOverload
    public init(x: LocalizedStringResource, y: LocalizedStringResource, t: LocalizedStringResource, domain: ClosedRange<Double>, function: @escaping (Double) -> (x: Double, y: Double)) {
        self.init(x: _label(x), y: _label(y), t: _label(t), domain: domain, function: function)
    }
}

extension AreaPlot where Content == FunctionAreaPlotContent {
    /// The area between zero and y = f(x).
    public init<S1: StringProtocol, S2: StringProtocol>(x: S1, y: S2, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        content = _functionRecord(.area, x: String(x), y: String(y), domain: domain) { range, count in
            _samples(range, count) { ($0, function($0), nil) }
        }
    }

    public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: x.key, y: y.key, domain: domain, function: function)
    }

    public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: x.resolvedString, y: y.resolvedString, domain: domain, function: function)
    }

    @_disfavoredOverload
    public init(x: LocalizedStringResource, y: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> Double) {
        self.init(x: _label(x), y: _label(y), domain: domain, function: function)
    }

    /// The area between two curves, (yStart, yEnd) = f(x).
    public init<S1: StringProtocol, S2: StringProtocol, S3: StringProtocol>(x: S1, yStart: S2, yEnd: S3, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> (yStart: Double, yEnd: Double)) {
        content = _functionRecord(.area, x: String(x), y: String(yStart), domain: domain) { range, count in
            _samples(range, count) { let band = function($0); return ($0, band.yStart, band.yEnd) }
        }
    }

    public init(x: LocalizedStringKey, yStart: LocalizedStringKey, yEnd: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> (yStart: Double, yEnd: Double)) {
        self.init(x: x.key, yStart: yStart.key, yEnd: yEnd.key, domain: domain, function: function)
    }

    public init(x: Text, yStart: Text, yEnd: Text, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> (yStart: Double, yEnd: Double)) {
        self.init(x: x.resolvedString, yStart: yStart.resolvedString, yEnd: yEnd.resolvedString, domain: domain, function: function)
    }

    @_disfavoredOverload
    public init(x: LocalizedStringResource, yStart: LocalizedStringResource, yEnd: LocalizedStringResource, domain: ClosedRange<Double>? = nil, function: @escaping (Double) -> (yStart: Double, yEnd: Double)) {
        self.init(x: _label(x), yStart: _label(yStart), yEnd: _label(yEnd), domain: domain, function: function)
    }
}
