// A recording context and CGImages where CGImage is WebGraphics's (wasm and Linux; Apple
// platforms keep CoreGraphics's), Docs/elements/UIKit/Drawing.md, "CGImage": an image drawn
// into a context the way CoreGraphics draws it (its first row at the rectangle's maximum y,
// which code that flips the context first, as image code does, sees upright), and what an
// image context has drawn so far as a CGImage. A context reports the pixel size of the image
// it draws; it holds no pixels, so `data` is nil, unless it was made over caller memory
// (BitmapMemory.swift), which bitmap images are then drawn into. A layer's `contents` CGImage
// is painted here too, placed by its gravity.

#if !canImport(CoreGraphics) || os(WASI)
extension UIGraphicsRecordingContext {
    /// Draws `image` scaled into `rect`, flipped as CoreGraphics draws it.
    public func draw(_ image: CGImage, in rect: CGRect) {
        if let bitmapMemory { paint(image, in: rect, into: bitmapMemory); return }
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.minY + rect.maxY)
        let local: [DisplayCommand] = [.save, .concat(flip)] + image._commands(in: rect) + [.restore]
        let opacity = Double(currentAlpha)
        record(opacity < 1 ? [.beginGroup(opacity: opacity)] + local + [.endGroup] : local, bounds: rect)
    }

    /// Draws `image` into `rect`; tiling is drawn as one image scaled into the rectangle.
    public func draw(_ image: CGImage, in rect: CGRect, byTiling: Bool) { draw(image, in: rect) }

    /// Clips what follows, until the state is restored, to `mask` scaled into `rect` (placed as
    /// `draw(_:in:)` places an image), and nothing shows outside `rect` (KeyboardToolbar's picker
    /// background). An opaque bitmap, as CoreGraphics's grey masks are, masks by its grey levels
    /// (white paints, black blocks); an image with transparency masks by its alpha.
    public func clip(to rect: CGRect, mask: CGImage) {
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.minY + rect.maxY)
        let levels = mask._greyLevelsAsAlpha() ?? mask
        clip(toMask: [.save, .concat(flip)] + levels._commands(in: rect) + [.restore], bounds: rect)
    }

    /// Draws a bitmap image into caller memory, as CoreGraphics draws it: its first row at the
    /// rectangle's maximum y, each covered pixel sampling the image (bilinearly when it
    /// interpolates) and composited over what is there at the current alpha. An image whose
    /// pixels only the browser decodes (an image file, a recording) is not drawn into memory.
    private func paint(_ image: CGImage, in rect: CGRect, into memory: _BitmapMemory) {
        guard case .bitmap(let bitmap) = image._content, image.width > 0, image.height > 0,
              rect.width > 0, rect.height > 0 else { return }
        let transform = currentTransform
        guard let range = memory.pixelRange(of: rect, transform: transform) else { return }
        let w = image.width, h = image.height
        let cropX = Int(image._crop.minX), cropY = Int(image._crop.minY)
        let pixels = bitmap.pixels, rowLength = bitmap.width
        let inverse = transform.inverted()
        let opacity = max(0, min(1, Double(currentAlpha)))
        let clip = memoryClip
        typealias Texel = (Double, Double, Double, Double)
        func texel(_ x: Int, _ y: Int) -> Texel {
            let i = ((min(max(y, 0), h - 1) + cropY) * rowLength + min(max(x, 0), w - 1) + cropX) * 4
            return (Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2]), Double(pixels[i + 3]))
        }
        func mix(_ p: Texel, _ q: Texel, _ t: Double) -> Texel {
            (p.0 + (q.0 - p.0) * t, p.1 + (q.1 - p.1) * t, p.2 + (q.2 - p.2) * t, p.3 + (q.3 - p.3) * t)
        }
        func byte(_ v: Double) -> UInt8 { UInt8(max(0, min(255, (v * opacity).rounded()))) }
        for py in range.rows {
            for px in range.columns where clip?[py * memory.width + px] ?? true {
                let user = CGPoint(x: CGFloat(px) + 0.5, y: CGFloat(py) + 0.5).applying(inverse)
                let u = Double((user.x - rect.minX) / rect.width) * Double(w)
                let v = Double((rect.maxY - user.y) / rect.height) * Double(h)
                let sample: Texel
                if image.shouldInterpolate {
                    let fx = u - 0.5, fy = v - 0.5
                    let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down))
                    let tx = fx - Double(x0), ty = fy - Double(y0)
                    sample = mix(mix(texel(x0, y0), texel(x0 + 1, y0), tx), mix(texel(x0, y0 + 1), texel(x0 + 1, y0 + 1), tx), ty)
                } else {
                    sample = texel(Int(u.rounded(.down)), Int(v.rounded(.down)))
                }
                memory.composite(x: px, y: py, (byte(sample.0), byte(sample.1), byte(sample.2), byte(sample.3)), copy: false)
            }
        }
    }

    /// What the image context has drawn so far as an image; nil for a view's context. A
    /// context over caller memory answers the memory's pixels.
    public func makeImage() -> CGImage? {
        if let bitmapMemory {
            return CGImage(_content: .bitmap(DisplayBitmap(width: bitmapMemory.width, height: bitmapMemory.height,
                                                           pixels: bitmapMemory.premultipliedPixels())))
        }
        guard let canvasSize, canvasSize.width > 0, canvasSize.height > 0 else { return nil }
        return CGImage(_content: .recording(closedCommands, size: canvasSize, scale: scale))
    }

    /// The image's size in pixels (0 for a view's context).
    public var width: Int { Int(((canvasSize?.width ?? 0) * scale).rounded()) }
    public var height: Int { Int(((canvasSize?.height ?? 0) * scale).rounded()) }
    public var bitsPerComponent: Int { 8 }
    public var bitsPerPixel: Int { (bitmapMemory?.bytesPerPixel ?? 4) * 8 }
    public var bytesPerRow: Int { bitmapMemory?.bytesPerRow ?? width * 4 }
    /// The caller's memory a context was made over; otherwise nil, as no pixels are held (the
    /// painters make them).
    public var data: UnsafeMutableRawPointer? { bitmapMemory?.base }
    public var colorSpace: CGColorSpace? {
        bitmapMemory?.bytesPerPixel == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
    }
    public var bitmapInfo: CGBitmapInfo { bitmapMemory.map { CGBitmapInfo(rawValue: $0.bitmapInfo) } ?? CGBitmapInfo(alphaInfo: .premultipliedLast) }
    public var alphaInfo: CGImageAlphaInfo { bitmapMemory.flatMap { CGImageAlphaInfo(rawValue: $0.alpha) } ?? .premultipliedLast }

    /// Resampling quality: images are drawn smoothly whatever is asked.
    public var interpolationQuality: CGInterpolationQuality {
        get { .default }
        set {}
    }
}

