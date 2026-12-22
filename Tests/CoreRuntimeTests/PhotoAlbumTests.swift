// Albums and resources: an album the app makes holds the assets it adds, in order, placeholders
// of assets made in the same block included; smart albums are worked out from the library; an
// asset's resources read back its bytes.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Photos

#if !os(WASI)
/// A 1 × 1 PNG.
private let albumPixel = Data([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
    0x00, 0x00, 0x00, 0x01, 0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00, 0x00, 0x03, 0x01, 0x01, 0x00, 0xC9, 0xFE, 0x92, 0xEF, 0x00, 0x00, 0x00,
    0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
])

// In the photo library suite, which is serialized: these tests share its library.
extension PhotoLibraryTests {
    private func albumTestAsset(favorite: Bool = false) throws -> PHAsset {
        _PhotoLibraryStore.saveHandler = { _ in }
        defer { _PhotoLibraryStore.saveHandler = nil }
        let photo = albumPixel
        nonisolated(unsafe) var identifier: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: photo, options: nil)
            request.isFavorite = favorite
            identifier = request.placeholderForCreatedAsset?.localIdentifier
        }
        let id = try #require(identifier)
        return try #require(PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject)
    }

    @Test func albumsHoldWhatIsAddedInOrder() throws {
        let first = try albumTestAsset()
        let second = try albumTestAsset()
        nonisolated(unsafe) var albumID: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "Trip")
            request.addAssets([second, first])
            albumID = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        let albumIdentifier = try #require(albumID)
        let album = try #require(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumIdentifier], options: nil).firstObject)
        #expect(album.localizedTitle == "Trip" && album.assetCollectionType == .album && album.estimatedAssetCount == 2)
        let assets = PHAsset.fetchAssets(in: album, options: nil)
        #expect(assets.count == 2 && assets[0] === second && assets[1] === first)
        #expect(PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).contains(album))
        #expect(PHAssetCollection.fetchAssetCollectionsContaining(first, with: .album, options: nil).contains(album))

        // Rename, reorder and remove; a placeholder made in the same block joins the album.
        nonisolated(unsafe) var newID: String?
        let photo = albumPixel
        _PhotoLibraryStore.saveHandler = { _ in }
        defer { _PhotoLibraryStore.saveHandler = nil }
        try PHPhotoLibrary.shared().performChangesAndWait {
            let made = PHAssetCreationRequest.forAsset()
            made.addResource(with: .photo, data: photo, options: nil)
            let placeholder = made.placeholderForCreatedAsset!
            newID = placeholder.localIdentifier
            let change = PHAssetCollectionChangeRequest(for: album)!
            change.title = "Holiday"
            change.moveAssets(at: IndexSet(integer: 1), to: 0)
            change.removeAssets([second])
            change.addAssets([placeholder])
        }
        let after = PHAsset.fetchAssets(in: album, options: nil)
        #expect(album.localizedTitle == "Holiday")
        #expect(after.count == 2 && after[0] === first && after[1].localIdentifier == newID)

        try PHPhotoLibrary.shared().performChangesAndWait {
            PHAssetCollectionChangeRequest.deleteAssetCollections([album])
        }
        #expect(!PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).contains(album))
    }

    /// The limit counts the album's assets only (#970): a non-member saved first doesn't use it up.
    @Test func albumFetchLimitCountsMembersOnly() throws {
        _ = try albumTestAsset()
        let member = try albumTestAsset()
        nonisolated(unsafe) var albumID: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: "One")
            request.addAssets([member])
            albumID = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        let identifier = try #require(albumID)
        let album = try #require(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [identifier], options: nil).firstObject)
        let options = PHFetchOptions()
        options.fetchLimit = 1
        let limited = PHAsset.fetchAssets(in: album, options: options)
        #expect(limited.count == 1 && limited.firstObject === member)
    }

    @Test func smartAlbumsComeFromTheLibrary() throws {
        let favorite = try albumTestAsset(favorite: true)
        let favorites = try #require(PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumFavorites, options: nil).firstObject)
        #expect(favorites.assetCollectionSubtype == .smartAlbumFavorites && favorites.estimatedAssetCount == NSNotFound)
        #expect(PHAsset.fetchAssets(in: favorites, options: nil).contains(favorite))
        #expect(PHAssetCollectionChangeRequest(for: favorites) == nil)
        let recents = try #require(PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil).firstObject)
        #expect(recents.localizedTitle == "Recents" && PHAsset.fetchAssets(in: recents, options: nil).contains(favorite))
        // The same smart album object on every fetch.
        #expect(PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil).firstObject === recents)
        let transient = PHAssetCollection.transientAssetCollection(with: [favorite], title: "Pick")
        #expect(PHAsset.fetchAssets(in: transient, options: nil).firstObject === favorite)
        #expect(PHAsset.fetchKeyAssets(in: transient, options: nil)?.firstObject === favorite)
    }

    @Test func resourcesReadBackTheirBytes() throws {
        let asset = try albumTestAsset()
        let resources = PHAssetResource.assetResources(for: asset)
        #expect(resources.count == 1)
        let resource = try #require(resources.first)
        #expect(resource.type == .photo && resource.uniformTypeIdentifier == "public.png" && resource.assetLocalIdentifier == asset.localIdentifier)
        var bytes = Data()
        var finished = false
        PHAssetResourceManager.default().requestData(for: resource, options: nil) { bytes.append($0) } completionHandler: { error in
            finished = error == nil
        }
        #expect(finished && bytes == albumPixel)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        var written = false
        PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: nil) { error in written = error == nil }
        #expect(written && (try? Data(contentsOf: url)) == albumPixel)
    }
}
#endif
