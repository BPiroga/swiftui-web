// CoreTransferable: how a value goes out of the app and comes back in, by drag and drop, copy and
// paste, a share sheet or a file export. `Transferable` types declare their representations
// (another transferable value, JSON, bytes or a file, each under a content type), and the
// system's surfaces pick the first one both sides read. SwiftUI re-exports this module, so an
// app that only imports SwiftUI sees it as before; a model file can import it on its own, as
// IceCubes' does.
// Apple's frameworks re-export Foundation: a file importing only this module names Data. Only on
// wasm, where WebFoundation is the substrate's own: on Apple platforms it is Foundation itself,
// whose `ObservableObject` (Combine's) would sit beside WebCombine's in every file of
// SwiftUIWebCore, which re-exports this module.
#if os(WASI)
@_exported import WebFoundation
#else
import WebFoundation
#endif
// UTType, which Apple's module takes from UniformTypeIdentifiers.
@_exported import struct WebGraphics.UTType
import WebGraphics
import WebCombine               // TopLevelEncoder, for CodableRepresentation's custom coders

// MARK: - Transferable

/// A type that can be dragged, dropped, copied and pasted.
public protocol Transferable {
    /// As in SwiftUI, not constrained to represent `Self`: a conformance may declare its
    /// representation as a plain `some TransferRepresentation`, which the builder makes one of
    /// `Self` (`_representationExporters` recovers that).
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}

extension Transferable {
    /// The exporters of `transferRepresentation`, which the builder makes exporters of `Self`
    /// (a representation of another item exports nothing for this type).
    package static var _representationExporters: [_TransferExporter<Self>] {
        let exporters = transferRepresentation._exporters
        return exporters as? [_TransferExporter<Self>] ?? []
    }
}

/// How a transferable value is exported to, and imported from, other forms.
public protocol TransferRepresentation<Item> {
    associatedtype Item
    var _exporters: [_TransferExporter<Item>] { get }
}

/// One way of exporting an item: as a value of another type (proxies), or as data.
public struct _TransferExporter<Item> {
    package let contentType: UTType?
    package let exportedType: Any.Type
    package let export: (Item) -> Any?
    package let importer: ((Any) -> Item?)?
    /// An export that waits (a `DataRepresentation` with an `async` closure), where `export`
    /// has nothing at once.
    package var asyncExport: ((Item) async -> Any?)? = nil
    /// The name a receiver should give a file it saves the item to (`suggestedFileName`).
    package var suggestedFileName: ((Item) -> String?)? = nil
    /// Who may receive this export (`visibility`).
    package var visibility: TransferRepresentationVisibility = .all
    /// False for a representation that only imports (its `export` always answers nil).
    package var canExport = true
    /// Whether this item passes the representation's `exportingCondition` (true without one).
    package var isExportable: (Item) -> Bool = { _ in true }

    package init(contentType: UTType?, exportedType: Any.Type, export: @escaping (Item) -> Any?,
                 importer: ((Any) -> Item?)?, asyncExport: ((Item) async -> Any?)? = nil) {
        self.contentType = contentType
        self.exportedType = exportedType
        self.export = export
        self.importer = importer
        self.asyncExport = asyncExport
    }
}

/// Exports the item as another transferable value (and imports it back).
public struct ProxyRepresentation<Item, ProxyRepresentation: Transferable>: TransferRepresentation {
    package let exporting: ((Item) -> ProxyRepresentation)?
    package let importing: ((ProxyRepresentation) -> Item)?

    public init(exporting: @escaping (Item) -> ProxyRepresentation) {
        self.exporting = exporting
        self.importing = nil
    }

    public init(exporting: @escaping (Item) -> ProxyRepresentation, importing: @escaping (ProxyRepresentation) -> Item) {
        self.exporting = exporting
        self.importing = importing
    }

    /// Imports the item from the proxy and exports nothing. Disfavored so a bare trailing closure
    /// (`ProxyRepresentation { $0.url }`) still reads as the export it almost always is.
    @_disfavoredOverload
    public init(importing: @escaping (ProxyRepresentation) -> Item) {
        self.exporting = nil
        self.importing = importing
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, importing = importing
        var exporter = _TransferExporter(contentType: nil, exportedType: ProxyRepresentation.self,
                                         export: { item in exporting.map { $0(item) } },
                                         importer: importing.map { imp in { ($0 as? ProxyRepresentation).map(imp) } })
        exporter.canExport = exporting != nil
        return [exporter]
    }
}

