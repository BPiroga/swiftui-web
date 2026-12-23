/// Modes for compositing a view with overlapping content (`View.blendMode`) or a Canvas
/// context's drawing with what the canvas holds (`GraphicsContext.blendMode`, which also has the
/// last six, the Porter-Duff operators a view's blend mode does not).
public enum BlendMode: Hashable, Sendable, CaseIterable {
    case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight
    case difference, exclusion, hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter
    // New modes go at the end: the position is the display list's encoding.
    case copy, sourceIn, sourceOut, destinationIn, destinationAtop, xor

    /// Whether the result depends on the destination's alpha, or erases the destination: such a
    /// mode composites with the layer it draws in, not with what is under that layer (a canvas
    /// that uses one paints in a group of its own).
    public var _readsDestinationAlpha: Bool {
        switch self {
        case .sourceAtop, .destinationOver, .destinationOut, .copy, .sourceIn, .sourceOut, .destinationIn, .destinationAtop, .xor: return true
        default: return false
        }
    }

    /// Whether the mode changes the destination where the source is clear (it replaces or
    /// erases it there). A blend group in such a mode composites over the whole of its bounds,
    /// inside the clip, not only where its content painted.
    public var _changesDestinationUnderClearSource: Bool {
        switch self {
        case .copy, .sourceIn, .sourceOut, .destinationIn, .destinationAtop: return true
        default: return false
        }
    }

    /// The mode's position in `allCases`, the display list's encoding.
    public var _index: Int { Self.allCases.firstIndex(of: self)! }
}
