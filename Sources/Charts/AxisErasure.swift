// Type-erased axis content and marks, and the descriptions of the axis option types.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// Axis content of any type, so different axes can be stored or returned as one type.
@frozen
public struct AnyAxisContent: AxisContent {
    public let _axisMarks: [AxisMarks]
    public init(_ content: any AxisContent) { _axisMarks = content._axisMarks }
    public init(erasing content: some AxisContent) { _axisMarks = content._axisMarks }
}

/// An axis mark of any type (a grid line, tick or label, modified or not).
@frozen
public struct AnyAxisMark: AxisMark {
    public let _part: _AxisPart
    public init(_ mark: any AxisMark) { _part = mark._part }
    public init(erasing mark: some AxisMark) { _part = mark._part }
}

extension AxisMarkPosition: CustomStringConvertible {
    public var description: String {
        switch self {
        case .automatic: return "automatic"
        case .leading: return "leading"
        case .trailing: return "trailing"
        case .top: return "top"
        case .bottom: return "bottom"
        }
    }
}

extension AxisMarkPreset: CustomStringConvertible {
    public var description: String {
        switch self {
        case .automatic: return "automatic"
        case .aligned: return "aligned"
        case .extended: return "extended"
        case .inset: return "inset"
        }
    }
}

extension AxisMarkValues: CustomStringConvertible {
    public var description: String {
        switch kind {
        case .automatic(let count, let stride, _, _):
            var parts: [String] = []
            if let count { parts.append("desiredCount: \(count)") }
            if let stride { parts.append("minimumStride: \(_axisNumber(stride))") }
            return parts.isEmpty ? "automatic" : "automatic(\(parts.joined(separator: ", ")))"
        case .values(let values): return "values([\(values.map(\.label).joined(separator: ", "))])"
        case .strideBy(let step): return "stride(by: \(_axisNumber(step)))"
        case .strideCalendar(let component, let count): return "stride(by: \(component), count: \(count))"
        }
    }
}

extension AxisTick.Length: CustomStringConvertible {
    public var description: String {
        switch kind {
        case .automatic: return "automatic"
        case .label(let extra): return extra == 0 ? "label" : "label(extendPastBy: \(_axisNumber(Double(extra))))"
        case .longestLabel(let extra): return extra == 0 ? "longestLabel" : "longestLabel(extendPastBy: \(_axisNumber(Double(extra))))"
        case .fixed(let length): return "fixed(\(_axisNumber(Double(length))))"
        }
    }
}

extension AxisValueLabelCollisionResolution: CustomStringConvertible {
    public var description: String {
        switch kind {
        case .automatic: return "automatic"
        case .greedy(let priority, let spacing):
            if priority == 0 && spacing == nil { return "greedy" }
            return "greedy(priority: \(_axisNumber(priority)), minimumSpacing: \(spacing.map { _axisNumber(Double($0)) } ?? "nil"))"
        case .disabled: return "disabled"
        case .truncate: return "truncate"
        }
    }
}

extension AxisValueLabelOrientation: CustomStringConvertible {
    public var description: String {
        switch kind {
        case .automatic: return "automatic"
        case .horizontal: return "horizontal"
        case .vertical: return "vertical"
        case .verticalReversed: return "verticalReversed"
        }
    }
}

/// A number without a trailing ".0" when it is whole.
private func _axisNumber(_ value: Double) -> String {
    value.rounded() == value && abs(value) < 1e15 ? String(Int(value)) : String(value)
}
