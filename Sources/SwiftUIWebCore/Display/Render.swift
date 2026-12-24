// The runtime's frame: the laid-out tree painted into a display list (`PaintContext` is in
// WebGraphics/Display/PaintContext.swift).

extension Runtime {
    /// Paints the laid-out tree into a display list at `scale` pixels per point.
    public func render(scale: CGFloat = 2) -> DisplayList {
        // The root's profile is current from the first node on: a node whose paint override
        // skips the base selection (pickers) otherwise reads whatever table was last used.
        let previousMetrics = PlatformMetrics.select(rootEnvironment.platformProfile)
        defer { PlatformMetrics.current = previousMetrics }
        var list = DisplayList()
        let context = PaintContext(origin: .zero, scale: scale)
        hostElementsThisFrame = []
        defer { hostElementsLastFrame = hostElementsThisFrame }
        if paintsWindowBackground {
            list.append(.fillRect(context.absoluteRect(CGRect(origin: .zero, size: layoutSize)), rootEnvironment._windowBackground))
        }
        // A full-screen cover at rest hides the window under it.
        if coveringPresentation == nil {
            for node in root.layoutChildren {
                node.paint(into: &list, context: context.child(at: node.presentedFrame))
            }
            toolbar?.paint(into: &list, context: context)
        }
        paintPresentations(into: &list, context: context)
        paintFocusRing(into: &list, context: context)
        paintTooltip(into: &list, context: context)
        paintDragPreview(into: &list, context: context)
        return list
    }
}

extension DisplayList {
    /// Fades the commands appended since `start` to `opacity`, as one group when they may
    /// overlap; nothing to do for one drawn text or a full opacity.
    package mutating func fade(from start: Int, by opacity: Double) {
        guard opacity < 1, start < commands.count else { return }
        if commands.count == start + 1, case .drawText(let text, let font, let origin, let color) = commands[start] {
            commands[start] = .drawText(text, font, origin: origin, color.multiplyingAlpha(by: opacity))
            return
        }
        commands.insert(.beginGroup(opacity: max(0, opacity)), at: start)
        commands.append(.endGroup)
    }

    /// The colour a screen lies on: the last opaque fill that covers `bounds` before the
    /// content at `start` or among its first commands.
    package func ground(from start: Int, over bounds: CGRect) -> RGBA? {
        let inner = bounds.insetBy(dx: 1, dy: 1)
        func covering(_ command: DisplayCommand) -> RGBA? {
            switch command {
            case .fillRect(let rect, let color) where color.alpha > 0.98 && rect.contains(inner): color
            case .fillRRect(let rect, _, let color) where color.alpha > 0.98 && rect.contains(inner): color
            case .fillPath(let path, let color, _) where color.alpha > 0.98 && path.boundingRect.contains(inner): color
            default: nil
            }
        }
        // A ground comes before the content: no need to read a long screen to its end.
        let from = min(start, commands.count)
        var found: RGBA?
        for command in commands[from...].prefix(60) { if let color = covering(command) { found = color } }
        if found != nil { return found }
        for command in commands[..<from].reversed().prefix(60) { if let color = covering(command) { return color } }
        return nil
    }
}
