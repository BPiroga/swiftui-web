// Chart scales: the domain and range types the scale modifiers take (`ScaleDomain`,
// `ScaleRange`, `PositionScaleRange`), the kinds of scale (`ScaleType`), and the scale
// modifiers. A domain of values (`0...100`, `[0, 1000]`, `["Mon", "Tue"]`) fixes the x or y
// scale; `.automatic(includesZero:)` fits a numeric scale to the data. Colour and symbol
// scales given as a domain with a mapping are worked out over the domain's values. Scale
// types other than linear, position ranges, line style scales and symbol size scales are
// accepted and change nothing yet.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - Scale types

/// The ways a scale maps its domain onto its range.
public struct ScaleType: Hashable, Sendable {
    package enum Kind: Hashable, Sendable {
        case linear, log, date, category, squareRoot
        case symmetricLog(slopeAtZero: Double?)
        case power(exponent: Double)
    }

    package let kind: Kind

    package init(_ kind: Kind) { self.kind = kind }

    public static var linear: ScaleType { ScaleType(.linear) }
    public static var log: ScaleType { ScaleType(.log) }
    public static var date: ScaleType { ScaleType(.date) }
    public static var category: ScaleType { ScaleType(.category) }
    public static var squareRoot: ScaleType { ScaleType(.squareRoot) }
    public static var symmetricLog: ScaleType { ScaleType(.symmetricLog(slopeAtZero: nil)) }
    public static func symmetricLog(slopeAtZero: Double) -> ScaleType { ScaleType(.symmetricLog(slopeAtZero: slopeAtZero)) }
    public static func power(exponent: Double) -> ScaleType { ScaleType(.power(exponent: exponent)) }
}

// MARK: - Domains

/// What a scale domain tells the chart: the values it spans, or (automatic) whether a
/// numeric scale fitted to the data reaches zero.
public struct _ScaleDomainSpec {
    package var values: [_PlotValue]? = nil
    package var automatic = false
    package var includesZero: Bool? = nil
    package var reversed: Bool? = nil
    /// `.automatic(dataType:modifyInferredDomain:)`: changes the domain inferred from the data.
    package var modifyInferred: (([_PlotValue]) -> [_PlotValue])? = nil
}

/// A type that configures the domain of a chart scale.
public protocol ScaleDomain {
    var _scaleDomain: _ScaleDomainSpec { get }
}

extension ScaleDomain {
    public var _scaleDomain: _ScaleDomainSpec { _ScaleDomainSpec(automatic: true) }
}

/// A domain the chart infers from its data.
public struct AutomaticScaleDomain: ScaleDomain, @unchecked Sendable {
    package var includesZero: Bool?
    package var reversed: Bool?
    package var modifyInferred: (([_PlotValue]) -> [_PlotValue])? = nil

    public var _scaleDomain: _ScaleDomainSpec {
        _ScaleDomainSpec(automatic: true, includesZero: includesZero, reversed: reversed, modifyInferred: modifyInferred)
    }
}

extension ScaleDomain where Self == AutomaticScaleDomain {
    /// A domain inferred from the data; numeric scales include zero.
    public static var automatic: AutomaticScaleDomain { AutomaticScaleDomain() }

    /// A domain inferred from the data: `includesZero: false` fits a numeric scale to the data
    /// alone (`reversed` is accepted).
    public static func automatic(includesZero: Bool? = nil, reversed: Bool? = nil) -> AutomaticScaleDomain {
        AutomaticScaleDomain(includesZero: includesZero, reversed: reversed)
    }

    /// A domain inferred from the data, then changed by a function: it gets the inferred
    /// domain (a numeric or date scale's two ends, or the categories in order) and the scale
    /// spans what it leaves, as a domain given as an array would.
    public static func automatic<DataValue: Plottable>(includesZero: Bool? = nil, reversed: Bool? = nil, dataType: DataValue.Type, modifyInferredDomain: @escaping (inout [DataValue]) -> Void) -> AutomaticScaleDomain {
        var domain = AutomaticScaleDomain(includesZero: includesZero, reversed: reversed)
        domain.modifyInferred = { inferred in
            var typed = inferred.compactMap { _plottable(DataValue.self, from: $0) }
            modifyInferredDomain(&typed)
            return typed.map { $0.primitivePlottable._plotValue }
        }
        return domain
    }
}

/// A range of values (`0...100`, a span of dates): the scale runs from one end to the other.
extension ClosedRange: ScaleDomain where Bound: Plottable {
    public var _scaleDomain: _ScaleDomainSpec {
        _ScaleDomainSpec(values: [lowerBound.primitivePlottable._plotValue, upperBound.primitivePlottable._plotValue])
    }
}

