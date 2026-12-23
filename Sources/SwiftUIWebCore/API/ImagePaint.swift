#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A shape style that fills a shape by repeating an image: the tiles start at the shape's
/// top-leading corner, each the image's point size times `scale`. Catalog and loaded images
/// tile as files; symbols and drawn images tile as commands (up to 4,096 tiles). A `sourceRect` repeats that part of the image,
/// the tiles starting at its offset from the corner (`paint/image-paint`), up to 4,096 times; a
/// larger fill tiles the whole image (approximate). Text under it takes the foreground colour.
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

    /// The image's `sourceRect` tiled over `extent`, clipped to `clip`. As SwiftUI tiles
    /// (`paint/image-paint`): the image's own corner sits at the bounds' origin, so the tiles
    /// start at the source rectangle's offset from it; a tile is the rectangle's size of the
    /// scaled image, and a rectangle reaching past the image shows the part inside it stretched
    /// over the whole tile.
    @MainActor package func _paint(clip: Path, eoFill: Bool, extent: CGRect, bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let source = sourceRect.standardized
        let inside = source.intersection(unit)
        guard self.scale > 0, !extent.isNull, !inside.isNull, inside.width > 0, inside.height > 0 else { return }
        let file = _tileDraw(environment: environment, scale: scale)
        let drawn = file == nil ? _drawnTile(environment: environment, scale: scale) : nil
        guard file != nil || drawn != nil else { return }
        var draw = file ?? ImageDraw(file: "", scale: 1, pixelSize: drawn?.size ?? .zero, rect: .zero)
        // The whole image at this paint's scale, and one tile: the source rect's size of it.
        let iw = draw.pixelSize.width / draw.scale * self.scale, ih = draw.pixelSize.height / draw.scale * self.scale
        let w = iw * source.width, h = ih * source.height
        guard w > 0, h > 0 else { return }
        let firstX = bounds.minX + source.minX * iw, firstY = bounds.minY + source.minY * ih
        let x = firstX + ((extent.minX - firstX) / w).rounded(.down) * w
        let y = firstY + ((extent.minY - firstY) / h).rounded(.down) * h
        let columns = ((extent.maxX - x) / w).rounded(.up), rows = ((extent.maxY - y) / h).rounded(.up)
        // A symbol or a drawn image is commands, not a file: every tile replays them (none past
        // 4,096 tiles).
        guard drawn == nil || columns * rows <= 4096 else { return }
        // The painters tile at pixelSize / scale points, so the paint's scale divides the file's.
        draw.scale /= self.scale
        list.append(.save)
        list.append(.clipPath(clip, eoFill: eoFill))
        if drawn == nil, source == unit || columns * rows > 4096 {
            let x = bounds.minX + ((extent.minX - bounds.minX) / iw).rounded(.down) * iw
            let y = bounds.minY + ((extent.minY - bounds.minY) / ih).rounded(.down) * ih
            draw.rect = CGRect(x: x, y: y, width: ((extent.maxX - x) / iw).rounded(.up) * iw, height: ((extent.maxY - y) / ih).rounded(.up) * ih)
            draw.tiles = true
            list.append(.drawImage(draw))
        } else {
            // The painters tile whole images only, so each tile is the whole image behind the
            // tile's clip, stretched so the part of the source inside the image fills the tile.
            let dw = w / inside.width, dh = h / inside.height
            for row in 0..<Int(rows) {
                for column in 0..<Int(columns) {
                    let cell = CGRect(x: x + CGFloat(column) * w, y: y + CGFloat(row) * h, width: w, height: h)
                    draw.rect = CGRect(x: cell.minX - inside.minX * dw, y: cell.minY - inside.minY * dh, width: dw, height: dh)
                    list.append(.save)
                    list.append(.clipRect(cell))
                    if let drawn { list.commands.append(contentsOf: drawn.commands(draw.rect)) } else { list.append(.drawImage(draw)) }
                    list.append(.restore)
                }
            }
        }
        list.append(.restore)
    }

    /// A tile that is drawn by commands: a symbol's stand-in glyph, a recorded drawing, or an
    /// `Image(size:renderer:)` (its closure run once per paint, with the host's text engine). Measured
    /// (`paint/image-paint-symbols`): a symbol's tile is its glyph's own box, smaller than its
    /// layout size (`star.fill` at 13 pt: 14.5 × 14 against 16.5 × 16; at 26 pt 28.5 × 27.5
    /// against 33.5 × 32.5; at the small scale 11.5 × 11 against 13.5 × 13), in the foreground
    /// colour, at the environment's font and image scale, whatever its rendering mode. The
    /// stand-ins have no such box, so the tile is 86 % of the layout size on the half point
    /// (within half a point for the star).
    @MainActor package func _drawnTile(environment: EnvironmentValues, scale: CGFloat) -> (size: CGSize, commands: (CGRect) -> [DisplayCommand])? {
        let foreground = (environment.foregroundColor ?? .primary).resolve(in: environment)
        switch image.source {
        case .system(let base):
            let font = environment._resolvedFont
            let legacy = environment.platformProfile.isIOS
            func measure(_ name: String) -> SystemSymbolMetrics.Size? {
                SystemSymbolMetrics.size(named: name, pointSize: font.size, weight: font.weight, scale: environment.imageScale, legacy: legacy)
            }
            let candidates = environment.symbolVariants.names(for: base)
            guard let name = candidates.first(where: { SystemSymbolGlyphs.glyph(named: $0) != nil && measure($0) != nil }) ?? candidates.first(where: { SystemSymbolGlyphs.glyph(named: $0) != nil }),
                  let glyph = SystemSymbolGlyphs.glyph(named: name), let layout = measure(name) ?? measure("star") else { return nil }
            func box(_ length: CGFloat) -> CGFloat { (length * 0.86 * 2).rounded() / 2 }
            let weight = font.weight.value
            return (CGSize(width: box(layout.width), height: box(layout.height)), { rect in
                var tile = DisplayList()
                _SymbolPainter.paint((glyph: glyph.0, outline: glyph.1), in: rect, weight: weight, color: foreground, into: &tile)
                return tile.commands
            })
        case .drawing(let drawing):
            guard drawing.size.width > 0, drawing.size.height > 0, !drawing.commands.isEmpty else { return nil }
            let tint: RGBA? = image.renderingMode == .template ? foreground : nil
            return (drawing.size, { rect in drawing.commands(in: rect, tint: tint) })
        case .renderer(let renderer):
            guard renderer.size.width > 0, renderer.size.height > 0 else { return nil }
            let recorder = _GraphicsRecorder(environment: environment, textEngine: Runtime.hostTextEngine ?? ZeroTextEngine(), scale: scale)
            var graphics = GraphicsContext(recorder: recorder)
            renderer.draw(&graphics)
            guard !recorder.list.commands.isEmpty else { return nil }
            let drawing = _ImageDrawing(commands: recorder.list.commands, size: renderer.size, scale: scale)
            let tint: RGBA? = image.renderingMode == .template ? foreground : nil
            return (renderer.size, { rect in drawing.commands(in: rect, tint: tint) })
        default:
            return nil
        }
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
