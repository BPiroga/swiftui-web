// CoreTransferable on its own: a model type declares how it leaves the app and comes back, and
// code outside a drag (a share sheet's export, a file import) reads those representations.
import Testing
import CoreTransferable
import WebFoundation

struct TransferNote: Codable, Equatable, Transferable {
    var title: String
    var body: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
            .visibility(.ownProcess)
        DataRepresentation(exportedContentType: .utf8PlainText) { note in Data("\(note.title)\n\(note.body)".utf8) }
            .suggestedFileName { note in "\(note.title).txt" }
        ProxyRepresentation(importing: { (text: String) in TransferNote(title: "Pasted", body: text) })
    }
}

struct TransferLink: Transferable {
    var url: URL?
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (link: TransferLink) in link.url?.absoluteString ?? "" }
            .exportingCondition { $0.url != nil }
    }
}

@Suite struct CoreTransferableTests {
    let note = TransferNote(title: "Groceries", body: "eggs")

    @Test func contentTypesFollowRepresentationsAndVisibility() {
        let all = note.exportedContentTypes()
        let mine = note.exportedContentTypes(.ownProcess)
        let imported = TransferNote.importedContentTypes()
        #expect(all == [.utf8PlainText])
        #expect(mine == [.json, .utf8PlainText])
        #expect(TransferNote.exportedContentTypes(visibility: .ownProcess) == mine)
        // The JSON importer, then the String proxy's own (UTF-8 text).
        #expect(imported == [.json, .utf8PlainText])
        #expect(TransferLink.importedContentTypes().isEmpty)
        #expect(Never.importedContentTypes().isEmpty)
    }

    @Test func exportsAndImportsOutsideADrag() async throws {
        let text = try await note.exported(as: .utf8PlainText)
        let json = try await note.exported(as: .json)
        let back = try await TransferNote(importing: json, contentType: .json)
        let pasted = try await TransferNote(importing: Data("milk".utf8), contentType: .plainText)
        #expect(String(decoding: text, as: UTF8.self) == "Groceries\neggs")
        #expect(back == note)
        #expect(pasted == TransferNote(title: "Pasted", body: "milk"))
        await #expect(throws: (any Error).self) { _ = try await note.exported(as: .png) }
    }

    @Test func suggestedNameAndExportingCondition() async throws {
        let none = TransferLink(url: nil)
        let some = TransferLink(url: URL(string: "https://example.com/a"))
        let exported = try await some.exported(as: .utf8PlainText)
        #expect(note.suggestedFilename == "Groceries.txt")
        #expect(String(decoding: exported, as: UTF8.self) == "https://example.com/a")
        await #expect(throws: (any Error).self) { _ = try await none.exported(as: .utf8PlainText) }
        // The type still offers text; a link without a URL doesn't.
        #expect(TransferLink.exportedContentTypes().contains(.utf8PlainText))
        #expect(some.exportedContentTypes().contains(.utf8PlainText))
        #expect(none.exportedContentTypes().isEmpty)
    }

    @Test func standardTypes() async throws {
        let attributed = try await AttributedString(importing: Data("Hello".utf8), contentType: .utf8PlainText)
        let data = try await attributed.exported(as: .utf8PlainText)
        #expect(String(attributed.characters) == "Hello")
        #expect(String(decoding: data, as: UTF8.self) == "Hello")
        #expect(TransferRepresentationVisibility.all != .ownProcess)
    }
}