/// Exports the item as JSON (`_TransferJSONEncoder`, the coder of `TransferJSON.swift`).
public struct CodableRepresentation<Item: Codable>: TransferRepresentation {
    package let contentType: UTType
    private let encode: (Item) -> Data?
    private let decode: (Data) -> Item?
    public init(for itemType: Item.Type = Item.self, contentType: UTType = .json) {
        self.contentType = contentType
        encode = { try? _TransferJSONEncoder().encode($0) }
        decode = { try? _TransferJSONDecoder().decode(Item.self, from: $0) }
    }
    /// Exports the item with the app's own coders (a pretty-printing `JSONEncoder`, RevenueCat's
    /// debug screen).
    public init<E: TopLevelEncoder, D: TopLevelDecoder>(for itemType: Item.Type = Item.self, contentType: UTType = .json,
                                                        encoder: E, decoder: D)
        where E.Output == Data, D.Input == Data {
        self.contentType = contentType
        encode = { try? encoder.encode($0) }
        decode = { try? decoder.decode(Item.self, from: $0) }
    }
    public var _exporters: [_TransferExporter<Item>] {
        let encode = encode, decode = decode
        return [_TransferExporter(contentType: contentType, exportedType: Data.self,
                                  export: { encode($0) },
                                  importer: { ($0 as? Data).flatMap(decode) })]
    }
}

/// Exports the item as data through closures. An `async` exporter (Apple's closures are all
/// `async`; a synchronous one is what a drag, a copy or a share link can hand on at once) runs
/// only where the export can wait: `_TransferExporter.asyncExport`. The rest skip it.
public struct DataRepresentation<Item>: TransferRepresentation {
    package let contentType: UTType
    package let exporting: ((Item) throws -> Data)?
    package let asyncExporting: (@Sendable (Item) async throws -> Data)?
    package let importing: ((Data) throws -> Item)?

    public init(contentType: UTType, exporting: @escaping (Item) throws -> Data, importing: @escaping (Data) throws -> Item) {
        self.contentType = contentType
        self.exporting = exporting
        asyncExporting = nil
        self.importing = importing
    }

    public init(exportedContentType: UTType, exporting: @escaping (Item) throws -> Data) {
        self.contentType = exportedContentType
        self.exporting = exporting
        asyncExporting = nil
        self.importing = nil
    }

    /// An exporter that waits (fetching the bytes first, as IceCubes' image transferable does).
    @_disfavoredOverload
    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) {
        self.contentType = exportedContentType
        self.exporting = nil
        asyncExporting = exporting
        self.importing = nil
    }

    /// Imports the item from data and exports nothing.
    public init(importedContentType: UTType, importing: @escaping (Data) throws -> Item) {
        self.contentType = importedContentType
        exporting = nil
        asyncExporting = nil
        self.importing = importing
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, asyncExporting = asyncExporting, importing = importing
        var exporter = _TransferExporter(contentType: contentType, exportedType: Data.self,
                                         export: { item in exporting.flatMap { try? $0(item) } },
                                         importer: importing.map { imp in { ($0 as? Data).flatMap { try? imp($0) } } },
                                         asyncExport: asyncExporting.map { exp in { item -> Any? in try? await exp(item) } })
        exporter.canExport = exporting != nil || asyncExporting != nil
        return [exporter]
    }
}

/// A file sent by a `FileRepresentation` export.
public struct SentTransferredFile: Sendable {
    public let file: URL
    public let allowAccessingOriginalFile: Bool
    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) {
        self.file = file
        self.allowAccessingOriginalFile = allowAccessingOriginalFile
    }
}

/// A file received by a `FileRepresentation` import: a copy the app may read (`Data(contentsOf:)`;
/// on wasm a `memory:` URL, there being no file system).
public struct ReceivedTransferredFile: Sendable {
    public let file: URL
    public let isOriginalFile: Bool
    public init(_ file: URL, isOriginalFile: Bool = false) {
        self.file = file
        self.isOriginalFile = isOriginalFile
    }
}

/// Exports the item as a file and imports it from one. The closures are synchronous here (Apple's
/// are `async`): a drag's payload must be ready when the host hands it to the system.
public struct FileRepresentation<Item>: TransferRepresentation {
    package let contentType: UTType
    package let exporting: ((Item) throws -> SentTransferredFile)?
    package let importing: ((ReceivedTransferredFile) throws -> Item)?
    /// Whether the file is sent as its own bytes (the browser's `DownloadURL`, a pasteboard
    /// file promise) or by its URL alone.
    package let shouldAllowToOpenInPlace: Bool