extension CALayer {
    /// Paints `contents` when it is a CGImage, in the layer's rectangle `rect` (absolute): its
    /// `contentsRect` part, placed by `contentsGravity` at `contentsScale` pixels per point.
    /// Whether contents were painted (they then stand in for the view's own content).
    func paintContents(into list: inout DisplayList, in rect: CGRect) -> Bool {
        guard let contents else { return false }
        guard let image = contents as? CGImage else { return false }
        var shown = image
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        if contentsRect != unit {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let part = contentsRect.intersection(unit)
            guard !part.isNull, let cropped = image.cropping(to: CGRect(x: part.minX * w, y: part.minY * h, width: part.width * w, height: part.height * h)) else { return true }
            shown = cropped
        }
        let scale = contentsScale > 0 ? contentsScale : 1
        let natural = CGSize(width: CGFloat(shown.width) / scale, height: CGFloat(shown.height) / scale)
        for command in shown._commands(in: Self.contentsFrame(contentsGravity, natural: natural, in: rect)) { list.append(command) }
        return true
    }

    /// Where an image of `natural` size sits in `r` for `gravity`. Core Animation's y axis
    /// points up, so on iOS the "top" gravities place the image at the layer's bottom edge and
    /// the "bottom" ones at its top, which is kept here.
    static func contentsFrame(_ gravity: CALayerContentsGravity, natural s: CGSize, in r: CGRect) -> CGRect {
        switch gravity {
        case .resize:
            return r
        case .resizeAspect, .resizeAspectFill:
            guard s.width > 0, s.height > 0 else { return r }
            let k = gravity == .resizeAspect ? min(r.width / s.width, r.height / s.height) : max(r.width / s.width, r.height / s.height)
            return CGRect(x: r.midX - s.width * k / 2, y: r.midY - s.height * k / 2, width: s.width * k, height: s.height * k)
        default:
            let name = gravity.rawValue
            var x = r.midX - s.width / 2, y = r.midY - s.height / 2
            if name == "left" || name.hasSuffix("Left") { x = r.minX }
            if name == "right" || name.hasSuffix("Right") { x = r.maxX - s.width }
            if name.hasPrefix("top") { y = r.maxY - s.height }
            if name.hasPrefix("bottom") { y = r.minY }
            return CGRect(x: x, y: y, width: s.width, height: s.height)
        }
    }
}
#endif
