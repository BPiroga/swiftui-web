// What a chart proxy tells an overlay beyond positions: the span a value covers (a band, or a
// point on a continuous scale), the scales' domains, the colour and symbol each series got,
// and the angle around a pie's centre. The selection calls are accepted; chart selection is
// not wired yet. Line style and symbol size scales are not applied, so they answer nothing.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// A type-erased chart symbol.
public struct AnyChartSymbolShape: ChartSymbolShape {
    private let shapePath: @Sendable (CGRect) -> Path
    public let perceptualUnitRect: CGRect
    public let _symbol: _SymbolShape?

    public init<S: ChartSymbolShape>(_ shape: S) {
        shapePath = { shape.path(in: $0) }
        perceptualUnitRect = shape.perceptualUnitRect
        _symbol = shape._symbol
    }

    public func path(in rect: CGRect) -> Path { shapePath(rect) }
}

extension ChartProxy {
    /// The plot's container (approximated by the plot area: axis labels are outside it).
    public var plotContainerFrame: Anchor<CGRect>? { plotAreaFrame }

    /// The x positions a value spans in the plot's coordinates: its band on a categorical
    /// scale, its single position on a continuous one.
    public func positionRange<P: Plottable>(forX value: P) -> ClosedRange<CGFloat>? {
        let v = value.primitivePlottable._plotValue
        if let band = model.x.band(of: v) {
            return (band.lowerBound * geometry.plot.width)...(band.upperBound * geometry.plot.width)
        }
        guard let x = position(forX: value) else { return nil }
        return x...x
    }

    /// The y positions a value spans in the plot's coordinates (y grows downwards).
    public func positionRange<P: Plottable>(forY value: P) -> ClosedRange<CGFloat>? {
        let v = value.primitivePlottable._plotValue
        if let band = model.y.band(of: v) {
            let height = geometry.plot.height
            return (height * (1 - band.upperBound))...(height * (1 - band.lowerBound))
        }
        guard let y = position(forY: value) else { return nil }
        return y...y
    }

    /// The rectangle a pair of values spans.
    public func positionRange<X: Plottable, Y: Plottable>(for value: (x: X, y: Y)) -> CGRect? {
        guard let x = positionRange(forX: value.x), let y = positionRange(forY: value.y) else { return nil }
        return CGRect(x: x.lowerBound, y: y.lowerBound, width: x.upperBound - x.lowerBound, height: y.upperBound - y.lowerBound)
    }

    /// The x scale's domain: its categories in order, or its two ends.
    public func xDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] {
        Self.domain(of: model.x, as: dataType)
    }

    public func yDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] {
        Self.domain(of: model.y, as: dataType)
    }

    private static func domain<P: Plottable>(of scale: _Scale, as type: P.Type) -> [P] {
        switch scale.kind {
        case .nominal:
            return scale.categories.compactMap { _plottable(type, from: .category($0)) }
        case .quantitative:
            return [scale.domain.lowerBound, scale.domain.upperBound].compactMap { _plottable(type, from: .number($0)) }
        case .temporal:
            return [scale.domain.lowerBound, scale.domain.upperBound].compactMap {
                _plottable(type, from: .date(Date(timeIntervalSinceReferenceDate: $0)))
            }
        }
    }

    /// A series name back as a value of the type asked for (a string, or the number it shows).
    private static func seriesValue<P: Plottable>(_ name: String, as type: P.Type) -> P? {
        _plottable(type, from: .category(name)) ?? Double(name).flatMap { _plottable(type, from: .number($0)) }
    }

    /// The colour the chart gave a series value.
    public func foregroundStyle<P: Plottable>(for value: P) -> AnyShapeStyle? {
        let name = value.primitivePlottable._plotValue.label
        return model.series.first { $0.name == name }?.style
    }

    /// The series values that have colours, in the legend's order.
    public func foregroundStyleDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] {
        model.series.compactMap { Self.seriesValue($0.name, as: dataType) }
    }

    /// The symbol the symbol scale gave a series value.
    public func symbol<P: Plottable>(for value: P) -> AnyChartSymbolShape? {
        let name = value.primitivePlottable._plotValue.label
        return model.symbolsBySeries[name].map { AnyChartSymbolShape(BasicChartSymbolShape(_symbol: $0)) }
    }

    /// The series values the symbol scale names, in the legend's order.
    public func symbolDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] {
        model.series.filter { model.symbolsBySeries[$0.name] != nil }.compactMap { Self.seriesValue($0.name, as: dataType) }
    }

    /// Line style and symbol size scales are not applied, so there is nothing to report.
    public func lineStyle<P: Plottable>(for value: P) -> StrokeStyle? { nil }
    public func lineStyleDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] { [] }
    public func symbolSize<P: Plottable>(for value: P) -> CGFloat? { nil }
    public func symbolSizeDomain<P: Plottable>(dataType: P.Type = P.self) -> [P] { [] }

    /// The angle of a point around the plot's centre: zero at 12 o'clock, growing clockwise.
    public func angle(at location: CGPoint) -> Angle {
        let dx = Double(location.x - geometry.plot.width / 2)
        let dy = Double(location.y - geometry.plot.height / 2)
        var radians = _atan2(dx, -dy)
        if radians < 0 { radians += 2 * .pi }
        return Angle(radians: radians)
    }

    /// Accepted; angle values are not looked up yet.
    public func value<P: Plottable>(atAngle angle: Angle, as type: P.Type = P.self) -> P? { nil }

    /// Accepted; chart selection is not wired yet.
    public func selectXValue(at position: CGFloat) {}
    public func selectYValue(at position: CGFloat) {}
    public func selectXRange(from start: CGFloat, to end: CGFloat) {}
    public func selectYRange(from start: CGFloat, to end: CGFloat) {}
    public func selectAngleValue(at angle: Angle) {}
}