    public init(contentType: UTType, shouldAllowToOpenInPlace: Bool = false,
                exporting: @escaping (Item) throws -> SentTransferredFile, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        self.contentType = contentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        self.exporting = exporting
        self.importing = importing
    }

    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping (Item) throws -> SentTransferredFile) {
        contentType = exportedContentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        self.exporting = exporting
        importing = nil
    }

    public init(importedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        contentType = importedContentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        exporting = nil
        self.importing = importing
    }

    /// The iOS 18 spelling: whether the receiver should try to open the original file in place.
    public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool,
                exporting: @escaping (Item) throws -> SentTransferredFile, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        self.init(contentType: contentType, shouldAllowToOpenInPlace: shouldAttemptToOpenInPlace, exporting: exporting, importing: importing)
    }

    public init(exportedContentType: UTType, shouldAttemptToOpenInPlace: Bool, exporting: @escaping (Item) throws -> SentTransferredFile) {
        self.init(exportedContentType: exportedContentType, shouldAllowToOpenInPlace: shouldAttemptToOpenInPlace, exporting: exporting)
    }

    public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        self.init(importedContentType: importedContentType, shouldAllowToOpenInPlace: shouldAttemptToOpenInPlace, importing: importing)
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, importing = importing
        var exporter = _TransferExporter(contentType: contentType, exportedType: SentTransferredFile.self,
                                         export: exporting.map { exp in { try? exp($0) } } ?? { _ in nil },
                                         importer: importing.map { imp in { ($0 as? ReceivedTransferredFile).flatMap { try? imp($0) } } })
        exporter.canExport = exporting != nil
        return [exporter]
    }
}

/// Several representations, tried in order.
public struct _TransferRepresentationGroup<Item>: TransferRepresentation {
    public let _exporters: [_TransferExporter<Item>]
}

@resultBuilder
public enum TransferRepresentationBuilder<Item> {
    public static func buildExpression<R: TransferRepresentation>(_ expression: R) -> _TransferRepresentationGroup<Item> where R.Item == Item {
        _TransferRepresentationGroup(_exporters: expression._exporters)
    }
    public static func buildBlock(_ components: _TransferRepresentationGroup<Item>...) -> _TransferRepresentationGroup<Item> {
        _TransferRepresentationGroup(_exporters: components.flatMap(\._exporters))
    }
    public static func buildOptional(_ component: _TransferRepresentationGroup<Item>?) -> _TransferRepresentationGroup<Item> {
        component ?? _TransferRepresentationGroup(_exporters: [])
    }
    public static func buildEither(first component: _TransferRepresentationGroup<Item>) -> _TransferRepresentationGroup<Item> { component }
    public static func buildEither(second component: _TransferRepresentationGroup<Item>) -> _TransferRepresentationGroup<Item> { component }
}

extension String: Transferable {
    public static var transferRepresentation: some TransferRepresentation<String> {
        DataRepresentation(contentType: .utf8PlainText, exporting: { Data($0.utf8) }, importing: { String(decoding: $0, as: UTF8.self) })
    }
}

extension Data: Transferable {
    public static var transferRepresentation: some TransferRepresentation<Data> {
        DataRepresentation(contentType: .data, exporting: { $0 }, importing: { $0 })
    }
}

extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation<URL> {
        DataRepresentation(contentType: .url, exporting: { Data($0.absoluteString.utf8) },
                           importing: { URL(string: String(decoding: $0, as: UTF8.self)) ?? URL(string: "about:blank")! })
    }
}


extension Never: Transferable {
    public static var transferRepresentation: _TransferRepresentationGroup<Never> {
        return _TransferRepresentationGroup(_exporters: [])
    }
}

extension AttributedString: Transferable {
    /// The characters as plain text, both ways (attributes stay in the app, as they do when
    /// Apple's crosses to a receiver that reads only text).
    public static var transferRepresentation: some TransferRepresentation<AttributedString> {
        DataRepresentation(contentType: .utf8PlainText, exporting: { Data(String($0.characters).utf8) },
                           importing: { AttributedString(String(decoding: $0, as: UTF8.self)) })
    }
}

// MARK: - Visibility and representation modifiers

/// Who may receive a representation: any app, the developer's own apps, or this process alone.
/// A page has no other apps beside it, so every representation reaches the same receivers here;
/// the value is kept for the code that reads it back.
public struct TransferRepresentationVisibility: Equatable, Sendable {
    private let level: Int
    public static let all = TransferRepresentationVisibility(level: 0)
    public static let team = TransferRepresentationVisibility(level: 1)
    public static let ownProcess = TransferRepresentationVisibility(level: 2)
    /// Whether a representation of this visibility reaches receivers of `other`'s.
    package func includes(_ other: TransferRepresentationVisibility) -> Bool { level <= other.level }
}

