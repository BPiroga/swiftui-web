/// A control for selecting a value from a bounded linear range of values.
///
/// macOS geometry measured in `Docs/elements/Slider.md`: a 16 pt tall flexible track (5 pt line,
/// 22 × 16 knob whose centre travels 11 pt in from each end, 2 pt ticks along the bottom when
/// stepped), the label in the body font and the value labels in the footnote font, 8 pt apart.
public struct Slider<Label: View, ValueLabel: View>: View {
    package let value: _SliderValue
    package let range: ClosedRange<Double>
    package let step: Double?
    package let label: Label
    package let minimumValueLabel: ValueLabel
    package let maximumValueLabel: ValueLabel
    package let onEditingChanged: _EditingBox
    /// iOS 26: where the filled part of the track starts, and the part of the range a drag can reach.
    package var neutralValue: Double?
    package var enabledBounds: ClosedRange<Double>?
    /// iOS 26: the values the track marks, in place of the step marks.
    package var ticks: [Double]?

    package init(value: _SliderValue, range: ClosedRange<Double>, step: Double?, label: Label,
                 minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, onEditingChanged: @escaping (Bool) -> Void) {
        self.value = value
        self.range = range
        self.step = step
        self.label = label
        self.minimumValueLabel = minimumValueLabel
        self.maximumValueLabel = maximumValueLabel
        self.onEditingChanged = _EditingBox(onEditingChanged)
    }

    @Environment(\.labelsHidden) private var labelsHidden
    @Environment(\._formStyle) private var formStyle
    @Environment(\.platformProfile) private var profile

    public var body: some View {
        let current = value.get()   // read here so observation tracks it
        // A label that is not drawn (iOS outside a form, `labelsHidden`) still names the slider.
        let unlabelled = labelsHidden || (formStyle == nil && profile.isIOS)
        let name = unlabelled ? (label as? Text)?.resolvedString : nil
        let track = HStack(alignment: .center, spacing: PlatformMetrics.controlLabelSpacing) {
            minimumValueLabel.font(.footnote).foregroundStyle(Color.secondary)._pixelAligned()
            _SliderTrack(value: value, current: current, range: range, step: step, onEditingChanged: onEditingChanged, accessibilityName: name,
                         neutralValue: neutralValue, enabledBounds: enabledBounds, ticks: ticks)._pixelAligned()
            maximumValueLabel.font(.footnote).foregroundStyle(Color.secondary)._pixelAligned()
        }
        switch formStyle {
        case nil:
            // iOS shows no label outside a form (ios/slider/basic `labelled` is the bare track).
            HStack(alignment: .center, spacing: PlatformMetrics.controlLabelSpacing) {
                if !labelsHidden && !profile.isIOS { _ControlLabel(label: label)._pixelAligned() }
                track
            }
        case .columns:
            // The form draws the label in the default font on a 23 pt row (Docs/elements/Form.md).
            _FormLabeledRow(label: labelsHidden ? nil : AnyView(_ControlLabel(label: label).font(.system(size: PlatformMetrics.buttonLabelSize))),
                            content: AnyView(track), mode: .sliderColumns)
        case .grouped:
            _FormLabeledRow(label: labelsHidden ? nil : AnyView(_ControlLabel(label: label)), content: AnyView(track), mode: .grouped)
        }
    }
}

/// Holds an `onEditingChanged` callback (a class so the runtime's field reflection ignores it).
package final class _EditingBox {
    package let run: (Bool) -> Void
    package init(_ run: @escaping (Bool) -> Void) { self.run = run }
}

/// Type-erased access to a slider's value as a `Double`.
@MainActor
package final class _SliderValue {
    package let get: () -> Double
    package let set: (Double) -> Void

    package init<V: BinaryFloatingPoint>(_ binding: Binding<V>) {
        get = { Double(binding.wrappedValue) }
        set = { binding.wrappedValue = V($0) }
    }
}

extension Slider where Label == EmptyView, ValueLabel == EmptyView {
    /// Creates a slider to select a value from a given range.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: nil,
                  label: EmptyView(), minimumValueLabel: EmptyView(), maximumValueLabel: EmptyView(), onEditingChanged: onEditingChanged)
    }

    /// Creates a slider to select a value from a given range, subject to a step increment.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: Double(step),
                  label: EmptyView(), minimumValueLabel: EmptyView(), maximumValueLabel: EmptyView(), onEditingChanged: onEditingChanged)
    }
}

extension Slider where ValueLabel == EmptyView {
    /// Creates a slider to select a value from a given range, which displays the provided label.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: nil,
                  label: label(), minimumValueLabel: EmptyView(), maximumValueLabel: EmptyView(), onEditingChanged: onEditingChanged)
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: Double(step),
                  label: label(), minimumValueLabel: EmptyView(), maximumValueLabel: EmptyView(), onEditingChanged: onEditingChanged)
    }
}

extension Slider {
    /// Creates a slider with a label and labels for its minimum and maximum values.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: nil,
                  label: label(), minimumValueLabel: minimumValueLabel(), maximumValueLabel: maximumValueLabel(), onEditingChanged: onEditingChanged)
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: Double(step),
                  label: label(), minimumValueLabel: minimumValueLabel(), maximumValueLabel: maximumValueLabel(), onEditingChanged: onEditingChanged)
    }
}

// The iOS 13 forms, deprecated since for the ones above but still in the SDK, with
// `onEditingChanged` before the labels and the label last (EhPanda's reading settings pass
// `minimumValueLabel:maximumValueLabel:label: EmptyView.init`). Disfavoured, so a call
// both spellings match (a trailing label closure) takes the current one.
extension Slider where ValueLabel == EmptyView {
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: label, onEditingChanged: onEditingChanged)
    }

    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, step: step, label: label, onEditingChanged: onEditingChanged)
    }
}

