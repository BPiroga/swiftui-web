// Live photos, playback styles and content editing. A live photo here is its still image (a
// browser's file panel hands over the photo, not its paired movie), so a live photo view shows
// the still and playback ends as it begins. Editing works on the session's library: an app
// reads an asset's image and its last adjustment data, writes its rendered photo, and the
// change block replaces the asset's photo with it and saves the result as a download, as a
// creation request does.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import CoreLocation

// MARK: - Playback styles

extension PHAsset {
    /// How an asset plays: a still, an animation, a live photo or a video.
    public enum PlaybackStyle: Int, Sendable {
        case unsupported = 0, image, imageAnimated, livePhoto, video, videoLooping
    }

    /// How the asset plays, from its media type, subtypes and file.
    public var playbackStyle: PlaybackStyle {
        switch mediaType {
        case .image:
            if _resource?.type == "image/gif" { return .imageAnimated }
            return mediaSubtypes.contains(.photoLive) ? .livePhoto : .image
        case .video: return .video
        default: return .unsupported
        }
    }
}

// MARK: - Live photos

public typealias PHLivePhotoRequestID = Int32
public let PHLivePhotoRequestIDInvalid: PHLivePhotoRequestID = 0
/// Info keys of a live photo's result handler.
public let PHLivePhotoInfoErrorKey = "PHLivePhotoInfoErrorKey"
public let PHLivePhotoInfoIsDegradedKey = "PHLivePhotoInfoIsDegradedKey"
public let PHLivePhotoInfoCancelledKey = "PHLivePhotoInfoCancelledKey"

/// A photo with the moments before and after it: here, its still image.
open class PHLivePhoto: NSObject, @unchecked Sendable {
    /// The still image.
    package let _image: UIImage?
    /// The paired movie, when one was given.
    package let _movieURL: URL?
    nonisolated(unsafe) private static var nextID: PHLivePhotoRequestID = 1

    package init(_image image: UIImage?, movieURL: URL? = nil) {
        _image = image
        _movieURL = movieURL
        super.init()
    }

    public override init() {
        _image = nil
        _movieURL = nil
        super.init()
    }

    /// The still image's size in pixels.
    open var size: CGSize { _image?.size ?? .zero }

    /// A live photo from a photo file and a movie file, delivered before the call returns: the
    /// first file that reads as an image is the still, else the placeholder.
    @discardableResult
    open class func request(withResourceFileURLs fileURLs: [URL], placeholderImage image: UIImage?, targetSize: CGSize,
                            contentMode: PHImageContentMode,
                            resultHandler: @escaping (PHLivePhoto?, [AnyHashable: Any]) -> Void) -> PHLivePhotoRequestID {
        let id = nextID
        nextID &+= 1
        var still: UIImage?
        var movie: URL?
        for url in fileURLs {
            let ext = url.pathExtension.lowercased()
            if ["mov", "mp4", "m4v"].contains(ext) { movie = movie ?? url; continue }
            if still == nil, let data = try? Data(contentsOf: url) { still = UIImage(data: data) }
        }
        guard let photo = still ?? image else {
            resultHandler(nil, [PHLivePhotoInfoErrorKey: PHPhotosError(.invalidResource), PHLivePhotoInfoIsDegradedKey: false])
            return id
        }
        resultHandler(PHLivePhoto(_image: photo, movieURL: movie), [PHLivePhotoInfoIsDegradedKey: still == nil])
        return id
    }

    /// Cancels a request (every request has already been delivered).
    open class func cancelRequest(withRequestID requestID: PHLivePhotoRequestID) {}
}

/// Options for a live photo request.
open class PHLivePhotoRequestOptions: NSObject, @unchecked Sendable {
    open var version: PHImageRequestOptionsVersion = .current
    open var deliveryMode: PHImageRequestOptionsDeliveryMode = .opportunistic
    open var isNetworkAccessAllowed = false
    open var progressHandler: ((Double, (any Error)?, UnsafeMutablePointer<ObjCBool>, [AnyHashable: Any]?) -> Void)?
    public override init() { super.init() }
}

extension PHImageManager {
    /// The asset's live photo: a photo's still image, delivered before the call returns.
    @discardableResult
    public func requestLivePhoto(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode,
                                 options: PHLivePhotoRequestOptions?,
                                 resultHandler: @escaping (PHLivePhoto?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = _LivePhotoRequests.issue()
        guard asset.mediaType == .image, let image = asset._resource.flatMap({ UIImage(data: $0.data) }) else {
            resultHandler(nil, [PHImageResultRequestIDKey: id, PHImageErrorKey: PHPhotosError(.missingResource)])
            return id
        }
        resultHandler(PHLivePhoto(_image: image), [PHImageResultRequestIDKey: id, PHImageResultIsDegradedKey: false])
        return id
    }
}

private enum _LivePhotoRequests {
    nonisolated(unsafe) static var next: PHImageRequestID = 1 << 20
    static func issue() -> PHImageRequestID {
        defer { next &+= 1 }
        return next
    }
}

// MARK: - Content editing

/// How an app made its edit, so it can reopen it: its own format and data.
open class PHAdjustmentData: NSObject, @unchecked Sendable {
    public let formatIdentifier: String
    public let formatVersion: String
    public let data: Data

