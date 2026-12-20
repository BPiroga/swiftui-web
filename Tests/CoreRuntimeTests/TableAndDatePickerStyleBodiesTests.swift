// TableStyle is a protocol: an app's style draws its body around the standard table (the
// configuration's content), and the system styles keep their looks. The system date picker
// styles' makeBody draws the standard picker in that style, so an app's style can wrap one.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct Row: Identifiable, Sendable { let id: Int; let name: String }

private struct CaptionedTable: TableStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Text("Fruit")._probe("caption")
            BorderedTableStyle().makeBody(configuration: configuration)._probe("table-body")
        }
    }
}

private struct WrappedGraphical: DatePickerStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Text("When")._probe("date-title")
            GraphicalDatePickerStyle().makeBody(configuration: configuration)._probe("date-body")
        }
    }
}

@MainActor private final class AppearanceLog { var appearance: _TableAppearance?; var custom = false }

private struct AppearanceProbe: View {
    let log: AppearanceLog
    @Environment(\._tableStyle) private var appearance
    @Environment(\._customTableStyle) private var custom
    var body: some View {
        log.appearance = appearance
        log.custom = custom != nil
        return Color.clear
    }
}

@Suite @MainActor struct TableAndDatePickerStyleBodiesTests {
    fileprivate static let rows = [Row(id: 1, name: "Apple"), Row(id: 2, name: "Banana")]

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 400))
        return runtime
    }

    @Test func customTableStyleWrapsTheStandardTable() {
        let r = runtime(Table(Self.rows) {
            TableColumn("Name") { Text($0.name)._probe("cell\($0.id)") }
        }.tableStyle(CaptionedTable()))
        #expect(r.probeFrames["caption"] != nil)
        #expect(r.probeFrames["table-body"] != nil)
        #expect(r.probeFrames["cell1"] != nil && r.probeFrames["cell2"] != nil)
    }

    @Test func systemTableStylesSetTheirLook() {
        let bordered = AppearanceLog()
        _ = runtime(AppearanceProbe(log: bordered).tableStyle(.bordered(alternatesRowBackgrounds: false)))
        #expect(bordered.appearance == _TableAppearance.bordered(alternatesRowBackgrounds: false) && !bordered.custom)

        let automatic = AppearanceLog()
        _ = runtime(AppearanceProbe(log: automatic).tableStyle(.automatic))
        #expect(automatic.appearance == _TableAppearance.automatic && !automatic.custom)

        let custom = AppearanceLog()
        _ = runtime(AppearanceProbe(log: custom).tableStyle(CaptionedTable()))
        #expect(custom.custom)
    }

    @Test func systemDatePickerBodyDrawsThePicker() {
        let r = runtime(DatePicker(selection: .constant(Date(timeIntervalSince1970: 0)), displayedComponents: .date) {
            Text("Day")
        }.datePickerStyle(WrappedGraphical()))
        #expect(r.probeFrames["date-title"] != nil)
        let body = r.probeFrames["date-body"]
        #expect(body != nil && body!.height > 0)
    }
}
#endif