/// Values (`[0, 1000]`, `["Mon", "Tue"]`): a continuous scale spans the smallest to the
/// largest, a categorical one has the categories in this order; no values leave the scale
/// automatic.
extension Array: ScaleDomain where Element: Plottable {
    public var _scaleDomain: _ScaleDomainSpec {
        _ScaleDomainSpec(values: map { $0.primitivePlottable._plotValue })
    }
}

extension _ScaleDomain {
    /// The scale a domain's values fix: numbers or dates from the least to the greatest,
    /// otherwise categories in order.
    package init?(values: [_PlotValue]) {
        guard !values.isEmpty else { return nil }
        let numbers = values.compactMap(\.number)
        if numbers.count == values.count, let low = numbers.min(), let high = numbers.max() {
            self = .numbers(low...high)
            return
        }
        let dates = values.compactMap(\.date)
        if dates.count == values.count, let low = dates.min(), let high = dates.max() {
            self = .dates(low...high)
            return
        }
        self = .categories(values.map(\.label))
    }
}

extension _ChartConfiguration {
    /// Applies a position scale's domain to the x or the y scale.
    package mutating func _setDomain(_ spec: _ScaleDomainSpec, horizontal: Bool) {
        if spec.automatic {
            if horizontal { xIncludesZero = spec.includesZero } else { yIncludesZero = spec.includesZero }
            if horizontal { xModifyInferred = spec.modifyInferred } else { yModifyInferred = spec.modifyInferred }
        } else if let values = spec.values, let domain = _ScaleDomain(values: values) {
            if horizontal { xDomain = domain } else { yDomain = domain }
        }
    }
}

// MARK: - Ranges

/// A type that configures the range of a chart scale.
public protocol ScaleRange {
    associatedtype VisualValue
}

/// A range for the x and y scales, in points.
public protocol PositionScaleRange: ScaleRange where VisualValue == CGFloat {}

/// The part of the plot's width or height a position scale maps onto.
public struct PlotDimensionScaleRange: PositionScaleRange, Sendable {
    public typealias VisualValue = CGFloat
    package var startPadding: CGFloat
    package var endPadding: CGFloat
}

extension PositionScaleRange where Self == PlotDimensionScaleRange {
    /// The plot's whole width or height.
    public static var plotDimension: PlotDimensionScaleRange {
        PlotDimensionScaleRange(startPadding: 0, endPadding: 0)
    }

    /// The plot's whole dimension, padded the same at both ends.
    public static func plotDimension(padding: CGFloat) -> PlotDimensionScaleRange {
        PlotDimensionScaleRange(startPadding: padding, endPadding: padding)
    }

    /// The plot's whole dimension, padded at each end.
    public static func plotDimension(startPadding: CGFloat = 0, endPadding: CGFloat = 0) -> PlotDimensionScaleRange {
        PlotDimensionScaleRange(startPadding: startPadding, endPadding: endPadding)
    }
}

/// The visual values from one end to the other (`10...200` symbol areas, `0...300` points).
extension ClosedRange: ScaleRange {
    public typealias VisualValue = Bound
}

extension ClosedRange: PositionScaleRange where Bound == CGFloat {}

/// Visual values in order, one for each domain value (styles, symbols, sizes).
extension Array: ScaleRange {
    public typealias VisualValue = Element
}

// MARK: - Modifiers

