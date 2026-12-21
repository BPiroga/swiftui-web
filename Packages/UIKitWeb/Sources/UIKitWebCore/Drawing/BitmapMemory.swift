// Caller memory a bitmap context paints into (Docs/elements/UIKit/Drawing.md, "CGImage"):
// `CGContext(data:width:height:bitsPerComponent:bytesPerRow:space:bitmapInfo:)` given a buffer.
// Image code wraps pixels it computed in a context to take `makeImage()`, or draws an image
// into a buffer to read its pixels back (OscarWeather's radar smoothing). Pixels are kept in
// the buffer's own layout; what the context paints is composited into them premultiplied.

/// A caller's pixel buffer and its layout. Sendable so that a context can be made over it
/// from any isolation; like a CoreGraphics bitmap context's buffer, the caller keeps it alive
/// and uses it from one thread at a time.
struct _BitmapMemory: @unchecked Sendable {
    let base: UnsafeMutableRawPointer
    let width: Int
    let height: Int
    let bytesPerRow: Int
    /// 1 for an 8-bit grey or alpha-only pixel, else 4.
    let bytesPerPixel: Int
    /// CoreGraphics's alpha info (`CGImageAlphaInfo`'s raw value).
    let alpha: UInt32
    /// The layout as given (`CGBitmapInfo`'s raw value).
    let bitmapInfo: UInt32
    /// Whether a 4-byte pixel is stored with its bytes reversed (32-bit little-endian order).
    let reversed: Bool

    private static let premultipliedLast: UInt32 = 1, premultipliedFirst: UInt32 = 2
    private static let none: UInt32 = 0, noneSkipLast: UInt32 = 5, noneSkipFirst: UInt32 = 6, alphaOnly: UInt32 = 7

    /// The memory, or nil for a layout CoreGraphics's bitmap contexts do not take either:
    /// 8-bit components only, RGB with premultiplied or skipped alpha, grey with no alpha, or
    /// alpha alone. A `bytesPerRow` of 0 is worked out from the width.
    init?(base: UnsafeMutableRawPointer, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int,
          bitmapInfo: UInt32, components: Int) {
        let alpha = bitmapInfo & 0x1F
        guard bitsPerComponent == 8, width > 0, height > 0 else { return nil }
        let size: Int
        switch (components, alpha) {
        case (_, Self.alphaOnly), (1, Self.none): size = 1
        case (3, Self.premultipliedLast), (3, Self.premultipliedFirst), (3, Self.noneSkipLast), (3, Self.noneSkipFirst): size = 4
        default: return nil
        }
        let row = bytesPerRow == 0 ? width * size : bytesPerRow
        guard row >= width * size else { return nil }
        self.base = base
        self.width = width
        self.height = height
        self.bytesPerRow = row
        bytesPerPixel = size
        self.alpha = alpha
        self.bitmapInfo = bitmapInfo
        let order = bitmapInfo & 0x7000
        reversed = size == 4 && order == 0x2000
    }

    private var alphaFirst: Bool { alpha == Self.premultipliedFirst || alpha == Self.noneSkipFirst }
    private var opaque: Bool { alpha == Self.noneSkipLast || alpha == Self.noneSkipFirst || alpha == Self.none }

    /// The premultiplied red, green, blue and alpha of the pixel at column `x` of row `y`
    /// (row 0 is the image's top).
    func pixel(x: Int, y: Int) -> (UInt8, UInt8, UInt8, UInt8) {
        let p = base.advanced(by: y * bytesPerRow + x * bytesPerPixel).assumingMemoryBound(to: UInt8.self)
        if bytesPerPixel == 1 {
            return alpha == Self.alphaOnly ? (0, 0, 0, p[0]) : (p[0], p[0], p[0], 255)
        }
        var b = (p[0], p[1], p[2], p[3])
        if reversed { b = (b.3, b.2, b.1, b.0) }
        let (r, g, bl, a) = alphaFirst ? (b.1, b.2, b.3, b.0) : (b.0, b.1, b.2, b.3)
        return opaque ? (r, g, bl, 255) : (r, g, bl, a)
    }

