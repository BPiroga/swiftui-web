// Reference file documents and the multi-date picker: a document group over an observable
// document object (edited in place, saved through a snapshot, opened from a file), and a month
// calendar whose days toggle in and out of a set of date components.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebCombine
#if os(Linux)
import WebFoundation   // FileWrapper
#endif

#if !os(WASI)
private final class Sketch: ReferenceFileDocument, @unchecked Sendable {
    static var readableContentTypes: [UTType] { [.plainText] }
    @Published var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func snapshot(contentType: UTType) throws -> String { text }
    func fileWrapper(snapshot: String, configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(snapshot.utf8))
    }
}

private struct Sketchbook: App {
    var body: some Scene {
        DocumentGroup(newDocument: { Sketch(text: "draft") }) { configuration in
            Button(configuration.document.text) { configuration.document.text += "!" }
        }
    }
}

private struct Viewer: App {
    var body: some Scene {
        DocumentGroup(viewing: Sketch.self) { configuration in
            Text(configuration.isEditable ? "editable" : "read only")
        }
    }
}

@MainActor private final class Days { var chosen: Set<DateComponents> = [] }

@Suite @MainActor struct ReferenceDocumentTests {
    private func relayout(_ r: Runtime) {
        for _ in 0..<3 { r.layout(in: CGSize(width: 600, height: 400)) }
    }

    private func element(_ r: Runtime, _ label: String) -> SemanticsNode? { r.semanticsTree().first { $0.label == label } }

    @Test func referenceDocumentsEditInPlaceAndSaveSnapshots() throws {
        let r = Runtime()
        r.installWindows(Sketchbook._windows())
        r.mount(Sketchbook._rootView())
        relayout(r)
        // The main window's editor edits the document object; it redraws as the object changes.
        let button = try #require(element(r, "draft"))
        r.activate(semanticsIdentifier: button.identifier)
        relayout(r)
        let state = try #require(r.frontmostDocument as? _ReferenceDocumentState<Sketch>)
        #expect(state.document?.text == "draft!")
        #expect(element(r, "draft!") != nil)
        // Save writes the snapshot's bytes; Open reads a file into a new window's document.
        var saved: (Data, String)?
        r.documentSaveHandler = { data, name, _, _ in saved = (data, name); return nil }
        #expect(r.saveDocument())
        #expect(saved.map { String(decoding: $0.0, as: UTF8.self) } == "draft!")
        r.documentOpenHandler = { types, completion in #expect(types == [.plainText]); completion(Data("from file".utf8), "notes.txt", nil) }
        #expect(r.openDocument())
        relayout(r)
        #expect((r.frontmostDocument as? _ReferenceDocumentState<Sketch>)?.document?.text == "from file")
        #expect(r.saveDocument() && saved?.1 == "notes.txt")
        // File > New makes another window with a new document.
        #expect(r.newDocument())
        relayout(r)
        #expect(r.openWindows.count >= 2)
    }

    @Test func viewingGroupsMakeNoNewDocuments() {
        let r = Runtime()
        r.installWindows(Viewer._windows())
        r.mount(Viewer._rootView())
        relayout(r)
        #expect(!r.newDocument())
        r.documentOpenHandler = { _, completion in completion(Data("seen".utf8), "seen.txt", nil) }
        #expect(r.openDocument())
        relayout(r)
        #expect((r.frontmostDocument as? _ReferenceDocumentState<Sketch>)?.document?.text == "seen")
        #expect(element(r, "read only") != nil)
    }

    @Test func multiDatePickersToggleDaysWithinTheirBounds() throws {
        let days = Days()
        let binding = Binding(get: { days.chosen }, set: { days.chosen = $0 })
        let march = Date(timeIntervalSince1970: 1_709_251_200)     // March 1, 2024, UTC
        let april = Date(timeIntervalSince1970: 1_711_929_600)     // April 1, 2024, UTC
        let r = Runtime()
        r.mount(MultiDatePicker("Days", selection: binding, in: march..<april)
            .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!))
        relayout(r)
        // The bounds are in the past, so the calendar opens on their last month.
        #expect(element(r, "March 2024") != nil)
        let fifteenth = try #require(element(r, "March 15"))
        r.activate(semanticsIdentifier: fifteenth.identifier)
        relayout(r)
        #expect(days.chosen.count == 1)
        #expect(days.chosen.first.map { [$0.year, $0.month, $0.day] } == [2024, 3, 15])
        let twentieth = try #require(element(r, "March 20"))
        r.activate(semanticsIdentifier: twentieth.identifier)
        relayout(r)
        #expect(days.chosen.count == 2)
        // A chosen day toggles back out.
        r.activate(semanticsIdentifier: try #require(element(r, "March 15")).identifier)
        relayout(r)
        #expect(days.chosen.count == 1 && days.chosen.first?.day == 20)
        // The next month is past the bounds: its days can't be chosen.
        r.activate(semanticsIdentifier: try #require(element(r, "Next Month")).identifier)
        relayout(r)
        #expect(element(r, "April 2024") != nil)
        if let first = element(r, "April 1") { r.activate(semanticsIdentifier: first.identifier) }
        relayout(r)
        #expect(days.chosen.count == 1)
    }
}
#endif
