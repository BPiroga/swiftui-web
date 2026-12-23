// Albums and resources (pf-small-frameworks): the session's library has the albums the app made
// with `PHAssetCollectionChangeRequest`, and smart albums worked out from its assets (all
// photos, favourites, videos, hidden, recently added). An asset's resources are the files it
// holds, read back through `PHAssetResourceManager`.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import CoreLocation

// MARK: - Kinds

public enum PHAssetCollectionType: Int, Sendable {
    case album = 1, smartAlbum = 2, moment = 3
}

public enum PHAssetCollectionSubtype: Int, Sendable {
    case albumRegular = 2, albumSyncedEvent = 3, albumSyncedFaces = 4, albumSyncedAlbum = 5, albumImported = 6
    case albumMyPhotoStream = 100, albumCloudShared = 101
    case smartAlbumGeneric = 200, smartAlbumPanoramas = 201, smartAlbumVideos = 202, smartAlbumFavorites = 203
    case smartAlbumTimelapses = 204, smartAlbumAllHidden = 205, smartAlbumRecentlyAdded = 206, smartAlbumBursts = 207
    case smartAlbumSlomoVideos = 208, smartAlbumUserLibrary = 209, smartAlbumSelfPortraits = 210, smartAlbumScreenshots = 211
    case smartAlbumDepthEffect = 212, smartAlbumLivePhotos = 213, smartAlbumAnimated = 214, smartAlbumLongExposures = 215
    case smartAlbumUnableToUpload = 216, smartAlbumRAW = 217, smartAlbumCinematic = 218
    #if arch(wasm32) || arch(arm) || arch(i386)
    case any = 2_147_483_647
    #else
    case any = 9_223_372_036_854_775_807
    #endif
}

public enum PHCollectionListType: Int, Sendable {
    case momentList = 1, folder = 2, smartFolder = 3
}

public enum PHCollectionListSubtype: Int, Sendable {
    case momentListCluster = 1, momentListYear = 2, regularFolder = 100, smartFolderEvents = 200, smartFolderFaces = 201
    #if arch(wasm32) || arch(arm) || arch(i386)
    case any = 2_147_483_647
    #else
    case any = 9_223_372_036_854_775_807
    #endif
}

public enum PHCollectionEditOperation: Int, Sendable {
    case deleteContent = 1, removeContent, addContent, createContent, rearrangeContent, delete, rename
}

// MARK: - Collections

/// An album, or a folder of albums.
open class PHCollection: PHObject, @unchecked Sendable {
    package var _title: String?

    package init(localIdentifier: String, title: String?) {
        _title = title
        super.init(localIdentifier: localIdentifier)
    }

    public override init() { super.init() }

    open var localizedTitle: String? { _title }
    open var canContainAssets: Bool { false }
    open var canContainCollections: Bool { false }
    open func canPerform(_ anOperation: PHCollectionEditOperation) -> Bool { false }

    /// The albums the app made (the library's top level has no folders).
    open class func fetchTopLevelUserCollections(with options: PHFetchOptions?) -> PHFetchResult<PHCollection> {
        PHFetchResult(_PhotoLibraryStore.albums.prefix(_limit(options)).map { $0 as PHCollection })
    }

    /// The collections in a folder: a folder made here holds the ones given to it.
    open class func fetchCollections(in collectionList: PHCollectionList, options: PHFetchOptions?) -> PHFetchResult<PHCollection> {
        PHFetchResult(Array(collectionList._collections.prefix(_limit(options))))
    }

    static func _limit(_ options: PHFetchOptions?) -> Int {
        guard let limit = options?.fetchLimit, limit > 0 else { return .max }
        return limit
    }
}

/// An album: one the app made, or a smart album of the library's assets.
open class PHAssetCollection: PHCollection, @unchecked Sendable {
    open private(set) var assetCollectionType: PHAssetCollectionType = .album
    open private(set) var assetCollectionSubtype: PHAssetCollectionSubtype = .albumRegular
    open private(set) var startDate: Date?
    open private(set) var endDate: Date?
    open private(set) var approximateLocation: CLLocation?
    open private(set) var localizedLocationNames: [String] = []
    /// The assets of an album the app made, in order.
    package var _assetIdentifiers: [String] = []
    /// A transient album's own assets.
    package var _transient: [PHAsset]?