extension View {
    /// Fixes the x scale's domain (`0...100`, `[0, 1000]`, `["Mon", "Tue"]`) or fits it to the
    /// data (`.automatic(includesZero: false)`).
    public func chartXScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        let spec = domain._scaleDomain
        return _chart { $0._setDomain(spec, horizontal: true) }
    }

    public func chartYScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        let spec = domain._scaleDomain
        return _chart { $0._setDomain(spec, horizontal: false) }
    }

    /// A domain and the span of the plot it covers (the range's padding is accepted).
    public func chartXScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        let spec = domain._scaleDomain
        return _chart { $0._setDomain(spec, horizontal: true) }
    }

    public func chartYScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        let spec = domain._scaleDomain
        return _chart { $0._setDomain(spec, horizontal: false) }
    }

    /// The span of the plot a position scale covers (accepted; the padding is not applied).
    public func chartXScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartYScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { _chart { _ in } }

    /// The kind of scale (accepted; continuous scales are linear).
    public func chartXScale(type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartYScale(type: ScaleType? = nil) -> some View { _chart { _ in } }

    /// Colours for the domain's values, from a function of each.
    public func chartForegroundStyleScale<Domain: Collection, S: ShapeStyle>(domain: Domain, mapping: @escaping (Domain.Element) -> S) -> some View where Domain.Element: Plottable {
        let styles = domain.map { ($0.primitivePlottable._plotValue.seriesName, AnyShapeStyle(mapping($0))) }
        return _chart { $0.foregroundStyles = styles }
    }

    /// Accepted; colours follow the series in the order they appear.
    public func chartForegroundStyleScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartForegroundStyleScale(type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartForegroundStyleScale<DataValue: Plottable, S: ShapeStyle>(mapping: @escaping (DataValue) -> S) -> some View { _chart { _ in } }

    /// Symbols per series value (`["Online": .circle, "Store": .square]`).
    public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(_ mapping: KeyValuePairs<DataValue, S>) -> some View {
        let scale = mapping.map { ($0.key.primitivePlottable._plotValue.seriesName, $0.value._symbol ?? .circle) }
        return _chart { $0.symbolScale = scale }
    }

    /// Symbols for the domain's values, in order.
    public func chartSymbolScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue: ChartSymbolShape {
        let labels = domain._scaleDomain.values?.map(\.label) ?? []
        let symbols = (range as? [Range.VisualValue])?.map { $0._symbol ?? .circle } ?? []
        let scale = Array(zip(labels, symbols))
        return _chart { if !scale.isEmpty { $0.symbolScale = scale } }
    }

    /// Symbols for the domain's values, from a function of each.
    public func chartSymbolScale<Domain: Collection, S: ChartSymbolShape>(domain: Domain, mapping: @escaping (Domain.Element) -> S) -> some View where Domain.Element: Plottable {
        let scale = domain.map { ($0.primitivePlottable._plotValue.seriesName, mapping($0)._symbol ?? .circle) }
        return _chart { $0.symbolScale = scale }
    }

    /// Accepted; symbols follow the marks' own.
    public func chartSymbolScale<Domain: ScaleDomain>(domain: Domain) -> some View { _chart { _ in } }
    public func chartSymbolScale(range: [any ChartSymbolShape]) -> some View { _chart { _ in } }
    public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(mapping: @escaping (DataValue) -> S) -> some View { _chart { _ in } }

    /// Line styles by series value (accepted; lines keep their own style).
    public func chartLineStyleScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, StrokeStyle>) -> some View { _chart { _ in } }
    public func chartLineStyleScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> StrokeStyle) -> some View { _chart { _ in } }
    public func chartLineStyleScale<Domain: ScaleDomain>(domain: Domain) -> some View { _chart { _ in } }
    public func chartLineStyleScale<Range: ScaleRange>(range: Range) -> some View where Range.VisualValue == StrokeStyle { _chart { _ in } }
    public func chartLineStyleScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue == StrokeStyle { _chart { _ in } }
    public func chartLineStyleScale<Domain: Collection>(domain: Domain, mapping: @escaping (Domain.Element) -> StrokeStyle) -> some View where Domain.Element: Plottable { _chart { _ in } }

    /// Symbol sizes by series value (accepted; symbols keep their own size).
    public func chartSymbolSizeScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, CGFloat>) -> some View { _chart { _ in } }
    public func chartSymbolSizeScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> CGFloat) -> some View { _chart { _ in } }
    public func chartSymbolSizeScale(type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartSymbolSizeScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { _chart { _ in } }
    public func chartSymbolSizeScale<Range: ScaleRange>(range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue == CGFloat { _chart { _ in } }
    public func chartSymbolSizeScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue == CGFloat { _chart { _ in } }
    public func chartSymbolSizeScale<Domain: Collection>(domain: Domain, mapping: @escaping (Domain.Element) -> CGFloat) -> some View where Domain.Element: Plottable { _chart { _ in } }
}

// MARK: - The z axis

/// The z axis belongs to 3D charts (`Chart3D`), which draw in depth: on a 2D chart, as on
/// Apple's, these change nothing, so they are accepted.
extension View {
    public func chartZAxis(_ visibility: Visibility) -> some View { self }

    public func chartZAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View { self }

    public func chartZAxisLabel(_ label: some StringProtocol, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        self
    }

    public func chartZScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View { self }

    public func chartZScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View { self }

    public func chartZScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View { self }

    public func chartZSelection<P: Plottable>(value: Binding<P?>) -> some View { self }

    public func chartZSelection<P: Plottable & Comparable>(range: Binding<ClosedRange<P>?>) -> some View { self }
}
