// Painting an SF Symbol stand-in glyph (`SystemSymbolGlyphs`) into a rectangle, shared by the
// image node and text with inline images (`Text(Image(systemName:))`).

/// The colours a rendering mode gives the two parts of a stand-in glyph: its first element (the
/// container of an enclosed symbol) and the rest. `rest` nil is cut out of a filled container
/// (the knockout colour); `split` draws an outlined glyph's two parts in the two colours.
package struct _SymbolLayerColors: Equatable {
    package var container: RGBA
    package var rest: RGBA?
    package var split = false
}

package enum _SymbolPainter {
    /// Draws `symbol` fitted into `bounds` (absolute coordinates) in `color`, stroked at a width
    /// that follows the font weight. `layers` are a rendering mode's colours; they replace
    /// `color` and the gradient.
    package static func paint(_ symbol: (glyph: SymbolGlyph, outline: SymbolGlyphOutline), in bounds: CGRect, weight: Int, color: RGBA, gradient: DisplayGradient? = nil,
                              layers: _SymbolLayerColors? = nil, into list: inout DisplayList) {
        let gradient = layers == nil ? gradient : nil
        let color = layers?.container ?? color
        guard bounds.width > 0, bounds.height > 0 else { return }
        let (x0, y0, x1, y1) = symbol.outline.bounds
        let outlineWidth = CGFloat(x1 - x0), outlineHeight = CGFloat(y1 - y0)
        guard outlineWidth > 0, outlineHeight > 0 else { return }
        let scale = min(bounds.width / outlineWidth, bounds.height / outlineHeight)
        let origin = CGPoint(x: bounds.midX - (CGFloat(x0) + outlineWidth / 2) * scale, y: bounds.midY - (CGFloat(y0) + outlineHeight / 2) * scale)
        let ops = symbol.outline.ops
        func path(_ range: Range<Int>, into existing: Path = Path()) -> Path {
            var path = existing
            var i = range.lowerBound
            func point() -> CGPoint {
                defer { i += 2 }
                return CGPoint(x: origin.x + CGFloat(ops[i]) * scale, y: origin.y + CGFloat(ops[i + 1]) * scale)
            }
            while i < range.upperBound {
                let op = ops[i]; i += 1
                switch op {
                case 0: path.move(to: point())
                case 1: path.addLine(to: point())
                case 2: let c1 = point(), c2 = point(), to = point(); path.addCurve(to: to, control1: c1, control2: c2)
                default: path.closeSubpath()
                }
            }
            return path
        }
        let weightFactor: CGFloat = weight >= 700 ? 1.2 : weight >= 600 ? 1.0 : weight < 400 ? 0.6 : 0.8
        let style = StrokeStyle(lineWidth: 2 * scale * weightFactor, lineCap: .round, lineJoin: .round)
        let knockout = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
        // A foreground gradient spans the symbol's frame (as a text's spans its frame).
        func fill(_ path: Path) -> DisplayCommand { gradient.map { .fillGradient(path, $0) } ?? .fillPath(path, color, eoFill: false) }
        func stroke(_ path: Path) -> DisplayCommand { gradient.map { .strokeGradient(path, style: style, $0) } ?? .strokePath(path, style: style, color) }
        // The glyph's two parts: its container and the rest. The container is the first element
        // when that holds the rest; otherwise the subpath that holds every other one (square-star
        // lists its star first, octagon-alert its mark); with neither, the first element.
        func paths(_ ranges: [Range<Int>]) -> Path { ranges.reduce(Path()) { path($1, into: $0) } }
        // Whether `outer` holds `inner`, by their edges: Foundation's `CGRect.contains(_:)` off
        // Apple platforms compares a union's recomputed size, which rounding makes unequal.
        func holds(_ outer: CGRect, _ inner: CGRect) -> Bool {
            !outer.isNull && !inner.isNull && inner.minX >= outer.minX - 0.01 && inner.minY >= outer.minY - 0.01
                && inner.maxX <= outer.maxX + 0.01 && inner.maxY <= outer.maxY + 0.01
        }
        let split = min(symbol.outline.firstElement, ops.count)
        var containerOps = [0..<split], restOps = split < ops.count ? [split..<ops.count] : []
        if symbol.glyph.mode == 2 || layers?.split == true, !restOps.isEmpty, split > 0,
           !holds(path(0..<split).boundingRect, path(split..<ops.count).boundingRect) {
            var subpaths: [Range<Int>] = []
            var i = 0, start = 0
            while i < ops.count {
                let op = ops[i]
                if op == 0, i > start { subpaths.append(start..<i); start = i }
                i += op == 2 ? 7 : op == 3 ? 1 : 3
            }
            if start < ops.count { subpaths.append(start..<ops.count) }
            let boxes = subpaths.map { path($0).boundingRect }
            if let holder = boxes.indices.first(where: { index in
                boxes.indices.allSatisfy { $0 == index || (boxes[index] != boxes[$0] && holds(boxes[index], boxes[$0])) }
            }), subpaths.count > 1 {
                containerOps = [subpaths[holder]]
                restOps = subpaths.enumerated().filter { $0.offset != holder }.map(\.element)
            }
        }
        switch symbol.glyph.mode {
        case 1:
            let whole = path(0..<ops.count)
            list.append(fill(whole))
            list.append(stroke(whole))
        case 2:
            let first = paths(containerOps)
            if layers != nil, color.alpha < 1 {
                // A faded container: its fill and stroke overlap, so they are drawn opaque and
                // faded together (one layer, as SwiftUI's is).
                var opaque = color
                opaque.alpha = 1
                list.append(.beginGroup(opacity: color.alpha))
                list.append(.fillPath(first, opaque, eoFill: false))
                list.append(.strokePath(first, style: style, opaque))
                list.append(.endGroup)
            } else {
                list.append(fill(first))
                list.append(stroke(first))
            }
            if !restOps.isEmpty {
                list.append(.strokePath(paths(restOps), style: style, layers?.rest ?? knockout))
            }
        default:
            if let layers, layers.split, let rest = layers.rest, !restOps.isEmpty {
                // An outlined container and its glyph, each in its layer's colour.
                list.append(stroke(paths(containerOps)))
                list.append(.strokePath(paths(restOps), style: style, rest))
            } else {
                list.append(stroke(path(0..<ops.count)))
            }
        }
    }
}