    public override init() { super.init() }

    package init(localIdentifier: String, title: String?, type: PHAssetCollectionType, subtype: PHAssetCollectionSubtype) {
        assetCollectionType = type
        assetCollectionSubtype = subtype
        super.init(localIdentifier: localIdentifier, title: title)
    }

    open override var canContainAssets: Bool { true }

    open override func canPerform(_ anOperation: PHCollectionEditOperation) -> Bool {
        assetCollectionType == .album && _transient == nil && anOperation != .createContent
    }

    /// How many assets the album holds; smart albums don't say (`NSNotFound`), as on Apple's.
    open var estimatedAssetCount: Int {
        assetCollectionType == .album ? _assets(options: nil).count : NSNotFound
    }

    /// The album's assets now, in the album's order (an album) or the fetch's (a smart album).
    package func _assets(options: PHFetchOptions?) -> [PHAsset] {
        if let transient = _transient { return _PhotoLibraryStore.limited(transient, options) }
        if assetCollectionType == .album {
            // Membership first, then the options: an explicit sort orders the album's assets,
            // else they keep the album's order, and the limit counts only its assets.
            let members = Set(_assetIdentifiers)
            let unlimited = PHFetchOptions()
            unlimited.includeHiddenAssets = options?.includeHiddenAssets ?? false
            unlimited.sortDescriptors = options?.sortDescriptors
            var found = _PhotoLibraryStore.assets(where: { members.contains($0.localIdentifier) }, options: unlimited)
            if (options?.sortDescriptors ?? []).isEmpty {
                found = _assetIdentifiers.compactMap { id in found.first { $0.localIdentifier == id } }
            }
            return _PhotoLibraryStore.limited(found, options)
        }
        let recent = Date().addingTimeInterval(-30 * 24 * 3600)
        var options = options
        if assetCollectionSubtype == .smartAlbumAllHidden {
            let hidden = PHFetchOptions()
            hidden.includeHiddenAssets = true
            hidden.sortDescriptors = options?.sortDescriptors
            hidden.fetchLimit = options?.fetchLimit ?? 0
            options = hidden
        }
        let subtype = assetCollectionSubtype
        return _PhotoLibraryStore.assets(where: { asset in
            switch subtype {
            case .smartAlbumUserLibrary, .smartAlbumGeneric: return true
            case .smartAlbumFavorites: return asset.isFavorite
            case .smartAlbumVideos: return asset.mediaType == .video
            case .smartAlbumAllHidden: return asset.isHidden
            case .smartAlbumRecentlyAdded: return (asset.creationDate ?? .distantPast) >= recent
            case .smartAlbumLivePhotos: return asset.mediaSubtypes.contains(.photoLive)
            case .smartAlbumScreenshots: return asset.mediaSubtypes.contains(.photoScreenshot)
            case .smartAlbumPanoramas: return asset.mediaSubtypes.contains(.photoPanorama)
            default: return false
            }
        }, options: options)
    }

    /// The smart albums the session's library works out from its assets.
    static let _smartSubtypes: [PHAssetCollectionSubtype] = [
        .smartAlbumUserLibrary, .smartAlbumFavorites, .smartAlbumRecentlyAdded, .smartAlbumVideos,
        .smartAlbumLivePhotos, .smartAlbumScreenshots, .smartAlbumPanoramas, .smartAlbumAllHidden,
    ]

    static let _smartTitles: [PHAssetCollectionSubtype: String] = [
        .smartAlbumUserLibrary: "Recents", .smartAlbumFavorites: "Favorites", .smartAlbumRecentlyAdded: "Recently Added",
        .smartAlbumVideos: "Videos", .smartAlbumLivePhotos: "Live Photos", .smartAlbumScreenshots: "Screenshots",
        .smartAlbumPanoramas: "Panoramas", .smartAlbumAllHidden: "Hidden",
    ]

