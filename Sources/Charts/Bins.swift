// Bins: a numeric range cut into intervals, for histograms and colour bands
// (`NumberBins(range: 0...10, count: 5).index(for: 3.2)`).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// One interval of a set of bins: from its lower bound up to, not including, its upper bound
/// (the last bin includes its upper bound).
public struct ChartBinRange<Bound: Comparable & Sendable>: Equatable, Sendable {
    public var lowerBound: Bound
    public var upperBound: Bound
    /// Whether the range includes its upper bound: only the last bin of a set does.
    package var isClosed = false

    public init(lowerBound: Bound, upperBound: Bound) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
    }

    package init(lowerBound: Bound, upperBound: Bound, isClosed: Bool) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.isClosed = isClosed
    }

    /// Two ranges are equal when their bounds are.
    public static func == (a: ChartBinRange, b: ChartBinRange) -> Bool {
        a.lowerBound == b.lowerBound && a.upperBound == b.upperBound
    }
}

extension ChartBinRange: RangeExpression {
    /// Whether the value is in the bin: from the lower bound up to the upper bound, which the
    /// last bin includes and the others don't.
    public func contains(_ element: Bound) -> Bool {
        element >= lowerBound && (isClosed ? element <= upperBound : element < upperBound)
    }

    /// The bin as a half-open range of a collection's indices.
    public func relative<C: Collection>(to collection: C) -> Range<Bound> where C.Index == Bound {
        isClosed ? lowerBound..<collection.index(after: upperBound) : lowerBound..<upperBound
    }
}

/// A numeric range cut into intervals at thresholds.
public struct NumberBins<Value: BinaryFloatingPoint & Sendable>: RandomAccessCollection, Equatable, Sendable {
    /// The edges of the bins, in increasing order: one more than there are bins.
    public let thresholds: [Value]

    /// Bins with the given edges (sorted; at least two make one bin).
    public init(thresholds: [Value]) {
        self.thresholds = thresholds.sorted()
    }

    /// `count` bins of equal width across `range`.
    public init(range: ClosedRange<Value>, count: Int) {
        let n = Swift.max(count, 1)
        let width = (range.upperBound - range.lowerBound) / Value(n)
        thresholds = (0...n).map { $0 == n ? range.upperBound : range.lowerBound + Value($0) * width }
    }

    /// Bins of width `size` from the range's lower bound until they cover its upper bound.
    public init(size: Value, range: ClosedRange<Value>) {
        guard size > 0 else { thresholds = [range.lowerBound, range.upperBound]; return }
        var edges = [range.lowerBound]
        while let last = edges.last, last < range.upperBound { edges.append(last + size) }
        if edges.count == 1 { edges.append(range.lowerBound + size) }
        thresholds = edges
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }

    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<NumberBins<Value>>
    public typealias SubSequence = Slice<NumberBins<Value>>

    public subscript(position: Int) -> ChartBinRange<Value> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isClosed: position == endIndex - 1)
    }

    /// The bin a value falls in; values past either end go to the first or the last bin.
    public func index(for value: Value) -> Int {
        guard count > 1 else { return 0 }
        for i in 1..<thresholds.count - 1 where value < thresholds[i] { return i - 1 }
        return count - 1
    }
}

/// A date range cut into calendar intervals (`DateBins(unit: .hour, by: 3, range: day)`): the
/// thresholds start at the unit's start at or before the lower bound and step by `by` units
/// until they cover the upper bound.
public struct DateBins: RandomAccessCollection, Equatable, Sendable {
    /// The edges of the bins, in increasing order: one more than there are bins.
    public let thresholds: [Date]

    /// Bins with the given edges (sorted; at least two make one bin).
    public init(thresholds: [Date]) {
        self.thresholds = thresholds.sorted()
    }

    /// Bins `by` calendar units wide across `range`.
    public init(unit: Calendar.Component, by step: Int = 1, calendar: Calendar = .current, range: ClosedRange<Date>) {
        let n = Swift.max(step, 1)
        var edges = [_unitStart(calendar, unit, range.lowerBound) ?? range.lowerBound]
        while let last = edges.last, last < range.upperBound, edges.count < 10_000,
              let next = calendar.date(byAdding: unit, value: n, to: last), next > last {
            edges.append(next)
        }
        if edges.count == 1, let next = calendar.date(byAdding: unit, value: n, to: edges[0]) { edges.append(next) }
        thresholds = edges
    }

    /// Bins `timeInterval` seconds wide from the range's lower bound until they cover its upper bound.
    public init(timeInterval: TimeInterval, range: ClosedRange<Date>) {
        guard timeInterval > 0 else { thresholds = [range.lowerBound, range.upperBound]; return }
        var edges = [range.lowerBound]
        while let last = edges.last, last < range.upperBound, edges.count < 10_000 { edges.append(last.addingTimeInterval(timeInterval)) }
        if edges.count == 1 { edges.append(range.lowerBound.addingTimeInterval(timeInterval)) }
        thresholds = edges
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }

    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<DateBins>
    public typealias SubSequence = Slice<DateBins>

    public subscript(position: Int) -> ChartBinRange<Date> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isClosed: position == endIndex - 1)
    }

    /// The bin a date falls in; dates past either end go to the first or the last bin.
    public func index(for value: Date) -> Int {
        guard count > 1 else { return 0 }
        for i in 1..<thresholds.count - 1 where value < thresholds[i] { return i - 1 }
        return count - 1
    }
}
