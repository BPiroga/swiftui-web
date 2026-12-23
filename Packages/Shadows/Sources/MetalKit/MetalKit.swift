// MetalKit on the web (OldOS's camera iris): `MTKView`, the view an app draws into with Metal,
// and its delegate. A page has no Metal device (the Metal shadow's `MTLCreateSystemDefaultDevice()`
// is nil), so the view never has a drawable or a render pass descriptor and its delegate's
// `draw(in:)` runs only when the app calls `draw()`; apps guard on both before they encode, as
// they do on a Mac without a Metal-capable GPU. The view's drawable size follows its bounds at the
// screen's scale when `autoResizeDrawable` is on, and the delegate hears each change. It lives in
// Shadows beside Metal, which it re-exports as Apple's does.
#if os(WASI)
@_exported import Metal
import CoreGraphics
import UIKitWebCore

/// The methods a Metal view calls to have its contents drawn.
@MainActor public protocol MTKViewDelegate: AnyObject {
    /// The view's drawable is about to change size.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize)
    /// The view asks for its contents to be drawn.
    func draw(in view: MTKView)
}

/// A view that draws with Metal: on the web, one with no device and so nothing to draw into.
@MainActor open class MTKView: UIView {
    /// The device that draws the view's contents.
    open var device: (any MTLDevice)?
    open weak var delegate: (any MTKViewDelegate)?

    public init(frame frameRect: CGRect, device: (any MTLDevice)?) {
        self.device = device
        super.init(frame: frameRect)
        updateDrawableSize()
    }

    public convenience override init(frame: CGRect) {
        self.init(frame: frame, device: nil)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    // MARK: Drawables

    /// The drawable to present this frame: none without a device.
    open var currentDrawable: (any MTLDrawable)? { nil }
    /// The render pass that draws into the current drawable: none without one.
    open var currentRenderPassDescriptor: MTLRenderPassDescriptor? { nil }
    /// The texture the multisampled pass resolves from: none without a device.
    open var multisampleColorTexture: (any MTLTexture)? { nil }
    open var depthStencilTexture: (any MTLTexture)? { nil }

    open var colorPixelFormat: MTLPixelFormat = .bgra8Unorm
    open var depthStencilPixelFormat: MTLPixelFormat = .invalid
    open var depthStencilAttachmentTextureUsage: MTLTextureUsage = .renderTarget
    open var multisampleColorAttachmentTextureUsage: MTLTextureUsage = .renderTarget
    open var sampleCount = 1
    open var clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    open var clearDepth: Double = 1
    open var clearStencil: UInt32 = 0
    open var framebufferOnly = true
    open var presentsWithTransaction = false

    // MARK: Drawing

    /// How often the view asks to be drawn while it isn't paused.
    open var preferredFramesPerSecond = 60
    open var isPaused = false
    open var enableSetNeedsDisplay = false

    /// Asks the delegate to draw, or `draw(_:)` when the view has none.
    open func draw() {
        if let delegate { delegate.draw(in: self) } else { draw(bounds) }
    }

    open func releaseDrawables() {}

    // MARK: Size

    /// Whether the drawable follows the view's size; when it doesn't, the app sets it.
    open var autoResizeDrawable = true

    /// The drawable's size in pixels.
    open var drawableSize: CGSize = .zero {
        didSet {
            guard drawableSize != oldValue else { return }
            delegate?.mtkView(self, drawableSizeWillChange: drawableSize)
        }
    }

    /// The largest drawable the view makes: any, as there is none.
    open var preferredDrawableSize: CGSize { drawableSize }

    open override func layoutSubviews() {
        super.layoutSubviews()
        updateDrawableSize()
    }

    private func updateDrawableSize() {
        guard autoResizeDrawable else { return }
        let scale = layer.contentsScale
        drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    }
}
#endif