    public init(formatIdentifier: String, formatVersion: String, data: Data) {
        self.formatIdentifier = formatIdentifier
        self.formatVersion = formatVersion
        self.data = data
        super.init()
    }
}

/// What an app edits: the asset's photo and how it was last edited.
open class PHContentEditingInput: NSObject, @unchecked Sendable {
    public let mediaType: PHAssetMediaType
    public let mediaSubtypes: PHAssetMediaSubtype
    public let playbackStyle: PHAsset.PlaybackStyle
    public let creationDate: Date?
    public let location: CLLocation?
    /// The photo's type identifier.
    public let uniformTypeIdentifier: String?
    /// The last edit's adjustment data, when the app can read it.
    public let adjustmentData: PHAdjustmentData?
    public let displaySizeImage: UIImage?
    /// The photo's file.
    public let fullSizeImageURL: URL?
    public let fullSizeImageOrientation: Int32
    /// The video, for a video asset.
    public let audiovisualAsset: AVAsset?
    public let livePhoto: PHLivePhoto?
    package let _asset: PHAsset

    package init(asset: PHAsset, adjustmentData: PHAdjustmentData?) {
        _asset = asset
        mediaType = asset.mediaType
        mediaSubtypes = asset.mediaSubtypes
        playbackStyle = asset.playbackStyle
        creationDate = asset.creationDate
        location = asset.location
        uniformTypeIdentifier = asset._resource.map { _PhotoLibraryStore.typeIdentifier(forMIME: $0.type) }
        self.adjustmentData = adjustmentData
        // An editor that takes the adjustment data reapplies it to the original photo; any other
        // starts from the rendered one.
        let resource = adjustmentData != nil ? (asset._originalResource ?? asset._resource) : asset._resource
        let image = asset.mediaType == .image ? resource.flatMap { UIImage(data: $0.data) } : nil
        displaySizeImage = image
        fullSizeImageURL = asset.mediaType == .image ? resource.map { _TransferItem.storeFile($0.data, name: $0.name) } : nil
        fullSizeImageOrientation = 1
        audiovisualAsset = _PhotoLibraryStore.videoURL(of: asset).map { AVURLAsset(url: $0) }
        livePhoto = asset.playbackStyle == .livePhoto ? PHLivePhoto(_image: image) : nil
        super.init()
    }
}

public typealias PHContentEditingInputRequestID = UInt
/// Info keys of a content editing input's completion handler.
public let PHContentEditingInputResultIsInCloudKey = "PHContentEditingInputResultIsInCloudKey"
public let PHContentEditingInputCancelledKey = "PHContentEditingInputCancelledKey"
public let PHContentEditingInputErrorKey = "PHContentEditingInputErrorKey"

/// Options for requesting an asset's editing input.
open class PHContentEditingInputRequestOptions: NSObject, @unchecked Sendable {
    /// Whether the app reads an earlier edit's adjustment data; when it doesn't, the input
    /// leaves the data out.
    open var canHandleAdjustmentData: (PHAdjustmentData) -> Bool = { _ in false }
    open var isNetworkAccessAllowed = false
    open var progressHandler: ((Double, UnsafeMutablePointer<ObjCBool>) -> Void)?
    public override init() { super.init() }
}

/// An app's edit: its adjustment data and the photo it rendered.
open class PHContentEditingOutput: NSObject, @unchecked Sendable {
    /// How the app made the edit; a change request needs it to apply the edit.
    open var adjustmentData: PHAdjustmentData?
    /// Where the app writes the edited photo, as JPEG.
    public let renderedContentURL: URL
    package let _asset: PHAsset?

    public init(contentEditingInput: PHContentEditingInput) {
        _asset = contentEditingInput._asset
        renderedContentURL = PHContentEditingOutput.newURL()
        super.init()
    }

    public init(placeholderForCreatedAsset placeholder: PHObjectPlaceholder) {
        _asset = nil
        renderedContentURL = PHContentEditingOutput.newURL()
        super.init()
    }

    private static func newURL() -> URL {
        let name = "Edit-\(UUID().uuidString).jpg"
        #if os(WASI)
        return URL(string: "file:///tmp/\(name)")!
        #else
        return FileManager.default.temporaryDirectory.appendingPathComponent(name)
        #endif
    }
}

extension PHAsset {
    /// The asset's editing input, delivered before the call returns. When the options say the app
    /// reads the last adjustment data, the input carries that data and the photo from before it
    /// was applied; otherwise it carries the rendered photo alone.
    @discardableResult
    public func requestContentEditingInput(with options: PHContentEditingInputRequestOptions?,
                                           completionHandler: @escaping (PHContentEditingInput?, [AnyHashable: Any]) -> Void) -> PHContentEditingInputRequestID {
        guard _resource != nil else {
            completionHandler(nil, [PHContentEditingInputErrorKey: PHPhotosError(.missingResource)])
            return 0
        }
        let adjustment = _adjustmentData.flatMap { options?.canHandleAdjustmentData($0) == true ? $0 : nil }
        completionHandler(PHContentEditingInput(asset: self, adjustmentData: adjustment), [PHContentEditingInputResultIsInCloudKey: false])
        return 1
    }

    /// Cancels a request (every request has already been delivered).
    public func cancelContentEditingInputRequest(_ requestID: PHContentEditingInputRequestID) {}
}
