// Map snapshots and the map projection's scale (GoCycling's ride share card). A snapshot is
// drawn from OpenStreetMap's raster tiles, the ones `Map` paints, at the zoom that fills the
// image's pixels: the region fitted into the image's size (the shorter side grows, as Apple's
// does), each tile fetched and drawn where Web Mercator puts it. When no tile loads (offline) it
// fails after the call returns with `MKError.serverFailure`, as Apple's does. The scale functions are the Web Mercator projection's own, and a map view's visible
// map rect is its region on that projection.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps URLSession here
#endif

// MARK: - Projection scale

/// How many map points make one meter at `latitude`.
public func MKMapPointsPerMeterAtLatitude(_ latitude: CLLocationDegrees) -> Double {
    1 / MKMetersPerMapPointAtLatitude(latitude)
}

/// How many meters one map point spans at `latitude`.
public func MKMetersPerMapPointAtLatitude(_ latitude: CLLocationDegrees) -> CLLocationDistance {
    // The equator's length spread over the world's width, shrinking with the latitude's cosine.
    let clamped = max(-85.05112878, min(85.05112878, latitude))
    return 2 * Double.pi * 6_378_137 / MKMapSize.world.width * _cosDegrees(clamped)
}

/// The distance in meters between two map points.
public func MKMetersBetweenMapPoints(_ a: MKMapPoint, _ b: MKMapPoint) -> CLLocationDistance { a.distance(to: b) }

extension MKCoordinateRegion {
    /// The map rect the region covers, centred on its projected centre as a map view shows it:
    /// the latitudes `span` apart whose projected midpoint is the centre's, so a rect made into a
    /// region (`init(_:)` takes the rect's projected midpoint) comes back as the same rect.
    var _mapRect: MKMapRect {
        let limit = 85.05112878
        let delta = min(span.latitudeDelta, 2 * limit)
        let centerY = MKMapPoint(center).y
        func y(_ latitude: Double) -> Double {
            MKMapPoint(CLLocationCoordinate2D(latitude: max(-limit, min(limit, latitude)), longitude: 0)).y
        }
        // The northern edge lies between the centre and a whole span north of it; the midpoint of
        // the two edges' map y falls as the edges move north, so halve the bracket until it closes.
        var low = center.latitude, high = center.latitude + delta
        for _ in 0..<64 {
            let north = (low + high) / 2
            if (y(north) + y(north - delta)) / 2 > centerY { low = north } else { high = north }
        }
        let north = (low + high) / 2
        let top = y(north), bottom = y(north - delta)
        let left = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: center.longitude - span.longitudeDelta / 2)).x
        let right = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: center.longitude + span.longitudeDelta / 2)).x
        return MKMapRect(x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top))
    }
}

// MARK: - Visible map rect

extension MKMapView {
    /// The part of the map projection the view shows: its region's.
    public var visibleMapRect: MKMapRect {
        get { region._mapRect }
        set { region = MKCoordinateRegion(newValue) }
    }

    /// Shows `mapRect`.
    public func setVisibleMapRect(_ mapRect: MKMapRect, animated: Bool) { visibleMapRect = mapRect }

    /// Shows `mapRect` with room around it: the rect grows by the padding, in the view's points.
    public func setVisibleMapRect(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets, animated: Bool) {
        visibleMapRect = _padded(mapRect, by: insets)
    }

    /// The rect the view would show for `mapRect`: the same rect, as the view shows any rect.
    public func mapRectThatFits(_ mapRect: MKMapRect) -> MKMapRect { mapRect }

    /// The rect the view would show for `mapRect` with padding around it.
    public func mapRectThatFits(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets) -> MKMapRect {
        _padded(mapRect, by: insets)
    }

    private func _padded(_ mapRect: MKMapRect, by insets: UIEdgeInsets) -> MKMapRect {
        let inner = CGSize(width: bounds.width - insets.left - insets.right, height: bounds.height - insets.top - insets.bottom)
        guard inner.width > 0, inner.height > 0, !mapRect.isNull else { return mapRect }
        // Map points per view point, the larger of the two axes so the whole rect fits.
        let scale = max(mapRect.width / Double(inner.width), mapRect.height / Double(inner.height))
        return MKMapRect(x: mapRect.minX - Double(insets.left) * scale, y: mapRect.minY - Double(insets.top) * scale,
                         width: mapRect.width + Double(insets.left + insets.right) * scale,
                         height: mapRect.height + Double(insets.top + insets.bottom) * scale)
    }
}