/// A representation with its exports changed by a modifier.
public struct _ModifiedTransferRepresentation<Item>: TransferRepresentation {
    public let _exporters: [_TransferExporter<Item>]
}

extension TransferRepresentation {
    /// Limits who receives this representation.
    public func visibility(_ visibility: TransferRepresentationVisibility) -> _ModifiedTransferRepresentation<Item> {
        _ModifiedTransferRepresentation(_exporters: _exporters.map { exporter in
            var exporter = exporter
            exporter.visibility = visibility
            return exporter
        })
    }

    /// The name a receiver gives the file it saves this representation to.
    public func suggestedFileName(_ fileName: String) -> _ModifiedTransferRepresentation<Item> {
        suggestedFileName { _ in fileName }
    }

    /// The name a receiver gives the file it saves this representation of the item to.
    public func suggestedFileName(_ fileName: @escaping (Item) -> String?) -> _ModifiedTransferRepresentation<Item> {
        _ModifiedTransferRepresentation(_exporters: _exporters.map { exporter in
            var exporter = exporter
            exporter.suggestedFileName = fileName
            return exporter
        })
    }

    /// Exports this representation only for items that pass `condition`; the others fall through
    /// to the next representation.
    public func exportingCondition(_ condition: @escaping (Item) -> Bool) -> _ModifiedTransferRepresentation<Item> {
        _ModifiedTransferRepresentation(_exporters: _exporters.map { exporter in
            let export = exporter.export
            var gated = _TransferExporter<Item>(contentType: exporter.contentType, exportedType: exporter.exportedType,
                                                export: { condition($0) ? export($0) : nil }, importer: exporter.importer,
                                                asyncExport: exporter.asyncExport.map { later in
                                                    { item in
                                                        guard condition(item) else { return nil }
                                                        return await later(item)
                                                    }
                                                })
            gated.suggestedFileName = exporter.suggestedFileName
            gated.visibility = exporter.visibility
            gated.canExport = exporter.canExport
            let earlier = exporter.isExportable
            gated.isExportable = { earlier($0) && condition($0) }
            return gated
        })
    }
}

// MARK: - Exporting and importing outside a drag

/// Why a value could not be exported as, or imported from, a content type.
public struct _TransferError: Error, CustomStringConvertible {
    public let description: String
}

private func _exportedContentTypes<T: Transferable>(of type: T.Type, visibility: TransferRepresentationVisibility) -> [UTType] {
    var types: [UTType] = []
    for exporter in T._representationExporters where exporter.canExport && exporter.visibility.includes(visibility) {
        if let contentType = exporter.contentType {
            types.append(contentType)
        } else if let proxy = exporter.exportedType as? any Transferable.Type {
            types += _exportedContentTypes(of: proxy, visibility: visibility)
        }
    }
    var seen: Set<String> = []
    return types.filter { seen.insert($0.identifier).inserted }
}

/// The content types this value exports: the type's list less the representations whose
/// `exportingCondition` turns this value away, with a proxy's types read from the proxy it makes.
private func _exportedContentTypes<T: Transferable>(of value: T, visibility: TransferRepresentationVisibility) -> [UTType] {
    var types: [UTType] = []
    for exporter in T._representationExporters
    where exporter.canExport && exporter.visibility.includes(visibility) && exporter.isExportable(value) {
        if let contentType = exporter.contentType {
            types.append(contentType)
        } else if let proxy = exporter.export(value) as? any Transferable {
            types += _proxyContentTypes(proxy, visibility: visibility)
        } else if exporter.asyncExport != nil, let proxyType = exporter.exportedType as? any Transferable.Type {
            types += _exportedContentTypes(of: proxyType, visibility: visibility)
        }
    }
    var seen: Set<String> = []
    return types.filter { seen.insert($0.identifier).inserted }
}

private func _proxyContentTypes<P: Transferable>(_ proxy: P, visibility: TransferRepresentationVisibility) -> [UTType] {
    _exportedContentTypes(of: proxy, visibility: visibility)
}

private func _importedContentTypes<T: Transferable>(of type: T.Type) -> [UTType] {
    var types: [UTType] = []
    for exporter in T._representationExporters where exporter.importer != nil {
        if let contentType = exporter.contentType {
            types.append(contentType)
        } else if let proxy = exporter.exportedType as? any Transferable.Type {
            types += _importedContentTypes(of: proxy)
        }
    }
    var seen: Set<String> = []
    return types.filter { seen.insert($0.identifier).inserted }
}