    /// Albums of the type and subtype: the app's own albums, or the smart albums.
    open class func fetchAssetCollections(with type: PHAssetCollectionType, subtype: PHAssetCollectionSubtype, options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        var found: [PHAssetCollection] = []
        switch type {
        case .album:
            if subtype == .any || subtype == .albumRegular { found = _PhotoLibraryStore.albums }
        case .smartAlbum:
            found = _smartSubtypes.filter { subtype == .any || subtype == $0 }.map(_PhotoLibraryStore.smartAlbum)
        case .moment:
            break
        }
        return PHFetchResult(Array(found.prefix(_limit(options))))
    }

    /// The albums with the identifiers, in the order given.
    open class func fetchAssetCollections(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        let all = _PhotoLibraryStore.albums + _smartSubtypes.map(_PhotoLibraryStore.smartAlbum)
        let found = identifiers.compactMap { id in all.first { $0.localIdentifier == id } }
        return PHFetchResult(Array(found.prefix(_limit(options))))
    }

    /// The albums of the type that hold the asset.
    open class func fetchAssetCollectionsContaining(_ asset: PHAsset, with type: PHAssetCollectionType, options: PHFetchOptions?) -> PHFetchResult<PHAssetCollection> {
        let candidates = fetchAssetCollections(with: type, subtype: .any, options: nil)
        var found: [PHAssetCollection] = []
        candidates.enumerateObjects { collection, _, _ in
            if collection._assets(options: nil).contains(where: { $0.localIdentifier == asset.localIdentifier }) { found.append(collection) }
        }
        return PHFetchResult(Array(found.prefix(_limit(options))))
    }

    /// An album of the given assets that isn't in the library.
    open class func transientAssetCollection(with assets: [PHAsset], title: String?) -> PHAssetCollection {
        let album = PHAssetCollection(localIdentifier: UUID().uuidString + "/L0/040", title: title, type: .album, subtype: .albumRegular)
        album._transient = assets
        return album
    }

    open class func transientAssetCollection(withAssetFetchResult fetchResult: PHFetchResult<PHAsset>, title: String?) -> PHAssetCollection {
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in assets.append(asset) }
        return transientAssetCollection(with: assets, title: title)
    }
}

/// A folder of albums.
open class PHCollectionList: PHCollection, @unchecked Sendable {
    open private(set) var collectionListType: PHCollectionListType = .folder
    open private(set) var collectionListSubtype: PHCollectionListSubtype = .regularFolder
    open private(set) var startDate: Date?
    open private(set) var endDate: Date?
    package var _collections: [PHCollection] = []

    public override init() { super.init() }

    open override var canContainCollections: Bool { true }

    /// Folders of the type: the session's library has none of its own.
    open class func fetchCollectionLists(with collectionListType: PHCollectionListType, subtype: PHCollectionListSubtype, options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult([])
    }

    open class func fetchCollectionLists(withLocalIdentifiers identifiers: [String], options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult([])
    }

    open class func fetchCollectionListsContaining(_ collection: PHCollection, options: PHFetchOptions?) -> PHFetchResult<PHCollectionList> {
        PHFetchResult([])
    }

    /// A folder of the given collections that isn't in the library.
    open class func transientCollectionList(with collections: [PHCollection], title: String?) -> PHCollectionList {
        let list = PHCollectionList()
        list._title = title
        list._collections = collections
        return list
    }
}

extension PHAsset {
    /// The album's assets.
    public class func fetchAssets(in assetCollection: PHAssetCollection, options: PHFetchOptions?) -> PHFetchResult<PHAsset> {
        PHFetchResult(assetCollection._assets(options: options))
    }

    /// The album's key asset: its first.
    public class func fetchKeyAssets(in assetCollection: PHAssetCollection, options: PHFetchOptions?) -> PHFetchResult<PHAsset>? {
        let assets = assetCollection._assets(options: options)
        return assets.isEmpty ? nil : PHFetchResult(Array(assets.prefix(1)))
    }
}

// MARK: - Changing albums

/// A request, made inside a change block, to create, rename or fill an album.
open class PHAssetCollectionChangeRequest: NSObject, @unchecked Sendable {
    package let _album: PHAssetCollection?
    package let _placeholder = PHObjectPlaceholder()
    package var _operations: [(inout [String]) -> Void] = []
    /// The album's title, applied when the change block ends.
    open var title: String