    /// Stores a premultiplied pixel in the memory's layout.
    func setPixel(x: Int, y: Int, _ value: (UInt8, UInt8, UInt8, UInt8)) {
        let p = base.advanced(by: y * bytesPerRow + x * bytesPerPixel).assumingMemoryBound(to: UInt8.self)
        let (r, g, b, a) = value
        if bytesPerPixel == 1 {
            if alpha == Self.alphaOnly {
                p[0] = a
            } else {
                // A grey context has no alpha: what was painted is over black (premultiplied).
                let level = (Int(r) * 299 + Int(g) * 587 + Int(b) * 114 + 500) / 1000
                p[0] = UInt8(min(255, level))
            }
            return
        }
        let stored: UInt8 = opaque ? 255 : a
        var out = alphaFirst ? (stored, r, g, b) : (r, g, b, stored)
        if reversed { out = (out.3, out.2, out.1, out.0) }
        p[0] = out.0; p[1] = out.1; p[2] = out.2; p[3] = out.3
    }

    /// Paints a premultiplied pixel over (or, with `copy`, in place of) the one at `x`, `y`.
    func composite(x: Int, y: Int, _ source: (UInt8, UInt8, UInt8, UInt8), copy: Bool) {
        guard !copy else { setPixel(x: x, y: y, source); return }
        if source.3 == 255 { setPixel(x: x, y: y, source); return }
        if source.3 == 0 && source.0 == 0 && source.1 == 0 && source.2 == 0 { return }
        let d = pixel(x: x, y: y)
        let keep = 255 - Int(source.3)
        func over(_ s: UInt8, _ d: UInt8) -> UInt8 { UInt8(min(255, Int(s) + (Int(d) * keep + 127) / 255)) }
        setPixel(x: x, y: y, (over(source.0, d.0), over(source.1, d.1), over(source.2, d.2), over(source.3, d.3)))
    }

    /// The device pixels a user-space rectangle covers through `transform` (columns and rows
    /// whose centres fall inside it, clamped to the memory), or nil when the transform turns
    /// or skews: only axis-aligned painting reaches memory.
    /// The paintable pixels after clipping to `path` (in device pixels, rows from the top of
    /// the memory) within an earlier clip: a pixel stays when its centre is inside the path by
    /// its fill rule and the earlier clip left it, as CoreGraphics intersects clips.
    func clipMask(_ path: Path, evenOdd: Bool, within previous: [Bool]?) -> [Bool] {
        var mask = [Bool](repeating: false, count: width * height)
        let bounds = path.boundingRect
        guard !bounds.isNull, !bounds.isEmpty else { return mask }
        let x0 = max(0, Int((bounds.minX - 0.5).rounded(.up))), x1 = min(width, Int((bounds.maxX - 0.5).rounded(.up)))
        let y0 = max(0, Int((bounds.minY - 0.5).rounded(.up))), y1 = min(height, Int((bounds.maxY - 0.5).rounded(.up)))
        guard x0 < x1, y0 < y1 else { return mask }
        for y in y0..<y1 {
            for x in x0..<x1 where previous?[y * width + x] ?? true {
                mask[y * width + x] = path.contains(CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5), eoFill: evenOdd)
            }
        }
        return mask
    }

    func pixelRange(of rect: CGRect, transform: CGAffineTransform) -> (columns: Range<Int>, rows: Range<Int>)? {
        guard transform.b == 0, transform.c == 0, !rect.isNull, !rect.isEmpty else { return nil }
        let device = rect.applying(transform).standardized
        let x0 = max(0, Int((device.minX - 0.5).rounded(.up))), x1 = min(width, Int((device.maxX - 0.5).rounded(.up)))
        let y0 = max(0, Int((device.minY - 0.5).rounded(.up))), y1 = min(height, Int((device.maxY - 0.5).rounded(.up)))
        guard x0 < x1, y0 < y1 else { return nil }
        return (x0..<x1, y0..<y1)
    }

    /// Fills a user-space rectangle with a colour (straight alpha), over what is there or, with
    /// `copy`, in its place (clearing).
    func fill(_ rect: CGRect, transform: CGAffineTransform, color: RGBA, copy: Bool, clip: [Bool]? = nil) {
        guard let range = pixelRange(of: rect, transform: transform) else { return }
        let a = max(0, min(1, color.alpha))
        func channel(_ v: Double) -> UInt8 { UInt8((max(0, min(1, v)) * a * 255).rounded()) }
        let source = (channel(color.red), channel(color.green), channel(color.blue), UInt8((a * 255).rounded()))
        for y in range.rows {
            for x in range.columns where clip?[y * width + x] ?? true { composite(x: x, y: y, source, copy: copy) }
        }
    }

    /// The memory's pixels, premultiplied RGBA from the top row.
    func premultipliedPixels() -> [UInt8] {
        var out = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let p = pixel(x: x, y: y), i = (y * width + x) * 4
                out[i] = p.0; out[i + 1] = p.1; out[i + 2] = p.2; out[i + 3] = p.3
            }
        }
        return out
    }
}