// MARK: - Snapshots

/// Makes a picture of a map from OpenStreetMap's tiles; with no tiles to load it fails, after
/// `start` returns, with `MKError.serverFailure`.
open class MKMapSnapshotter: NSObject, @unchecked Sendable {
    /// What to take a picture of, and how.
    open class Options: NSObject, @unchecked Sendable {
        open var region = MKCoordinateRegion()
        open var mapRect: MKMapRect {
            get { region._mapRect }
            set { region = MKCoordinateRegion(newValue) }
        }
        open var camera = MKMapCamera()
        open var size = CGSize(width: 256, height: 256)
        open var scale: CGFloat = 2
        open var mapType: MKMapType = .standard
        open var showsBuildings = true
        open var pointOfInterestFilter: MKPointOfInterestFilter?
        open var preferredConfiguration: MKMapConfiguration = MKStandardMapConfiguration()
        open var traitCollection = UITraitCollection(userInterfaceStyle: .light)
        public override init() { super.init() }
    }

    /// A picture of a map, and where its coordinates fall in it.
    open class Snapshot: NSObject, @unchecked Sendable {
        public let image: UIImage
        public let traitCollection: UITraitCollection
        let mapRect: MKMapRect
        let size: CGSize

        init(image: UIImage, traitCollection: UITraitCollection, mapRect: MKMapRect, size: CGSize) {
            self.image = image
            self.traitCollection = traitCollection
            self.mapRect = mapRect
            self.size = size
            super.init()
        }

        /// Where `coordinate` falls in the picture, in points.
        open func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
            let point = MKMapPoint(coordinate)
            guard mapRect.width > 0, mapRect.height > 0 else { return .zero }
            return CGPoint(x: (point.x - mapRect.minX) / mapRect.width * Double(size.width),
                           y: (point.y - mapRect.minY) / mapRect.height * Double(size.height))
        }
    }

    public typealias CompletionHandler = (Snapshot?, (any Error)?) -> Void

    public let options: Options
    open private(set) var isLoading = false
    private var generation = 0

    public init(options: Options) {
        self.options = options
        super.init()
    }

    public override convenience init() { self.init(options: Options()) }

    /// Starts the snapshot; the handler hears that it failed, after this returns.
    open func start(completionHandler: @escaping CompletionHandler) { start(with: .main, completionHandler: completionHandler) }

    /// Starts the snapshot, calling the handler on `queue` with the picture, or with
    /// `MKError.serverFailure` when no map tile loads.
    open func start(with queue: DispatchQueue, completionHandler: @escaping CompletionHandler) {
        generation += 1
        isLoading = true
        let token = generation, carried = _Carried((self, completionHandler))
        let plan = _SnapshotPlan(options)
        Task {
            let result: Result<Snapshot, any Error>
            do { result = .success(try await plan.take()) } catch { result = .failure(error) }
            queue.async {
                let (snapshotter, completion) = carried.value
                guard snapshotter.generation == token, snapshotter.isLoading else { return }
                snapshotter.isLoading = false
                switch result {
                case .success(let snapshot): completion(snapshot, nil)
                case .failure(let error): completion(nil, error)
                }
            }
        }
    }

    /// Takes the snapshot; it throws `MKError.serverFailure` when no map tile loads.
    open func start() async throws -> Snapshot {
        try await _SnapshotPlan(options).take()
    }

    /// Fetches one tile's PNG bytes (the browser's fetch on wasm); tests put a stand-in here.
    nonisolated(unsafe) public static var _loadTile: @Sendable (URL) async throws -> Data = { url in
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw MKError(.serverFailure) }
        return data
    }

    /// Stops the snapshot without calling its handler.
    open func cancel() { isLoading = false }
}

// MARK: - Drawing a snapshot

/// What a snapshot shows (the options' region fitted into its size) and the tiles that cover it.
struct _SnapshotPlan: @unchecked Sendable {   // the trait collection is only carried along
    static let tileURL = "https://tile.openstreetmap.org"
    static let background = (red: 0.93, green: 0.93, blue: 0.91)

    let size: CGSize
    let scale: CGFloat
    let traits: UITraitCollection
    /// The map rect the image shows: the region's, grown on one axis to the image's shape.
    let mapRect: MKMapRect
    /// Image points per map point.
    let pointsPerMapPoint: Double
    let level: Int