    package init(_album album: PHAssetCollection?, title: String) {
        _album = album
        self.title = title
        super.init()
        _PhotoLibraryStore.pendingCollections.append(self)
    }

    /// Edits an album the app made; nil for a smart album.
    public convenience init?(for assetCollection: PHAssetCollection) {
        guard assetCollection.canPerform(.addContent) else { return nil }
        self.init(_album: assetCollection, title: assetCollection.localizedTitle ?? "")
    }

    /// Edits an album the app made, the fetch result being its assets as the app sees them.
    public convenience init?(for assetCollection: PHAssetCollection, assets: PHFetchResult<PHAsset>) {
        self.init(for: assetCollection)
    }

    /// Creates an album with the title.
    open class func creationRequestForAssetCollection(withTitle title: String) -> PHAssetCollectionChangeRequest {
        PHAssetCollectionChangeRequest(_album: nil, title: title)
    }

    /// Stands for the created album (its local identifier is the album's).
    open var placeholderForCreatedAssetCollection: PHObjectPlaceholder { _placeholder }

    /// Deletes albums the app made.
    open class func deleteAssetCollections(_ assetCollections: [PHAssetCollection]) {
        _PhotoLibraryStore.collectionDeletions.append(contentsOf: assetCollections.map(\.localIdentifier))
    }

    open class func deleteAssetCollections(_ assetCollections: PHFetchResult<PHAssetCollection>) {
        assetCollections.enumerateObjects { album, _, _ in _PhotoLibraryStore.collectionDeletions.append(album.localIdentifier) }
    }

    /// Adds the assets, or the placeholders of assets the change block creates, at the end.
    open func addAssets(_ assets: [PHObject]) {
        let ids = assets.map(\.localIdentifier)
        _operations.append { list in list.append(contentsOf: ids.filter { !list.contains($0) }) }
    }

    open func addAssets(_ assets: PHFetchResult<PHAsset>) {
        addAssets(Self._objects(assets))
    }

    /// Inserts the assets at the indexes (counted in the album after the insertion).
    open func insertAssets(_ assets: [PHObject], at indexes: IndexSet) {
        let ids = assets.map(\.localIdentifier)
        _operations.append { list in
            list.removeAll { ids.contains($0) }
            for (id, index) in zip(ids, indexes) { list.insert(id, at: Swift.min(index, list.count)) }
        }
    }

    open func removeAssets(_ assets: [PHObject]) {
        let ids = Set(assets.map(\.localIdentifier))
        _operations.append { list in list.removeAll { ids.contains($0) } }
    }

    open func removeAssets(_ assets: PHFetchResult<PHAsset>) {
        removeAssets(Self._objects(assets))
    }

    open func removeAssets(at indexes: IndexSet) {
        _operations.append { list in
            for index in indexes.reversed() where index < list.count { list.remove(at: index) }
        }
    }

    open func replaceAssets(at indexes: IndexSet, withAssets assets: [PHObject]) {
        let ids = assets.map(\.localIdentifier)
        _operations.append { list in
            for (index, id) in zip(indexes, ids) where index < list.count { list[index] = id }
        }
    }

    open func moveAssets(at fromIndexes: IndexSet, to toIndex: Int) {
        _operations.append { list in
            let moving = fromIndexes.filter { $0 < list.count }.map { list[$0] }
            for index in fromIndexes.reversed() where index < list.count { list.remove(at: index) }
            let before = fromIndexes.filter { $0 < toIndex }.count
            let at = Swift.max(0, Swift.min(toIndex - before, list.count))
            list.insert(contentsOf: moving, at: at)
        }
    }

    private static func _objects(_ result: PHFetchResult<PHAsset>) -> [PHObject] {
        var objects: [PHObject] = []
        result.enumerateObjects { asset, _, _ in objects.append(asset) }
        return objects
    }

