// App date picker styles and window groups that make their content per window: a style's
// makeBody draws the picker from its configuration (label, selection, bounds, components) and
// writes through the selection; a picker inside the style draws with the system style. A
// window group with a default value hands its content that value until a window gets one.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct StepperDateStyle: DatePickerStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Text(configuration.displayedComponents == .date ? "days only" : "days and times")
            Text(configuration.minimumDate == nil ? "open" : "bounded")
            Button("Next day") { configuration.selection = configuration.selection.addingTimeInterval(86_400) }
        }
    }
}

/// A style that wraps the system picker, which must not draw with this style again.
private struct FramedDateStyle: DatePickerStyle {
    func makeBody(configuration: Configuration) -> some View {
        DatePicker(selection: configuration.$selection, displayedComponents: configuration.displayedComponents) { configuration.label }
            .padding(4)
    }
}

@MainActor private final class DateModel { var date = Date(timeIntervalSince1970: 1_700_000_000) }

@Suite @MainActor struct DatePickerStyleTests {
    private func mount<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 200))
        _ = runtime.render(scale: 1)
        return runtime
    }

    @Test func aStylesBodyDrawsTheConfigurationAndWritesTheSelection() throws {
        let model = DateModel()
        let start = model.date
        let binding = Binding(get: { model.date }, set: { model.date = $0 })
        let lower = start.addingTimeInterval(-86_400)
        let runtime = mount(DatePicker("Due", selection: binding, in: lower..., displayedComponents: .date).datePickerStyle(StepperDateStyle()))
        let labels = runtime.semanticsTree().compactMap(\.label)
        #expect(labels.contains("Due") && labels.contains("days only") && labels.contains("bounded"), "\(labels)")
        let next = try #require(runtime.semanticsTree().first { $0.label == "Next day" })
        runtime.activate(semanticsIdentifier: next.identifier)
        #expect(model.date == start.addingTimeInterval(86_400))
        // Without a body of its own, a system style still draws the field.
        let system = mount(DatePicker("Due", selection: binding).datePickerStyle(.field))
        #expect(!system.semanticsTree().contains { $0.label == "Next day" })
    }

    @Test func aPickerInsideAStyleDrawsWithTheSystemStyle() {
        let runtime = mount(DatePicker("Start", selection: .constant(Date(timeIntervalSince1970: 0))).datePickerStyle(FramedDateStyle()))
        #expect(runtime.semanticsTree().contains { $0.label == "Start" })
    }

    @Test func windowGroupsMakeContentAndFallBackToTheirDefaultValue() {
        let made = WindowGroup(makeContent: { Text("Fresh") })
        #expect(WindowGroup<Text>._windows(of: made).first?.kind == .windowGroup)
        let valued = WindowGroup("Note", id: "note", for: Int.self) { value in Text(verbatim: "Note \(value.wrappedValue)") } defaultValue: { 7 }
        let descriptor = WindowGroup<Text>._windows(of: valued)[0]
        #expect(descriptor.id == "note" && descriptor.title == "Note" && descriptor.valueType.map(ObjectIdentifier.init) == ObjectIdentifier(Int.self))
        let box = _WindowValueBox(nil)
        let opened = mount(descriptor.make(box))
        #expect(opened.semanticsTree().contains { $0.label == "Note 7" })
        box.value = 3
        let reopened = mount(descriptor.make(box))
        #expect(reopened.semanticsTree().contains { $0.label == "Note 3" })
    }

    @Test func aWindowsDefaultValueIsMadeOncePerWindow() {
        final class Counter { var made = 0 }
        let counter = Counter()
        let group = WindowGroup(for: Int.self) { value in
            Text(verbatim: "First \(value.wrappedValue) second \(value.wrappedValue)")
        } defaultValue: { counter.made += 1; return counter.made }
        let descriptor = WindowGroup<Text>._windows(of: group)[0]
        let first = _WindowValueBox(nil)
        #expect(mount(descriptor.make(first)).semanticsTree().contains { $0.label == "First 1 second 1" })
        #expect(counter.made == 1 && first.value as? Int == 1)
        let second = _WindowValueBox(nil)
        #expect(mount(descriptor.make(second)).semanticsTree().contains { $0.label == "First 2 second 2" })
        #expect(counter.made == 2)
        #expect(mount(descriptor.make(first)).semanticsTree().contains { $0.label == "First 1 second 1" })
        #expect(counter.made == 2)
    }
}
#endif