    init(_ options: MKMapSnapshotter.Options) {
        size = options.size
        scale = max(options.scale, 1)
        traits = options.traitCollection
        let region = options.region._mapRect
        let width = Double(max(size.width, 1)), height = Double(max(size.height, 1))
        let rect = region.width > 0 && region.height > 0 ? region
            : MKMapRect(x: region.midX - 1, y: region.midY - 1, width: 2, height: 2)
        // The whole region fits: the axis with room to spare shows more around it.
        let fit = min(width / rect.width, height / rect.height)
        pointsPerMapPoint = fit
        let shownWidth = width / fit, shownHeight = height / fit
        let shown = MKMapRect(x: rect.midX - shownWidth / 2, y: rect.midY - shownHeight / 2, width: shownWidth, height: shownHeight)
        mapRect = shown
        // A tile is 256 pixels; at zoom z the world is 256 × 2^z of them, and 2^28 map points.
        let pixelsPerMapPoint = fit * Double(scale)
        var zoom = Int((_log2(pixelsPerMapPoint * MKMapSize.world.width / 256)).rounded())
        zoom = min(max(zoom, 0), 19)
        // At most 64 tiles: a huge image takes a coarser zoom rather than hundreds of fetches.
        while zoom > 0, Self.tiles(covering: shown, level: zoom).count > 64 { zoom -= 1 }
        level = zoom
    }

    struct Tile: Sendable { let url: URL; let frame: CGRect }

    /// The tiles of `level` over `rect`, as (column, row) pairs; columns run past the world's
    /// edges and wrap when fetched.
    static func tiles(covering rect: MKMapRect, level: Int) -> [(x: Int, y: Int)] {
        let count = 1 << level
        let side = MKMapSize.world.width / Double(count)
        let firstX = Int((rect.minX / side).rounded(.down)), lastX = Int(((rect.maxX - 1e-9) / side).rounded(.down))
        let firstY = max(0, Int((rect.minY / side).rounded(.down))), lastY = min(count - 1, Int(((rect.maxY - 1e-9) / side).rounded(.down)))
        guard firstX <= lastX, firstY <= lastY else { return [] }
        return (firstY...lastY).flatMap { y in (firstX...lastX).map { x in (x: x, y: y) } }
    }

    var tiles: [Tile] {
        let count = 1 << level
        let side = MKMapSize.world.width / Double(count)
        return Self.tiles(covering: mapRect, level: level).compactMap { tile in
            let wrapped = ((tile.x % count) + count) % count
            guard let url = URL(string: "\(Self.tileURL)/\(level)/\(wrapped)/\(tile.y).png") else { return nil }
            let frame = CGRect(x: (Double(tile.x) * side - mapRect.minX) * pointsPerMapPoint,
                               y: (Double(tile.y) * side - mapRect.minY) * pointsPerMapPoint,
                               width: side * pointsPerMapPoint, height: side * pointsPerMapPoint)
            return Tile(url: url, frame: frame)
        }
    }

    /// Fetches the tiles together and draws the ones that came; none at all is a failure.
    func take() async throws -> MKMapSnapshotter.Snapshot {
        let tiles = self.tiles
        let load = MKMapSnapshotter._loadTile
        let loaded: [(Int, Data)] = await withTaskGroup(of: (Int, Data?).self) { group in
            for (index, tile) in tiles.enumerated() {
                group.addTask { (index, try? await load(tile.url)) }
            }
            var results: [(Int, Data)] = []
            for await (index, data) in group { if let data { results.append((index, data)) } }
            return results
        }
        guard !loaded.isEmpty else { throw MKError(.serverFailure) }
        let pieces = loaded.sorted { $0.0 < $1.0 }.map { (frame: tiles[$0.0].frame, data: $0.1) }
        return await draw(pieces)
    }

    @MainActor private func draw(_ pieces: [(frame: CGRect, data: Data)]) -> MKMapSnapshotter.Snapshot {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = true
        let bounds = CGRect(origin: .zero, size: size)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let shade = Self.background
            UIColor(red: shade.red, green: shade.green, blue: shade.blue, alpha: 1).setFill()
            context.fill(bounds)
            for piece in pieces {
                UIImage(data: piece.data)?.draw(in: piece.frame)
            }
        }
        return MKMapSnapshotter.Snapshot(image: image, traitCollection: traits, mapRect: mapRect, size: size)
    }
}