    package func _commit() throws {
        let album: PHAssetCollection
        if let existing = _album {
            guard _PhotoLibraryStore.albums.contains(where: { $0 === existing }) else { throw PHPhotosError(.identifierNotFound) }
            album = existing
        } else {
            album = PHAssetCollection(localIdentifier: _placeholder.localIdentifier, title: title, type: .album, subtype: .albumRegular)
            _PhotoLibraryStore.albums.append(album)
        }
        album._title = title
        for operation in _operations { operation(&album._assetIdentifiers) }
    }
}

// MARK: - Resources

public typealias PHAssetResourceDataRequestID = Int32
public typealias PHAssetResourceProgressHandler = (Double) -> Void

/// A file an asset holds: its photo or video, the original of an edited photo, its edit.
open class PHAssetResource: NSObject, @unchecked Sendable {
    public let type: PHAssetResourceType
    public let assetLocalIdentifier: String
    public let uniformTypeIdentifier: String
    public let originalFilename: String
    package let _data: Data

    package init(type: PHAssetResourceType, asset: String, typeIdentifier: String, filename: String, data: Data) {
        self.type = type
        assetLocalIdentifier = asset
        uniformTypeIdentifier = typeIdentifier
        originalFilename = filename
        _data = data
        super.init()
    }

    /// The asset's files: its photo or video; for an edited photo, the original photo, the
    /// edited one and the edit's data.
    open class func assetResources(for asset: PHAsset) -> [PHAssetResource] {
        func resource(_ type: PHAssetResourceType, _ file: (data: Data, type: String, name: String)) -> PHAssetResource {
            PHAssetResource(type: type, asset: asset.localIdentifier, typeIdentifier: _PhotoLibraryStore.typeIdentifier(forMIME: file.type),
                            filename: file.name, data: file.data)
        }
        guard let current = asset._resource else { return [] }
        let main: PHAssetResourceType = asset.mediaType == .video ? .video : asset.mediaType == .audio ? .audio : .photo
        guard let original = asset._originalResource else { return [resource(main, current)] }
        var resources = [resource(main, original), resource(main == .video ? .fullSizeVideo : .fullSizePhoto, current)]
        if let adjustment = asset._adjustmentData {
            resources.append(PHAssetResource(type: .adjustmentData, asset: asset.localIdentifier, typeIdentifier: "com.apple.photos.adjustment-data",
                                             filename: "Adjustments.plist", data: adjustment.data))
        }
        return resources
    }
}

/// How a resource's bytes are fetched.
open class PHAssetResourceRequestOptions: NSObject, @unchecked Sendable {
    open var isNetworkAccessAllowed = false
    open var progressHandler: PHAssetResourceProgressHandler?
    public override init() { super.init() }
}

/// Reads an asset's resources: the bytes are in the session's library, so they are delivered
/// before the call returns.
open class PHAssetResourceManager: NSObject, @unchecked Sendable {
    private static let shared = PHAssetResourceManager()
    private var nextID: PHAssetResourceDataRequestID = 1

    public override init() { super.init() }

    open class func `default`() -> PHAssetResourceManager { shared }

    @discardableResult
    open func requestData(for resource: PHAssetResource, options: PHAssetResourceRequestOptions?,
                          dataReceivedHandler handler: @escaping (Data) -> Void,
                          completionHandler: @escaping ((any Error)?) -> Void) -> PHAssetResourceDataRequestID {
        defer { nextID &+= 1 }
        handler(resource._data)
        options?.progressHandler?(1)
        completionHandler(nil)
        return nextID
    }

    /// Writes the resource's bytes to a new file.
    open func writeData(for resource: PHAssetResource, toFile fileURL: URL, options: PHAssetResourceRequestOptions?,
                        completionHandler: @escaping ((any Error)?) -> Void) {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            completionHandler(PHPhotosError(.invalidResource))
            return
        }
        do {
            try resource._data.write(to: fileURL)
            options?.progressHandler?(1)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }

    open func writeData(for resource: PHAssetResource, toFile fileURL: URL, options: PHAssetResourceRequestOptions?) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            writeData(for: resource, toFile: fileURL, options: options) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// Cancels a request (every request has already been delivered).
    open func cancelDataRequest(_ requestID: PHAssetResourceDataRequestID) {}
}