/// The bytes of the value's first representation that conforms to `contentType`, through proxies.
private func _exportedData<T: Transferable>(_ value: T, as contentType: UTType) async -> Data? {
    for exporter in T._representationExporters {
        if let type = exporter.contentType {
            guard _serves(type, contentType) else { continue }
            var exported = exporter.export(value)
            if exported == nil, let later = exporter.asyncExport { exported = await later(value) }
            if let data = exported as? Data { return data }
            if let text = exported as? String { return Data(text.utf8) }
            if let file = exported as? SentTransferredFile, let data = try? Data(contentsOf: file.file) { return data }
        } else if let proxy = exporter.export(value) as? any Transferable, let data = await _exportedData(proxy, as: contentType) {
            return data
        }
    }
    return nil
}

/// The value made from `data` by the first importer that reads `contentType`, through proxies.
private func _imported<T: Transferable>(_ type: T.Type, from data: Data, contentType: UTType?) -> T? {
    for exporter in T._representationExporters {
        guard let importer = exporter.importer else { continue }
        if let type = exporter.contentType {
            if let contentType, !_serves(contentType, type), !_serves(type, contentType) { continue }
            if exporter.exportedType == SentTransferredFile.self {
                if let value = importer(ReceivedTransferredFile(_storeTransferFile(data, contentType: type))) { return value }
            } else if let value = importer(data) {
                return value
            }
        } else if let proxyType = exporter.exportedType as? any Transferable.Type,
                  let proxy = _importedProxy(proxyType, from: data, contentType: contentType),
                  let value = importer(proxy) {
            return value
        }
    }
    return nil
}

private func _importedProxy<P: Transferable>(_ type: P.Type, from data: Data, contentType: UTType?) -> Any? {
    _imported(type, from: data, contentType: contentType)
}

/// Where an import that reads a file finds the bytes: a file of its own in a fresh temporary
/// folder, or on wasm (no file system) a `memory:` URL that `Data(contentsOf:)` reads.
private func _storeTransferFile(_ data: Data, contentType: UTType) -> URL {
    let name = "Transfer" + (contentType.preferredFilenameExtension.map { ".\($0)" } ?? "")
    #if os(WASI)
    return _MemoryFiles.store(data, name: name)
    #else
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(name)
    try? data.write(to: url, options: .atomic)
    return url
    #endif
}

/// Whether bytes of `type` serve a request for `wanted`: the same type, plain text for any text,
/// and anything for data, an item or content. (The full parent chain is SwiftUI's
/// `UTType.conforms(to:)`, which sits above this module.)
private func _serves(_ type: UTType, _ wanted: UTType) -> Bool {
    if type == wanted || wanted == .data || wanted == .item || wanted == .content { return true }
    let text: Set<UTType> = [.utf8PlainText, .plainText, .text]
    return text.contains(type) && text.contains(wanted)
}

extension Transferable {
    /// The content types this value exports, through its proxies, in the order its
    /// representations declare them.
    public func exportedContentTypes(_ visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        _exportedContentTypes(of: self, visibility: visibility)
    }

    /// The content types values of this type export.
    public static func exportedContentTypes(visibility: TransferRepresentationVisibility = .all) -> [UTType] {
        _exportedContentTypes(of: Self.self, visibility: visibility)
    }

    /// The content types this type can be made from, through its proxies.
    public static func importedContentTypes() -> [UTType] {
        _importedContentTypes(of: Self.self)
    }

    /// The value's bytes as `contentType`, from its first representation of that type.
    public func exported(as contentType: UTType) async throws -> Data {
        guard let data = await _exportedData(self, as: contentType) else {
            throw _TransferError(description: "\(Self.self) has no representation of \(contentType.identifier).")
        }
        return data
    }

    /// A value made from bytes of `contentType` (any of its importers when nil).
    public init(importing data: Data, contentType: UTType?) async throws {
        guard let value = _imported(Self.self, from: data, contentType: contentType) else {
            throw _TransferError(description: "\(Self.self) can't be made from \(contentType?.identifier ?? "these bytes").")
        }
        self = value
    }

    /// The file name the value's first representation suggests, if any.
    public var suggestedFilename: String? {
        for exporter in Self._representationExporters {
            if let name = exporter.suggestedFileName?(self) { return name }
        }
        return nil
    }
}
