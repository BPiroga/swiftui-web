// fileExporter for collections of documents and transferable items, the contentTypes document
// form with cancellation, FileDocument's configuration aliases, and viewAligned with both a limit
// and an anchor.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Observable
private final class ExportModel {
    var exporting = false
    var exported: [URL] = []
    var cancellations = 0
    var failures = 0
}

private struct Memo: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = "" }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

private struct DocumentsExporter: View {
    let model: ExportModel
    let memos: [Memo]
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .fileExporter(isPresented: Binding(get: { model.exporting }, set: { model.exporting = $0 }),
                          documents: memos, contentTypes: [.plainText],
                          onCompletion: { result in
                              if case .success(let urls) = result { model.exported += urls } else { model.failures += 1 }
                          }, onCancellation: { model.cancellations += 1 })
    }
}

private struct SingleTypeDocumentsExporter: View {
    let model: ExportModel
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .fileExporter(isPresented: Binding(get: { model.exporting }, set: { model.exporting = $0 }),
                          documents: [Memo(text: "one")], contentType: .plainText) { result in
                if case .success(let urls) = result { model.exported += urls } else { model.failures += 1 }
            }
    }
}

private struct OptionalDocumentExporter: View {
    let model: ExportModel
    let memo: Memo?
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .fileExporter(isPresented: Binding(get: { model.exporting }, set: { model.exporting = $0 }),
                          document: memo, contentTypes: [.png, .plainText], defaultFilename: "Memo",
                          onCompletion: { result in
                              if case .success(let url) = result { model.exported.append(url) } else { model.failures += 1 }
                          }, onCancellation: { model.cancellations += 1 })
    }
}

private struct ItemsExporter: View {
    let model: ExportModel
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .fileExporter(isPresented: Binding(get: { model.exporting }, set: { model.exporting = $0 }),
                          items: ["first", "second"], contentTypes: [.plainText],
                          onCompletion: { result in
                              if case .success(let urls) = result { model.exported += urls } else { model.failures += 1 }
                          })
    }
}

@Suite @MainActor struct FileExporterCollectionsTests {
    private func run(_ runtime: Runtime) {
        for _ in 0..<3 { runtime.layout(in: CGSize(width: 100, height: 100)) }
    }

    private func saving(_ saved: @escaping ([(Data, String, UTType)]) -> Void) -> Runtime {
        let runtime = Runtime()
        var all: [(Data, String, UTType)] = []
        runtime.documentSaveHandler = { data, name, type, _ in
            all.append((data, name, type)); saved(all)
            return URL(fileURLWithPath: "/saved/\(all.count)-" + name)
        }
        return runtime
    }

    @Test func documentsAreSavedOneAfterAnother() {
        let model = ExportModel()
        var saved: [(Data, String, UTType)] = []
        let runtime = saving { saved = $0 }
        runtime.mount(DocumentsExporter(model: model, memos: [Memo(text: "one"), Memo(text: "two")]))
        run(runtime)
        #expect(saved.isEmpty)
        model.exporting = true
        run(runtime)
        #expect(!model.exporting)
        #expect(saved.map(\.0) == [Data("one".utf8), Data("two".utf8)] && saved.allSatisfy { $0.2 == .plainText })
        #expect(saved.map(\.1) == ["Untitled.txt", "Untitled.txt"])
        #expect(model.exported == [URL(fileURLWithPath: "/saved/1-Untitled.txt"), URL(fileURLWithPath: "/saved/2-Untitled.txt")])
        #expect(model.cancellations == 0)
    }

    @Test func emptyCollectionCancels() {
        let model = ExportModel()
        var saved: [(Data, String, UTType)] = []
        let runtime = saving { saved = $0 }
        runtime.mount(DocumentsExporter(model: model, memos: []))
        run(runtime)
        model.exporting = true
        run(runtime)
        #expect(saved.isEmpty && model.exported.isEmpty && model.cancellations == 1)
    }

    @Test func singleContentTypeForm() {
        let model = ExportModel()
        var saved: [(Data, String, UTType)] = []
        let runtime = saving { saved = $0 }
        runtime.mount(SingleTypeDocumentsExporter(model: model))
        run(runtime)
        model.exporting = true
        run(runtime)
        #expect(saved.count == 1 && saved[0].0 == Data("one".utf8))
        #expect(model.exported.count == 1)
    }

    @Test func documentUsesTheFirstWritableRequestedType() {
        let model = ExportModel()
        var saved: [(Data, String, UTType)] = []
        let runtime = saving { saved = $0 }
        runtime.mount(OptionalDocumentExporter(model: model, memo: Memo(text: "hello")))
        run(runtime)
        model.exporting = true
        run(runtime)
        // PNG isn't writable by a plain-text memo, so the text type is used.
        #expect(saved.count == 1 && saved[0].2 == .plainText && saved[0].1 == "Memo.txt")
        #expect(model.exported.count == 1)

        let none = ExportModel()
        let other = saving { _ in }
        other.mount(OptionalDocumentExporter(model: none, memo: nil))
        run(other)
        none.exporting = true
        run(other)
        #expect(none.cancellations == 1 && none.exported.isEmpty)
    }

    @Test func itemsAreExportedEach() {
        let model = ExportModel()
        var saved: [(Data, String, UTType)] = []
        let runtime = saving { saved = $0 }
        runtime.mount(ItemsExporter(model: model))
        run(runtime)
        model.exporting = true
        run(runtime)
        #expect(saved.map(\.0) == [Data("first".utf8), Data("second".utf8)])
        #expect(model.exported.count == 2 && model.failures == 0)
    }
}
#endif

@Suite struct ViewAlignedLimitAndAnchorTests {
    @Test func limitAndAnchorTogether() {
        let behavior: ViewAlignedScrollTargetBehavior = .viewAligned(limitBehavior: .alwaysByOne, anchor: .center)
        #expect(behavior.limitBehavior == .alwaysByOne)
        #expect(behavior.anchor == .center)
    }
}
