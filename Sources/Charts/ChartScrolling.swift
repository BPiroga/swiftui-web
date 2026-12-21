// Scroll target behaviors for charts (`chartScrollTargetBehavior(_:)`): the value-aligned
// behavior and its options. Charts here do not scroll yet (the scrolling modifiers in Axis.swift
// are accepted and do nothing), so a behavior is kept as given and a chart's scroll target is
// left where the gesture put it.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// A type that configures the scroll behavior of charts.
public protocol ChartScrollTargetBehavior: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext)
}

extension ChartScrollTargetBehavior {
    /// A chart behavior outside a chart has no chart to align to: the target stays as proposed.
    public func updateTarget(_ target: inout ScrollTarget, context: ScrollTargetBehaviorContext) {}
}

/// Contextual information that you can use to determine how to best adjust how charts scroll.
@dynamicMemberLookup
public struct ChartScrollTargetBehaviorContext {
    /// The chart proxy that you use to access the scales and plot area of the chart.
    public var chartProxy: ChartProxy
    package var scrollContext: ScrollTargetBehaviorContext

    package init(chartProxy: ChartProxy, scrollContext: ScrollTargetBehaviorContext) {
        self.chartProxy = chartProxy
        self.scrollContext = scrollContext
    }

    public subscript<T>(dynamicMember keyPath: KeyPath<ScrollTargetBehaviorContext, T>) -> T {
        scrollContext[keyPath: keyPath]
    }
}

/// How the value-aligned chart scroll target behavior aligns to major values on a swipe.
public struct MajorValueAlignment<Value: Plottable> {
    package enum Kind {
        case page
        case unit(Value)
        case matching(DateComponents)
    }
    package let kind: Kind

    /// The size of the visible domain, which is a page.
    public static var page: MajorValueAlignment<Value> { MajorValueAlignment(kind: .page) }
    /// Align to multiples of `unit`.
    public static func unit(_ unit: Value) -> MajorValueAlignment<Value> { MajorValueAlignment(kind: .unit(unit)) }
    /// Align to dates matching the calendar components.
    public static func matching(_ components: DateComponents) -> MajorValueAlignment<Value> { MajorValueAlignment(kind: .matching(components)) }
}

/// The amount of marks that can be scrolled at a time.
public struct ValueAlignedLimitBehavior: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, always, never }
    package let kind: Kind

    /// Limits scrolls on platforms whose charts page by default.
    public static var automatic: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .automatic) }
    /// Always limits a scroll to a nearby value.
    public static var always: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .always) }
    /// Never limits a scroll.
    public static var never: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .never) }
}

/// A scroll target behavior that aligns to values spaced at regular intervals along the
/// scrollable axes.
public struct ValueAlignedChartScrollTargetBehavior: ChartScrollTargetBehavior {
    /// The alignment along one axis: a calendar match for dates, or a numeric unit.
    package enum Spacing {
        case matching(DateComponents)
        case unit(Double)
    }
    package enum Major {
        case page
        case matching(DateComponents)
        case unit(Double)
    }
    package let x: Spacing?
    package let y: Spacing?
    package let xMajor: Major?
    package let yMajor: Major?
    package let limitBehavior: ValueAlignedLimitBehavior

    private static func major<V: Plottable>(_ alignment: MajorValueAlignment<V>?) -> Major? {
        switch alignment?.kind {
        case nil: return nil
        case .page: return .page
        case .matching(let components): return .matching(components)
        case .unit(let unit): return .unit(unit.primitivePlottable._plotValue.number ?? 0)
        }
    }

    private static func spacing<V: Plottable>(_ unit: V) -> Spacing {
        .unit(unit.primitivePlottable._plotValue.number ?? 0)
    }

    /// Aligns the scrolling axis to dates matching `matching`.
    public init(matching: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil,
                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(matching); y = .matching(matching)
        xMajor = Self.major(majorAlignment); yMajor = xMajor
        self.limitBehavior = limitBehavior
    }

    /// Aligns the scrolling axis to multiples of `unit`.
    public init<T: Plottable & Numeric>(unit: T, majorAlignment: MajorValueAlignment<T>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(unit); y = x
        xMajor = Self.major(majorAlignment); yMajor = xMajor
        self.limitBehavior = limitBehavior
    }

    public init(xMatching: DateComponents, yMatching: DateComponents,
                xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(xMatching); y = .matching(yMatching)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<Y: Plottable & Numeric>(xMatching: DateComponents, yUnit: Y,
                                        xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(xMatching); y = Self.spacing(yUnit)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<X: Plottable & Numeric>(xUnit: X, yMatching: DateComponents,
                                        xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(xUnit); y = .matching(yMatching)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y,
                                                                xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(xUnit); y = Self.spacing(yUnit)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    /// Charts do not scroll yet, so the target stays as proposed.
    public func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext) {}

    public func properties(context: ScrollTargetBehaviorPropertiesContext) -> ScrollTargetBehaviorProperties {
        var properties = ScrollTargetBehaviorProperties()
        properties.limitsScrolls = limitBehavior.kind == .always
        return properties
    }
}

extension ChartScrollTargetBehavior where Self == ValueAlignedChartScrollTargetBehavior {
    public static func valueAligned(matching: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil,
                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(matching: matching, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<P: Plottable & Numeric>(unit: P, majorAlignment: MajorValueAlignment<P>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(unit: unit, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned(xMatching: DateComponents, yMatching: DateComponents,
                                    xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xMatching: xMatching, yMatching: yMatching, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<Y: Plottable & Numeric>(xMatching: DateComponents, yUnit: Y,
                                                            xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xMatching: xMatching, yUnit: yUnit, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<X: Plottable & Numeric>(xUnit: X, yMatching: DateComponents,
                                                            xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xUnit: xUnit, yMatching: yMatching, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y,
                                                                                    xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xUnit: xUnit, yUnit: yUnit, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
}

extension View {
    /// Sets how charts in this view settle after a scroll (accepted; charts do not scroll yet).
    public func chartScrollTargetBehavior(_ behavior: some ChartScrollTargetBehavior) -> some View { self }

    /// The length of the visible y domain of scrollable charts (accepted; charts do not scroll yet).
    public func chartYVisibleDomain(length: some Numeric) -> some View { self }

    /// Selects a range of y values (accepted; chart selection does nothing yet).
    public func chartYSelection<V: Plottable>(range: Binding<ClosedRange<V>?>) -> some View { self }
}
