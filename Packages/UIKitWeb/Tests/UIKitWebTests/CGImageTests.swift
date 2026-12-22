// CGImage where it is WebGraphics's (Images/CGImage.swift, Images/ImageFiles.swift and
// UIKitWebCore's UIImageCG.swift and CGImageDrawing.swift): image file headers (PNG, JPEG with
// its EXIF orientation, animated GIF, WebP), the PNG encoder, CGImages from pixels, crops,
// UIImage's cgImage and orientations, drawing a CGImage into a context, an image context's
// makeImage, and a layer's CGImage contents. Apple's platforms keep CoreGraphics's CGImage.
#if !canImport(CoreGraphics) || os(WASI)
import Testing
import UIKit
@testable import UIKitWebCore
import WebGraphics
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@Suite @MainActor struct CGImageTests {
    /// A JPEG of 300 × 200 pixels whose EXIF orientation (6) turns it a quarter clockwise.
    static let turnedJPEG: [UInt8] = {
        var b: [UInt8] = [0xFF, 0xD8]
        // APP1 "Exif\0\0", then a big-endian TIFF block with one directory entry.
        let tiff: [UInt8] = [0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08,
                             0x00, 0x01, 0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x06, 0x00, 0x00,
                             0x00, 0x00, 0x00, 0x00]
        let app1 = Array("Exif".utf8) + [0, 0] + tiff
        b += [0xFF, 0xE1, UInt8((app1.count + 2) >> 8), UInt8((app1.count + 2) & 0xFF)] + app1
        b += [0xFF, 0xC0, 0x00, 0x11, 0x08, 0x00, 0xC8, 0x01, 0x2C, 0x03, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        return b
    }()

    /// A two-frame GIF89a of 3 × 2 pixels: 0.1 s then 0.05 s, looping forever.
    static let animatedGIF: [UInt8] = {
        var b = Array("GIF89a".utf8) + [3, 0, 2, 0, 0x00, 0, 0]
        b += [0x21, 0xFF, 0x0B] + Array("NETSCAPE2.0".utf8) + [0x03, 0x01, 0x00, 0x00, 0x00]
        for delay: UInt8 in [10, 5] {
            b += [0x21, 0xF9, 0x04, 0x00, delay, 0x00, 0x00, 0x00]
            b += [0x2C, 0, 0, 0, 0, 3, 0, 2, 0, 0x00, 0x02, 0x00]
        }
        return b + [0x3B]
    }()

    @Test func imageFileHeaders() throws {
        let png = _PNGEncoder.encode(width: 5, height: 3, rgba: [UInt8](repeating: 255, count: 60))
        let pngInfo = try #require(_ImageFileInfo(png))
        #expect(pngInfo.kind == .png && pngInfo.pixelWidth == 5 && pngInfo.pixelHeight == 3 && pngInfo.frameCount == 1)
        #expect(_ImageFileInfo.kind(of: png) == .png && _ImageFileInfo.kind(of: Self.turnedJPEG) == .jpeg)

        let jpeg = try #require(_ImageFileInfo(Self.turnedJPEG))
        #expect(jpeg.kind == .jpeg && jpeg.pixelWidth == 300 && jpeg.pixelHeight == 200 && jpeg.orientation == 6)
        #expect(jpeg.uprightPixelSize.width == 200 && jpeg.uprightPixelSize.height == 300)

        let gif = try #require(_ImageFileInfo(Self.animatedGIF))
        #expect(gif.kind == .gif && gif.pixelWidth == 3 && gif.pixelHeight == 2)
        #expect(gif.frameCount == 2 && gif.frameDelays == [0.1, 0.05] && gif.loopCount == 0)
        #expect(gif.kind.typeIdentifier == "com.compuserve.gif" && gif.kind.mimeType == "image/gif")

        // A lossless WebP: RIFF, then a VP8L chunk whose 14-bit fields hold width and height less one.
        let bits: UInt32 = UInt32(64 - 1) | UInt32(48 - 1) << 14
        var webp = Array("RIFF".utf8) + [0, 0, 0, 0] + Array("WEBP".utf8) + Array("VP8L".utf8) + [10, 0, 0, 0, 0x2F]
        webp += [UInt8(bits & 0xFF), UInt8((bits >> 8) & 0xFF), UInt8((bits >> 16) & 0xFF), UInt8(bits >> 24)]
        webp += [0, 0, 0, 0, 0, 0]
        let webpInfo = try #require(_ImageFileInfo(webp))
        #expect(webpInfo.kind == .webp && webpInfo.pixelWidth == 64 && webpInfo.pixelHeight == 48)
        #expect(_ImageFileInfo([1, 2, 3]) == nil)
    }

    @Test func pngEncoderStoresStraightAlphaRows() {
        // Opaque red, then blue at half alpha (premultiplied 128 → straight 255).
        let png = _PNGEncoder.encode(width: 2, height: 1, rgba: [255, 0, 0, 255, 0, 0, 128, 128])
        #expect(Array(png.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let row: [UInt8] = [0, 255, 0, 0, 255, 0, 0, 255, 128]
        #expect(png.indices.contains { start in start + row.count <= png.count && Array(png[start..<(start + row.count)]) == row })
        #expect(Array(png.suffix(12).prefix(8)) == [0, 0, 0, 0] + Array("IEND".utf8))
        #expect(Array(png.suffix(4)) == [0xAE, 0x42, 0x60, 0x82])   // IEND's CRC
    }

    @Test func imagesFromPixelsAndCrops() throws {
        // 2 × 2 BGRA (little-endian, alpha first): red, green / blue, clear.
        let bgra: [UInt8] = [0, 0, 255, 255, 0, 255, 0, 255, 255, 0, 0, 255, 0, 0, 0, 0]
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        let provider = try #require(CGDataProvider(data: Data(bgra)))
        let image = try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info,
                                         provider: provider,
                                         decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        #expect(image.width == 2 && image.height == 2 && image.bytesPerRow == 8 && image.alphaInfo == .premultipliedLast)
        #expect(image.dataProvider?.data == Data([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 0, 0, 0, 0]))
        let right = try #require(image.cropping(to: CGRect(x: 1, y: 0, width: 5, height: 2)))
        #expect(right.width == 1 && right.height == 2 && right.dataProvider?.data == Data([0, 255, 0, 255, 0, 0, 0, 0]))
        #expect(image.cropping(to: CGRect(x: 4, y: 4, width: 2, height: 2)) == nil)
        let png = try #require(right._pngData)
        #expect(_ImageFileInfo(png)?.pixelWidth == 1 && _ImageFileInfo(png)?.pixelHeight == 2)
        // A cropped draw clips to the target and places the whole bitmap so the crop lands on it.
        let commands = right._commands(in: CGRect(x: 10, y: 10, width: 10, height: 20))
        #expect(commands.contains(.clipRect(CGRect(x: 10, y: 10, width: 10, height: 20))))
        #expect(commands.contains { if case .drawBitmap(_, let rect) = $0 { return rect == CGRect(x: 0, y: 10, width: 20, height: 20) } else { return false } })
    }

    @Test func uiImagesAndTheirCGImages() throws {
        let pixels = try #require(CGDataProvider(data: Data([255, 0, 0, 255, 0, 0, 255, 255])))
        let wide = try #require(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                        provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        let upright = UIImage(cgImage: wide)
        #expect(upright.size == CGSize(width: 2, height: 1) && upright.cgImage === wide)
        #expect(upright.pngData().flatMap { _ImageFileInfo($0) }?.pixelWidth == 2)
        let turned = UIImage(cgImage: wide, scale: 2, orientation: .right)
        #expect(turned.size == CGSize(width: 0.5, height: 1) && turned.imageOrientation == .right && turned.cgImage === wide)

        // An image from a turned JPEG shows upright, and its CGImage is the file's.
        let jpeg = try #require(UIImage(data: Data(Self.turnedJPEG)))
        #expect(jpeg.size == CGSize(width: 200, height: 300))
        let fromFile = try #require(jpeg.cgImage)
        #expect(fromFile.width == 200 && fromFile.height == 300 && fromFile.utType == "public.jpeg" && fromFile._fileData == Data(Self.turnedJPEG))

        // Orientations map the unturned pixels' corners onto the shown image's.
        let size = CGSize(width: 4, height: 2)
        #expect(CGPoint(x: 0, y: 0).applying(UIImage.Orientation.right.transform(for: size)) == CGPoint(x: 2, y: 0))
        #expect(CGPoint(x: 4, y: 0).applying(UIImage.Orientation.right.transform(for: size)) == CGPoint(x: 2, y: 4))
        #expect(CGPoint(x: 0, y: 0).applying(UIImage.Orientation.left.transform(for: size)) == CGPoint(x: 0, y: 4))
        #expect(CGPoint(x: 4, y: 2).applying(UIImage.Orientation.down.transform(for: size)) == CGPoint(x: 0, y: 0))
    }

    @Test func contextsDrawAndMakeImages() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3), format: format)
        var made: CGImage?
        let pixels = try #require(CGDataProvider(data: Data([0, 0, 255, 255])))
        let dot = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                       provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        _ = renderer.image { context in
            let cg = context.cgContext
            #expect(cg.width == 8 && cg.height == 6 && cg.data == nil)
            cg.draw(dot, in: CGRect(x: 1, y: 1, width: 2, height: 1))
            made = cg.makeImage()
        }
        let image = try #require(made)
        #expect(image.width == 8 && image.height == 6)
        guard case .recording(let commands, let size, let scale) = image._content else { Issue.record("not a recording"); return }
        #expect(size == CGSize(width: 4, height: 3) && scale == 2)
        // CoreGraphics draws an image's first row at the rectangle's maximum y: the draw is flipped about it.
        #expect(commands.contains(.concat(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 3))))
        #expect(commands.contains { if case .drawBitmap(_, let rect) = $0 { return rect == CGRect(x: 1, y: 1, width: 2, height: 1) } else { return false } })
    }

    /// `clip(to:mask:)` (KeyboardToolbar): what follows draws through the mask image placed in
    /// the rectangle, until the state is restored.
    @Test func aMaskImageClipsWhatFollows() throws {
        let ctx = try #require(UIGraphicsRecordingContext(data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let pixels = try #require(CGDataProvider(data: Data([0, 0, 0, 255])))
        let mask = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                        provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 2, y: 2, width: 4, height: 4), mask: mask)
        ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        ctx.restoreGState()
        ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        let image = try #require(ctx.makeImage())
        guard case .recording(let commands, _, _) = image._content else { Issue.record("not a recording"); return }
        let begin = try #require(commands.firstIndex { if case .beginMask = $0 { return true } else { return false } })
        let masked = try #require(commands.firstIndex(of: .beginMasked))
        let end = try #require(commands[masked...].firstIndex(of: .endGroup))
        // The mask is the image, in the rectangle through the context's flip (y up from the bottom).
        guard case .beginMask(let bounds) = commands[begin] else { return }
        #expect(bounds == CGRect(x: 2, y: 4, width: 4, height: 4))
        #expect(commands[begin..<masked].contains { if case .drawBitmap = $0 { return true } else { return false } })
        // The big fill is inside the masked group; the small one comes after it.
        let fills = commands.indices.filter { if case .fillPath = commands[$0] { return true } else { return false } }
        #expect(fills.count == 2 && fills[0] > masked && fills[0] < end && fills[1] > end)
    }

    /// A grey mask, as CoreGraphics takes one (8 bits a pixel, no alpha): black blocks paint and
    /// white lets it through, so the mask drawn is those levels as alpha. An alpha-only image
    /// masks by its levels too.
    @Test func aGreyMaskMasksByItsLevels() throws {
        let levels = try #require(CGDataProvider(data: Data([0, 255])))
        let grey = try #require(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 2,
                                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(alphaInfo: .none),
                                        provider: levels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        #expect(grey.width == 2 && grey.height == 1)
        guard case .bitmap(let bitmap) = grey._content else { Issue.record("not a bitmap"); return }
        #expect(bitmap.pixels == [0, 0, 0, 255, 255, 255, 255, 255])
        let ctx = try #require(UIGraphicsRecordingContext(data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: 2, height: 1), mask: grey)
        ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        ctx.restoreGState()
        let image = try #require(ctx.makeImage())
        guard case .recording(let commands, _, _) = image._content else { Issue.record("not a recording"); return }
        let masked = try #require(commands.firstIndex(of: .beginMasked))
        let drawn = commands[..<masked].compactMap { command -> [UInt8]? in
            if case .drawBitmap(let bitmap, _) = command { return bitmap.pixels } else { return nil }
        }
        #expect(drawn == [[0, 0, 0, 0, 0, 0, 0, 255]])
        // An alpha-only image keeps its levels as alpha; an 8-bit colour image is not made.
        let alphaOnly = try #require(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 2,
                                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(alphaInfo: .alphaOnly),
                                             provider: levels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        guard case .bitmap(let alphaBitmap) = alphaOnly._content else { Issue.record("not a bitmap"); return }
        #expect(alphaBitmap.pixels == [0, 0, 0, 0, 0, 0, 0, 255])
        #expect(alphaOnly._greyLevelsAsAlpha() == nil)
        #expect(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 2,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .none),
                        provider: levels, decode: nil, shouldInterpolate: true, intent: .defaultIntent) == nil)
    }

    @Test func aRecordedImageDrawsOnlyWithinItsBounds() throws {
        let ctx = try #require(UIGraphicsRecordingContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.fill(CGRect(x: -1, y: -1, width: 4, height: 4))
        let image = try #require(ctx.makeImage())
        let rect = CGRect(x: 10, y: 10, width: 2, height: 2)
        let commands = image._commands(in: rect)
        #expect(commands.contains(.clipRect(rect)))
    }

    /// A bitmap context as CoreGraphics makes one (Nuke's decompression): pixels, y up from the
    /// bottom left, an image drawn into it comes out as `makeImage()`, and one with no pixels is
    /// not made. (Named by its class: `CGContext` is its name on wasm only, and these tests also
    /// run on Linux.)
    @Test func bitmapContextsDrawUpwardAndMakeImages() throws {
        let ctx = try #require(UIGraphicsRecordingContext(data: nil, width: 4, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        #expect(ctx.width == 4 && ctx.height == 3 && ctx.data == nil)
        #expect(ctx.ctm == CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 3))
        // The bottom row in CoreGraphics's space is the last row of the image.
        #expect(CGRect(x: 0, y: 0, width: 4, height: 1).applying(ctx.ctm) == CGRect(x: 0, y: 2, width: 4, height: 1))

        let pixels = try #require(CGDataProvider(data: Data([0, 0, 255, 255])))
        let dot = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                       provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        ctx.interpolationQuality = .high
        ctx.draw(dot, in: CGRect(x: 0, y: 0, width: 4, height: 3))
        let image = try #require(ctx.makeImage())
        #expect(image.width == 4 && image.height == 3)
        guard case .recording(let commands, let size, let scale) = image._content else { Issue.record("not a recording"); return }
        #expect(size == CGSize(width: 4, height: 3) && scale == 1)
        #expect(commands.contains { if case .drawBitmap = $0 { return true } else { return false } })

        let empty: UIGraphicsRecordingContext? = UIGraphicsRecordingContext(data: nil, width: 0, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0)
        let refusedEmpty = empty == nil
        #expect(refusedEmpty)
    }

    /// Makes a bitmap context over `raw` from a nonisolated function, as image code does inside
    /// `withUnsafeMutableBytes` (OscarWeather's radar smoothing, #554).
    nonisolated static func context(over raw: UnsafeMutableRawBufferPointer, width: Int, height: Int,
                                    bitmapInfo: UInt32 = CGImageAlphaInfo.premultipliedLast.rawValue,
                                    space: CGColorSpace = CGColorSpaceCreateDeviceRGB()) -> UIGraphicsRecordingContext? {
        UIGraphicsRecordingContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: 0, space: space, bitmapInfo: bitmapInfo)
    }

    /// A bitmap context over caller memory paints into that memory: its pixels come out as
    /// `makeImage()`, rectangles fill and clear from the bottom left (the memory's first row is
    /// the top), and a bitmap image draws in with its first row at the top.
    @Test func aBitmapContextOverCallerMemoryPaintsIntoIt() throws {
        let red: [UInt8] = [255, 0, 0, 255], green: [UInt8] = [0, 255, 0, 255], blue: [UInt8] = [0, 0, 255, 255]
        let clear: [UInt8] = [0, 0, 0, 0]
        var bytes = red + green + blue + clear
        let wrapped: [UInt8]? = try bytes.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 2, height: 2))
            #expect(ctx.data == raw.baseAddress && ctx.width == 2 && ctx.height == 2 && ctx.bytesPerRow == 8)
            guard case .bitmap(let bitmap) = try #require(ctx.makeImage())._content else { return nil }
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 2, height: 1))      // the bottom row
            ctx.clear(CGRect(x: 1, y: 0, width: 1, height: 2))     // the right column
            return bitmap.pixels
        }
        #expect(wrapped == red + green + blue + clear)
        let white: [UInt8] = [255, 255, 255, 255]
        #expect(bytes == red + clear + white + clear)

        // A 2 × 2 image drawn over 4 × 4 pixels, unsmoothed: each of its pixels covers a quarter,
        // its first row on top.
        let quarterPixels = try #require(CGDataProvider(data: Data(red + green + blue + white)))
        let quarters = try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
                                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                            provider: quarterPixels, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        var canvas = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try canvas.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 4, height: 4))
            ctx.draw(quarters, in: CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        func at(_ x: Int, _ y: Int) -> [UInt8] { Array(canvas[((y * 4 + x) * 4)..<((y * 4 + x) * 4 + 4)]) }
        #expect(at(0, 0) == red && at(1, 1) == red && at(3, 0) == green && at(0, 3) == blue && at(3, 3) == white)

        // At half alpha, over transparent pixels.
        var faint = [UInt8](repeating: 0, count: 4)
        try faint.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 1, height: 1))
            ctx.setAlpha(0.5)
            ctx.draw(quarters, in: CGRect(x: -1, y: 0, width: 2, height: 2))   // its white pixel lands here
        }
        #expect(faint == [128, 128, 128, 128])
    }

    /// Painting into caller memory keeps inside the clip: rectangles fill and clear, and
    /// images draw, only where a pixel's centre is inside every clip since the state was
    /// saved; restoring the state lifts the clip.
    @Test func callerMemoryPaintsInsideTheClip() throws {
        let red: [UInt8] = [255, 0, 0, 255], clear: [UInt8] = [0, 0, 0, 0]
        var bytes = [UInt8](repeating: 0, count: 2 * 2 * 4)
        try bytes.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 2, height: 2))
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 0, width: 1, height: 2))   // the left column
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            ctx.restoreGState()
        }
        #expect(bytes == red + clear + red + clear)

        // Clips intersect: the left column, then the bottom row, leave the bottom-left pixel.
        var corner = [UInt8](repeating: 0, count: 2 * 2 * 4)
        try corner.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 2, height: 2))
            ctx.clip(to: CGRect(x: 0, y: 0, width: 1, height: 2))
            ctx.clip(to: CGRect(x: 0, y: 0, width: 2, height: 1))
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        #expect(corner == clear + clear + red + clear)

        // An image drawn inside a clip to the right column.
        let pixels = try #require(CGDataProvider(data: Data(red + red + red + red)))
        let solid = try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                         provider: pixels, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        var drawn = [UInt8](repeating: 0, count: 2 * 2 * 4)
        try drawn.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 2, height: 2))
            ctx.clip(to: CGRect(x: 1, y: 0, width: 1, height: 2))
            ctx.draw(solid, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        #expect(drawn == clear + red + clear + red)
    }

    /// Paths and strokes paint into caller memory, antialiased: a triangle fills the pixels
    /// it covers and half of each pixel its diagonal halves; a stroke fills its outline; an
    /// even-odd ring leaves its hole; a rotated rectangle fills as a polygon.
    @Test func callerMemoryPaintsPathsAndStrokes() throws {
        func alphaAt(_ bytes: [UInt8], _ width: Int, _ x: Int, _ y: Int) -> UInt8 { bytes[(y * width + x) * 4 + 3] }

        // The triangle (0,0) (4,0) (0,4), bottom-left origin: in memory rows it is x ≤ y.
        var triangle = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try triangle.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 4, height: 4))
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.move(to: CGPoint(x: 0, y: 0))
            ctx.addLine(to: CGPoint(x: 4, y: 0))
            ctx.addLine(to: CGPoint(x: 0, y: 4))
            ctx.closePath()
            ctx.fillPath()
        }
        #expect(Array(triangle[((3 * 4 + 0) * 4)..<((3 * 4 + 0) * 4 + 4)]) == [255, 0, 0, 255])   // inside
        #expect(alphaAt(triangle, 4, 1, 2) == 255)
        #expect(alphaAt(triangle, 4, 2, 1) == 0 && alphaAt(triangle, 4, 3, 0) == 0)          // outside
        #expect(alphaAt(triangle, 4, 2, 2) == 128 && triangle[(2 * 4 + 2) * 4] == 128)       // half, premultiplied

        // A 2-wide horizontal stroke through the middle covers the two middle rows.
        var line = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try line.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 4, height: 4))
            ctx.setStrokeColor(red: 0, green: 0, blue: 1, alpha: 1)
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: 0, y: 2))
            ctx.addLine(to: CGPoint(x: 4, y: 2))
            ctx.strokePath()
        }
        #expect((0..<4).allSatisfy { alphaAt(line, 4, $0, 1) == 255 && alphaAt(line, 4, $0, 2) == 255 })
        #expect((0..<4).allSatisfy { alphaAt(line, 4, $0, 0) == 0 && alphaAt(line, 4, $0, 3) == 0 })

        // An even-odd ring: a 4 × 4 square around a 2 × 2 hole.
        var ring = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try ring.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 4, height: 4))
            ctx.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
            ctx.addRect(CGRect(x: 0, y: 0, width: 4, height: 4))
            ctx.addRect(CGRect(x: 1, y: 1, width: 2, height: 2))
            ctx.fillPath(using: .evenOdd)
        }
        #expect(alphaAt(ring, 4, 0, 0) == 255 && alphaAt(ring, 4, 3, 3) == 255)
        #expect(alphaAt(ring, 4, 1, 1) == 0 && alphaAt(ring, 4, 2, 2) == 0)

        // A rectangle turned a quarter turn about the centre lands on the same pixels.
        var turned = [UInt8](repeating: 0, count: 4 * 4 * 4)
        try turned.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 4, height: 4))
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.translateBy(x: 2, y: 2)
            ctx.rotate(by: .pi / 2)
            ctx.fill(CGRect(x: -2, y: -1, width: 4, height: 2))   // 4 wide, 2 tall, turned upright
        }
        #expect((0..<4).allSatisfy { alphaAt(turned, 4, 1, $0) == 255 && alphaAt(turned, 4, 2, $0) == 255 })
        #expect((0..<4).allSatisfy { alphaAt(turned, 4, 0, $0) == 0 && alphaAt(turned, 4, 3, $0) == 0 })

        // The line width is measured in user space: stretched along a horizontal line, the
        // stroke grows longer but not thicker (#951). Rows 7 and 8 in memory are y 8 down to 7.
        var stretched = [UInt8](repeating: 0, count: 32 * 16 * 4)
        try stretched.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 32, height: 16))
            ctx.setStrokeColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.scaleBy(x: 2, y: 1)
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: 4, y: 8))
            ctx.addLine(to: CGPoint(x: 12, y: 8))
            ctx.strokePath()
        }
        #expect((0..<16).filter { alphaAt(stretched, 32, 16, $0) != 0 } == [7, 8])
        #expect(alphaAt(stretched, 32, 8, 7) == 255 && alphaAt(stretched, 32, 23, 8) == 255)   // x 8 to 24
        #expect(alphaAt(stretched, 32, 7, 7) == 0 && alphaAt(stretched, 32, 24, 8) == 0)
    }

    /// Caller memory in CoreGraphics's other layouts: BGRA (32-bit little-endian, alpha first),
    /// skipped alpha, an 8-bit grey and an 8-bit alpha; straight alpha is refused, as
    /// CoreGraphics refuses it.
    @Test func callerMemoryKeepsItsLayout() throws {
        var bgra = [UInt8](repeating: 0, count: 4)
        try bgra.withUnsafeMutableBytes { raw in
            let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            let ctx = try #require(Self.context(over: raw, width: 1, height: 1, bitmapInfo: info))
            ctx.setFillColor(red: 1, green: 0.5, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard case .bitmap(let bitmap) = try #require(ctx.makeImage())._content else { Issue.record("not a bitmap"); return }
            #expect(bitmap.pixels == [255, 128, 0, 255])
        }
        #expect(bgra == [0, 128, 255, 255])

        var skipped = [UInt8](repeating: 0, count: 4)
        try skipped.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 1, height: 1, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        #expect(skipped == [0, 0, 255, 255])

        var grey: [UInt8] = [0, 0]
        try grey.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 2, height: 1, bitmapInfo: CGImageAlphaInfo.none.rawValue,
                                                space: CGColorSpaceCreateDeviceGray()))
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
        }
        #expect(grey == [0, 255])

        var mask: [UInt8] = [0]
        try mask.withUnsafeMutableBytes { raw in
            let ctx = try #require(Self.context(over: raw, width: 1, height: 1, bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue))
            ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.5)
            ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        #expect(mask == [128])

        var straight = [UInt8](repeating: 0, count: 4)
        let refused: Bool = straight.withUnsafeMutableBytes { raw in
            Self.context(over: raw, width: 1, height: 1, bitmapInfo: CGImageAlphaInfo.last.rawValue) == nil
        }
        #expect(refused)
    }

    @Test func layerContentsPaintByGravity() throws {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let png = _PNGEncoder.encode(width: 20, height: 10, rgba: [UInt8](repeating: 255, count: 800))
        let source = try #require(CGDataProvider(data: Data(png)))
        let file = try #require(CGImage(pngDataProviderSource: source, decode: nil,
                                        shouldInterpolate: true, intent: .defaultIntent))
        let view = UIView(frame: CGRect(x: 10, y: 20, width: 40, height: 40))
        view.layer.contents = file
        view.layer.contentsGravity = .resizeAspect
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = root
        window.makeKeyAndVisible()
        root.view.addSubview(view)
        scene.layout(in: CGSize(width: 320, height: 400))
        let draws = scene.render(scale: 2, background: false).commands.compactMap { command -> ImageDraw? in
            if case .drawImage(let draw) = command { return draw }
            return nil
        }
        #expect(draws.count == 1 && draws.first?.rect == CGRect(x: 10, y: 30, width: 40, height: 20))
        #expect(draws.first?.file.hasPrefix("data:image/png;base64,") == true)
        #expect(CALayer.contentsFrame(.center, natural: CGSize(width: 10, height: 10), in: CGRect(x: 0, y: 0, width: 40, height: 40))
                == CGRect(x: 15, y: 15, width: 10, height: 10))
    }
}
#endif
