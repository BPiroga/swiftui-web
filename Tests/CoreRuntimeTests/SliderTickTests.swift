// iOS 26 slider ticks, neutral values and enabled bounds: the tick values and builders, and a
// mounted slider that marks its ticks, fills from the neutral value and stays inside its bounds.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct SliderTickValueTests {
    @Test func ticksCompareAndIdentifyByValue() {
        #expect(SliderTick(0.25) < SliderTick(0.5))
        #expect(SliderTick(0.5) == SliderTick(0.5, label: { Text("Half") }))
        #expect(SliderTick(0.5).id == SliderTick(0.5, "Half").id)
        #expect(SliderTick(0.5).id != SliderTick(0.75).id)
        #expect(SliderTick(0.5).body.map(\.value) == [0.5])
    }

    @Test func builderCollectsTicksInOrder() {
        func build<C: SliderTickContent>(@SliderTickBuilder<Double> _ content: () -> C) -> [Double] where C.Value == Double {
            content().body.compactMap { ($0 as? SliderTick<Double>)?.value }
        }
        #expect(build { }.isEmpty)
        #expect(build { SliderTick(0.0) } == [0])
        #expect(build { SliderTick(0.0); SliderTick(0.5); SliderTick(1.0) } == [0, 0.5, 1])
        for wide in [true, false] {
            #expect(build { SliderTick(0.0); if wide { SliderTick(2.0) } else { SliderTick(1.0) } } == (wide ? [0, 2] : [0, 1]))
            #expect(build { if wide { SliderTick(3.0) }; SliderTick(4.0) } == (wide ? [3, 4] : [4]))
        }
        #expect(build { SliderTickContentForEach([1.0, 2.0, 3.0], id: \.self) { SliderTick($0) } } == [1, 2, 3])
        #expect(build { SliderTickContentForEach([_Mark(at: 5), _Mark(at: 6)]) { SliderTick($0.at) } } == [5, 6])
    }

    @Test func slidersKeepTheirTicksNeutralValueAndBounds() {
        let ticked = Slider(value: .constant(0.5), in: 0...1, neutralValue: 0.5, enabledBounds: 0.2...0.8,
                            label: { EmptyView() }, currentValueLabel: { EmptyView() },
                            minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() },
                            ticks: { SliderTick(0.0); SliderTick(1.0) })
        #expect(ticked.ticks == [0, 1])
        #expect(ticked.neutralValue == 0.5)
        #expect(ticked.enabledBounds == 0.2...0.8)
        // The stepped form asks for a tick at each step and keeps the ones it gets.
        let stepped = Slider(value: .constant(20.0), in: 0...100, step: 10, neutralValue: nil, enabledBounds: nil,
                             label: { EmptyView() }, currentValueLabel: { EmptyView() },
                             minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() },
                             tick: { $0.truncatingRemainder(dividingBy: 50) == 0 ? SliderTick($0) : nil })
        #expect(stepped.ticks == [0, 50, 100])
        #expect(stepped.step == 10)
        #expect(stepped.neutralValue == nil)
        // Apple's tick closure defaults to none (#771), and leaving out the step means steps of 1.
        let untickedSteps = Slider(value: .constant(4.0), in: 0...10, step: 1, enabledBounds: 2...8,
                                   label: { Text("Level") }, currentValueLabel: { Text("4") },
                                   minimumValueLabel: { Text("0") }, maximumValueLabel: { Text("10") })
        #expect(untickedSteps.ticks == [])
        #expect(untickedSteps.step == 1)
        #expect(untickedSteps.enabledBounds == 2...8)
        let unitSteps = Slider(value: .constant(1.0), in: 0...4,
                               label: { EmptyView() }, currentValueLabel: { EmptyView() },
                               minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() },
                               tick: { $0 == 2 ? SliderTick($0) : nil })
        #expect(unitSteps.ticks == [2])
        #expect(unitSteps.step == 1)
        // Leaving out both still means the unstepped slider.
        let plain = Slider(value: .constant(0.5), in: 0...1,
                           label: { EmptyView() }, currentValueLabel: { EmptyView() },
                           minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() })
        #expect(plain.step == nil)
    }
}

private struct _Mark: Identifiable { let at: Double; var id: Double { at } }

#if !os(WASI)
@Suite @MainActor struct SliderTickRuntimeTests {
    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }
    private func fmt(_ v: CGFloat) -> String { v == v.rounded() ? "\(Int(v))" : "\(v)" }

    private func mount(_ box: _SliderBox) -> Runtime {
        let runtime = Runtime()
        runtime.mount(Slider(value: Binding(get: { box.value }, set: { box.value = $0 }), in: 0...100, neutralValue: 50, enabledBounds: 20...80,
                             label: { EmptyView() }, currentValueLabel: { EmptyView() },
                             minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() },
                             ticks: { SliderTick(0.0); SliderTick(50.0); SliderTick(100.0) })
            .labelsHidden().frame(width: 222)._probe("slider"))
        runtime.layout(in: CGSize(width: 320, height: 100))
        return runtime
    }

    @Test func pressesStayInsideTheEnabledBounds() {
        let box = _SliderBox(50)
        let r = mount(box)
        let slider = r.probeFrames["slider"]!
        #expect(slider.size == CGSize(width: 222, height: 16))
        // Knob travel is 11 in from each end: the far ends would be 0 and 100.
        r.pointerDown(at: CGPoint(x: slider.maxX - 2, y: slider.midY))
        #expect(box.value == 80)
        r.pointerMoved(to: CGPoint(x: slider.minX + 2, y: slider.midY))
        #expect(box.value == 20)
        r.pointerMoved(to: CGPoint(x: slider.minX + 11 + 100, y: slider.midY))
        #expect(box.value == 50)
        r.pointerUp(at: CGPoint(x: slider.minX + 11 + 100, y: slider.midY))
    }

    @Test func fillGrowsFromTheNeutralValueAndTicksAreMarked() {
        let box = _SliderBox(75)
        let r = mount(box)
        let slider = r.probeFrames["slider"]!
        let painted = commands(r)
        // Track, the fill, three ticks and the knob.
        #expect(painted.filter { $0.hasPrefix("fillRRect") }.count == 2 + 3 + 1, "\(painted)")
        // The fill runs from the neutral value's point (50 → 111 in) to the knob (75 → 161 in).
        #expect(painted.contains { $0.hasPrefix("fillRRect(\(fmt(slider.minX + 111)), ") && $0.contains(", 50, ") }, "\(painted.filter { $0.hasPrefix("fillRRect") })")
        // Below the neutral value the fill runs back from it to the knob.
        box.value = 25
        r.setNeedsDisplay()
        let lower = commands(r)
        #expect(lower.contains { $0.hasPrefix("fillRRect(\(fmt(slider.minX + 61)), ") && $0.contains(", 50, ") }, "\(lower.filter { $0.hasPrefix("fillRRect") })")
    }
}

private final class _SliderBox: @unchecked Sendable { var value: Double; init(_ value: Double) { self.value = value } }
#endif