extension Slider {
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel,
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: label, minimumValueLabel: { minimumValueLabel },
                  maximumValueLabel: { maximumValueLabel }, onEditingChanged: onEditingChanged)
    }

    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel,
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, step: step, label: label, minimumValueLabel: { minimumValueLabel },
                  maximumValueLabel: { maximumValueLabel }, onEditingChanged: onEditingChanged)
    }
}

// iOS 26: a neutral value the fill grows from, bounds a drag stays inside, a current-value
// label (not drawn yet, decision 0021) and ticks, from a builder or one per step.
extension Slider {
    /// Creates a slider that fills from a neutral value and only reaches the enabled bounds.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil,
                                        @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: nil,
                  label: label(), minimumValueLabel: minimumValueLabel(), maximumValueLabel: maximumValueLabel(), onEditingChanged: onEditingChanged)
        _ = currentValueLabel()
        self.neutralValue = neutralValue.map { Double($0) }
        self.enabledBounds = enabledBounds.map { Double($0.lowerBound)...Double($0.upperBound) }
    }

    /// Creates a slider that also marks the ticks the builder lists.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil,
                                        @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        @SliderTickBuilder<V> ticks: () -> some SliderTickContent<V>,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, neutralValue: neutralValue, enabledBounds: enabledBounds, label: label, currentValueLabel: currentValueLabel,
                  minimumValueLabel: minimumValueLabel, maximumValueLabel: maximumValueLabel, onEditingChanged: onEditingChanged)
        self.ticks = _sliderTicks(ticks()).map { Double($0.value) }
    }

    /// Creates a stepped slider that marks the steps `tick` returns a tick for (none by default).
    ///
    /// Apple gives both `step` and `tick` defaults. Here this form takes a `step` and the next
    /// one takes a `tick` with steps of 1, so a call that leaves out both still means the
    /// unstepped slider above and every call Apple accepts matches exactly one form.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil,
                                        @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        tick: (V) -> SliderTick<V>? = { _ in nil },
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: _SliderValue(value), range: Double(bounds.lowerBound)...Double(bounds.upperBound), step: Double(step),
                  label: label(), minimumValueLabel: minimumValueLabel(), maximumValueLabel: maximumValueLabel(), onEditingChanged: onEditingChanged)
        _ = currentValueLabel()
        self.neutralValue = neutralValue.map { Double($0) }
        self.enabledBounds = enabledBounds.map { Double($0.lowerBound)...Double($0.upperBound) }
        var marks: [Double] = []
        let lower = Double(bounds.lowerBound), upper = Double(bounds.upperBound), spacing = Double(step)
        if spacing > 0, upper >= lower {
            let count = Int(((upper - lower) / spacing).rounded(.down))
            if count <= 1000 {
                for index in 0...count {
                    let at = lower + Double(index) * spacing
                    if let mark = tick(V(at)) { marks.append(Double(mark.value)) }
                }
            }
        }
        self.ticks = marks
    }

    /// Creates a slider with steps of 1 that marks the steps `tick` returns a tick for.
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil,
                                        @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        tick: (V) -> SliderTick<V>?,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, step: 1, neutralValue: neutralValue, enabledBounds: enabledBounds, label: label,
                  currentValueLabel: currentValueLabel, minimumValueLabel: minimumValueLabel, maximumValueLabel: maximumValueLabel,
                  tick: tick, onEditingChanged: onEditingChanged)
    }
}

/// The painted, draggable track (`SliderTrackNode`).
public struct _SliderTrack: View {
    package let value: _SliderValue
    package let current: Double
    package let range: ClosedRange<Double>
    package let step: Double?
    package let onEditingChanged: _EditingBox
    /// The slider's name when its label is not drawn.
    package let accessibilityName: String?
    /// Where the filled part starts (the lower bound when nil).
    package let neutralValue: Double?
    /// The part of the range a press, drag or adjustment can reach (the whole range when nil).
    package let enabledBounds: ClosedRange<Double>?
    /// The values to mark on the track, in place of the step marks.
    package let ticks: [Double]?

    package init(value: _SliderValue, current: Double, range: ClosedRange<Double>, step: Double?, onEditingChanged: _EditingBox, accessibilityName: String? = nil,
                 neutralValue: Double? = nil, enabledBounds: ClosedRange<Double>? = nil, ticks: [Double]? = nil) {
        self.accessibilityName = accessibilityName
        self.neutralValue = neutralValue
        self.enabledBounds = enabledBounds
        self.ticks = ticks
        self.value = value
        self.current = current
        self.range = range
        self.step = step
        self.onEditingChanged = onEditingChanged
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<_SliderTrack>) -> TypedNode<_SliderTrack> {
        SliderTrackNode(context)
    }
}

// MARK: - Thumb visibility

package struct SliderThumbVisibilityKey: EnvironmentKey {
    package static let defaultValue: Visibility = .automatic
}

extension EnvironmentValues {
    /// Whether sliders draw their knob (`sliderThumbVisibility`); hidden leaves the track and fill.
    package var _sliderThumbVisibility: Visibility {
        get { self[SliderThumbVisibilityKey.self] }
        set { self[SliderThumbVisibilityKey.self] = newValue }
    }
}

extension View {
    /// Sets the thumb visibility for sliders within this view: hidden draws the track and its
    /// fill with no knob, and the track still takes presses and drags.
    nonisolated public func sliderThumbVisibility(_ visibility: Visibility) -> some View {
        environment(\._sliderThumbVisibility, visibility)
    }
}
