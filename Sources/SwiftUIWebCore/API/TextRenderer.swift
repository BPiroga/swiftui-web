// Text renderers (iOS 18, macOS 15): a renderer set with `textRenderer(_:)` draws the text views
// under it from their laid-out lines and runs, in a graphics context the size of the text.
// A run carries the custom attributes of the text it came from (`Text.customAttribute`), so a
// renderer can fill behind some runs and draw the rest as they would have drawn (Harbour's
// highlighted search matches). Each run draws its glyphs, inline images and decorations as the
// text would have; a renderer's own sizing (`sizeThatFits`) is not consulted.
import WebFoundation

/// A value a text carries for its renderer to read (`Text.customAttribute`).
public protocol TextAttribute: Hashable {}

/// A custom attribute, held erased in a text's modifiers.
package struct _AnyTextAttribute: Equatable, @unchecked Sendable {
    package let value: AnyHashable
    package let type: ObjectIdentifier
}

extension Text {
    /// Adds a custom attribute for a text renderer to read from the runs this text lays out as.
    public func customAttribute<T: TextAttribute>(_ value: T) -> Text {
        var t = self
        t.modifiers.customAttributes.append(_AnyTextAttribute(value: AnyHashable(value), type: ObjectIdentifier(T.self)))
        return t
    }
}

/// A value that draws text views from their layout (`textRenderer(_:)`).
@MainActor @preconcurrency
public protocol TextRenderer: Animatable {
    /// Draws the layout into the context, whose origin is the text view's.
    func draw(layout: Text.Layout, in context: inout GraphicsContext)
    /// How far the drawing may spill past the text's frame.
    var displayPadding: EdgeInsets { get }
}

extension TextRenderer {
    public var displayPadding: EdgeInsets { EdgeInsets() }
}

package struct TextRendererKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: (any TextRenderer)? = nil
}

extension EnvironmentValues {
    package var _textRenderer: (any TextRenderer)? {
        get { self[TextRendererKey.self] }
        set { self[TextRendererKey.self] = newValue }
    }
}

extension View {
    /// Draws the text views under this view with the renderer.
    nonisolated public func textRenderer<T: TextRenderer>(_ renderer: T) -> some View {
        nonisolated(unsafe) let renderer = renderer
        return environment(\._textRenderer, renderer)
    }
}

extension Text {
    /// A text's lines as laid out for its renderer.
    public struct Layout: RandomAccessCollection, Equatable {
        public typealias Index = Int
        public typealias Element = Line
        package var lines: [Line]
        /// Whether the text was cut short to fit.
        public var isTruncated: Bool
        public var startIndex: Int { 0 }
        public var endIndex: Int { lines.count }
        public subscript(index: Int) -> Line { lines[index] }

        /// A line's or a run's extent: its origin on the baseline, its width, and the font's
        /// ascent and descent above and below it.
        public struct TypographicBounds: Equatable, Sendable {
            public var origin: CGPoint
            public var width: CGFloat
            public var ascent: CGFloat
            public var descent: CGFloat
            public var leading: CGFloat
            /// The rectangle from the ascent to the descent.
            public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
            public init(origin: CGPoint, width: CGFloat, ascent: CGFloat, descent: CGFloat, leading: CGFloat = 0) {
                self.origin = origin
                self.width = width
                self.ascent = ascent
                self.descent = descent
                self.leading = leading
            }

            /// Empty bounds at the origin.
            public init() {
                self.init(origin: .zero, width: 0, ascent: 0, descent: 0)
            }
        }

        /// The index of a character in the text's source, for comparing where things sit in
        /// the layout.
        public struct CharacterIndex: Hashable, Comparable, Strideable, Sendable {
            public typealias Stride = Int
            package var offset: Int
            package init(_ offset: Int) { self.offset = offset }
            public static func < (lhs: CharacterIndex, rhs: CharacterIndex) -> Bool { lhs.offset < rhs.offset }
            public func distance(to other: CharacterIndex) -> Int { other.offset - offset }
            public func advanced(by n: Int) -> CharacterIndex { CharacterIndex(offset + n) }
        }

        /// Options for drawing a line or run (accepted; glyphs draw at their positions).
        public struct DrawingOptions: OptionSet, Sendable {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.rawValue = rawValue }
            public static let disablesSubpixelQuantization = DrawingOptions(rawValue: 1)
        }

        /// One line: its runs in order.
        public struct Line: RandomAccessCollection, Equatable {
            public typealias Index = Int
            public typealias Element = Run
            package var runs: [Run]
            public var typographicBounds: TypographicBounds
            /// The line's baseline origin.
            public var origin: CGPoint { typographicBounds.origin }
            public var startIndex: Int { 0 }
            public var endIndex: Int { runs.count }
            public subscript(index: Int) -> Run { runs[index] }
        }

