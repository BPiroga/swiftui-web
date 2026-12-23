// The z axis (charts/z-axis): a 2D chart accepts the 3D charts' z-axis modifiers and draws as
// it does without them.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartZAxisTests {
    private func commands(_ view: some View) -> Int {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view.frame(width: 200, height: 150))
        runtime.layout(in: CGSize(width: 200, height: 150))
        return runtime.render(scale: 1).commands.count
    }

    @Test func zAxisModifiersChangeNothingOnAFlatChart() {
        func chart() -> some View { Chart { BarMark(x: .value("Day", "Mon"), y: .value("Steps", 4)) } }
        let plain = commands(chart())
        let styled = commands(chart()
            .chartZAxis(.hidden)
            .chartZAxis { AxisMarks() }
            .chartZAxisLabel("Depth")
            .chartZScale(domain: 0...10)
            .chartZScale(domain: 0...10, range: .plotDimension(padding: 4))
            .chartZScale(range: .plotDimension(padding: 4))
            .chartZSelection(value: Binding<Double?>.constant(nil))
            .chartZSelection(range: Binding<ClosedRange<Double>?>.constant(nil)))
        #expect(plain == styled)
    }
}
#endif
