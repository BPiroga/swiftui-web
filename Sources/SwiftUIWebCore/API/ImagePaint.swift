#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A shape style that fills a shape by repeating an image: the tiles start at the shape's
/// top-leading corner, each the image's point size times `scale`. Catalog and loaded images
/// tile; symbols and drawn images paint nothing. `sourceRect` is kept but the whole image
/// always tiles (approximate). Text under it takes the foreground colour.
public struct ImagePaint: ShapeStyle, Sendable {
    /// The image to tile.
    public var image: Image
    /// The part of the image to tile, in unit coordinates.
    public var sourceRect: CGRect
    /// The scale of each tile against the image's point size.
    public var scale: CGFloat

    public init(image: Image, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) {
        self.image = image
        self.sourceRect = sourceRect
        self.scale = scale
    }
}

extension ShapeStyle where Self == ImagePaint {
    /// A shape style that fills with a repeated image.
    public static func image(_ image: Image, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) -> ImagePaint {
        ImagePaint(image: image, sourceRect: sourceRect, scale: scale)
    }
}

extension ImagePaint: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        DisplayGradient(kind: .linear(start: bounds.origin, end: bounds.origin),
                        stops: [DisplayGradient.Stop(location: 0, color: (environment.foregroundColor ?? .primary).resolve(in: environment))])
    }

    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        _paint(clip: path, eoFill: eoFill, extent: path.boundingRect, bounds: bounds, environment: environment, scale: scale, into: &list)
    }

    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let outline = path.strokedPath(style)
        _paint(clip: outline, eoFill: false, extent: outline.boundingRect, bounds: bounds, environment: environment, scale: scale, into: &list)
    }

    /// The image tiled over `extent` from the grid that starts at the bounds' origin, clipped to `clip`.
    package func _paint(clip: Path, eoFill: Bool, extent: CGRect, bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        guard self.scale > 0, !extent.isNull, var draw = _tileDraw(environment: environment, scale: scale) else { return }
        let w = draw.pixelSize.width / draw.scale * self.scale, h = draw.pixelSize.height / draw.scale * self.scale
        guard w > 0, h > 0 else { return }
        let x = bounds.minX + ((extent.minX - bounds.minX) / w).rounded(.down) * w
        let y = bounds.minY + ((extent.minY - bounds.minY) / h).rounded(.down) * h
        draw.rect = CGRect(x: x, y: y, width: ((extent.maxX - x) / w).rounded(.up) * w, height: ((extent.maxY - y) / h).rounded(.up) * h)
        draw.tiles = true
        // The painters tile at pixelSize / scale points, so the paint's scale divides the file's.
        draw.scale /= self.scale
        list.append(.save)
        list.append(.clipPath(clip, eoFill: eoFill))
        list.append(.drawImage(draw))
        list.append(.restore)
    }

    /// The draw of the image's variant for the display scale, its rect left for the caller.
    package func _tileDraw(environment: EnvironmentValues, scale: CGFloat) -> ImageDraw? {
        let resource: CatalogImage?
        switch image.source {
        case .named(let name): resource = environment.assetCatalog.image(named: name)
        case .url(let url, let pixelSize, let fileScale):
            resource = CatalogImage(name: url, variants: [ImageVariant(file: url, scale: fileScale, pixelWidth: Int(pixelSize.width), pixelHeight: Int(pixelSize.height))])
        default: resource = nil
        }
        guard let resource, let variant = resource.variant(scale: scale, scheme: environment.colorScheme, idiom: environment.assetIdiom) else { return nil }
        var draw = ImageDraw(file: variant.file, scale: variant.scale, pixelSize: CGSize(width: variant.pixelWidth, height: variant.pixelHeight), rect: .zero)
        if image.renderingMode == .template || (image.renderingMode == nil && resource.isTemplate) {
            draw.tint = (environment.foregroundColor ?? .primary).resolve(in: environment)
        }
        return draw
    }
}