        /// A run of glyphs in one style: as a collection, a slice for each of its glyphs.
        public struct Run: RandomAccessCollection, Equatable {
            public typealias Index = Int
            public typealias Element = RunSlice
            /// What the run paints, in the coordinates of the text's display list, and the
            /// transform from the text's own space to those coordinates.
            package var commands: [DisplayCommand]
            package var base: CGAffineTransform
            package var attributes: [_AnyTextAttribute]
            public var typographicBounds: TypographicBounds
            /// The source characters the run shows, as offsets into the text.
            package var characterRange: Range<Int> = 0..<0
            public var layoutDirection: LayoutDirection { .leftToRight }
            /// The indices of the characters the run shows, in order.
            public var characterIndices: [CharacterIndex] { characterRange.map(CharacterIndex.init) }
            /// One glyph for each character the run shows (one for a run that shows none, such as an
            /// inline image), so slicing a run picks out its characters.
            public var startIndex: Int { 0 }
            public var endIndex: Int { Swift.max(characterRange.count, 1) }
            public subscript(index: Int) -> RunSlice { RunSlice(run: self, indices: index..<index + 1) }
            /// The run's custom attribute of the type, if its text has one.
            public subscript<T: TextAttribute>(_ type: T.Type) -> T? {
                attributes.last { $0.type == ObjectIdentifier(T.self) }?.value.base as? T
            }
        }

        /// A part of a run: its glyphs at `indices`.
        public struct RunSlice: RandomAccessCollection, Equatable {
            public typealias Index = Int
            public typealias Element = RunSlice
            public typealias Indices = Range<Int>
            public typealias SubSequence = RunSlice
            public let run: Run
            public let indices: Range<Int>
            public init(run: Run, indices: Range<Int>) {
                self.run = run
                self.indices = indices
            }
            public var startIndex: Int { indices.lowerBound }
            public var endIndex: Int { indices.upperBound }
            public subscript(index: Int) -> RunSlice { RunSlice(run: run, indices: index..<index + 1) }
            public subscript(bounds: Range<Int>) -> RunSlice { RunSlice(run: run, indices: bounds) }

            /// The slice's share of the run, as fractions of its glyphs.
            private var fractions: (lower: Double, upper: Double) {
                let count = Swift.max(run.count, 1)
                let lower = Double(Swift.min(Swift.max(indices.lowerBound - run.startIndex, 0), count)) / Double(count)
                let upper = Double(Swift.min(Swift.max(indices.upperBound - run.startIndex, 0), count)) / Double(count)
                return (lower, Swift.max(lower, upper))
            }

            /// The indices of the characters the slice's glyphs show.
            public var characterIndices: [CharacterIndex] {
                let all = run.characterIndices
                let (lower, upper) = fractions
                let from = Int((Double(all.count) * lower).rounded()), to = Int((Double(all.count) * upper).rounded())
                return Array(all[Swift.min(from, all.count)..<Swift.min(Swift.max(from, to), all.count)])
            }

            /// The bounds of the slice's glyphs: its share of the run's width.
            public var typographicBounds: TypographicBounds {
                var bounds = run.typographicBounds
                let (lower, upper) = fractions
                bounds.origin.x += bounds.width * CGFloat(lower)
                bounds.width *= CGFloat(upper - lower)
                return bounds
            }
            public subscript<T: TextAttribute>(_ type: T.Type) -> T? { run[type] }
        }
    }

    /// A preference key that gathers the layouts of the text views in a subtree.
    public struct LayoutKey: PreferenceKey {
        /// One text view's layout and the anchor of its origin.
        public struct AnchoredLayout: Equatable {
            public var layout: Text.Layout
            public var origin: Anchor<CGPoint>
            public init(layout: Text.Layout, origin: Anchor<CGPoint>) {
                self.layout = layout
                self.origin = origin
            }
        }
        public typealias Value = [AnchoredLayout]
        public static var defaultValue: [AnchoredLayout] { [] }
        public static func reduce(value: inout [AnchoredLayout], nextValue: () -> [AnchoredLayout]) {
            value.append(contentsOf: nextValue())
        }
    }
}

extension GraphicsContext {
    /// Draws a run's glyphs, images and decorations as its text would have drawn them.
    @MainActor public func draw(_ run: Text.Layout.Run, options: Text.Layout.DrawingOptions = .init()) {
        _appendRecorded(run.commands, from: run.base, bounds: run.typographicBounds.rect)
    }

    /// Draws only a slice's glyphs: the run clipped to the slice's share of its width (taller than
    /// the run, so ascenders, descenders and decorations stay whole). An empty slice draws nothing.
    @MainActor public func draw(_ slice: Text.Layout.RunSlice, options: Text.Layout.DrawingOptions = .init()) {
        guard !slice.indices.isEmpty else { return }
        if slice.indices.lowerBound <= slice.run.startIndex && slice.indices.upperBound >= slice.run.endIndex {
            draw(slice.run, options: options)
            return
        }
        let bounds = slice.typographicBounds.rect
        guard bounds.width > 0 else { return }
        var clipped = self
        clipped.clip(to: Path(bounds.insetBy(dx: 0, dy: -bounds.height)))
        clipped.draw(slice.run, options: options)
    }

    @MainActor public func draw(_ line: Text.Layout.Line, options: Text.Layout.DrawingOptions = .init()) {
        for run in line { draw(run, options: options) }
    }

    @MainActor public func draw(_ layout: Text.Layout, options: Text.Layout.DrawingOptions = .init()) {
        for line in layout { draw(line, options: options) }
    }
}
