# Canvas, GraphicsContext

Apple docs: [Canvas](https://developer.apple.com/documentation/swiftui/canvas),
[GraphicsContext](https://developer.apple.com/documentation/swiftui/graphicscontext).

## API surface

| API | Notes |
|---|---|
| `Canvas(opaque:colorMode:rendersAsynchronously:renderer:)`, with `symbols:` | implemented (the flags are stored; `rendersAsynchronously` changes nothing here); the `symbols` views are mounted under the canvas and resolved by tag (2026-10-04) |
| `GraphicsContext.fill(_:with:style:)`, `stroke(_:with:lineWidth:)`, `stroke(_:with:style:)` | implemented |
| `draw(Text, at:anchor:)`, `draw(Text, in:)`, `resolve(Text)`, `ResolvedText.measure(in:)`/`firstBaseline(in:)` | implemented (text uses the environment's font and colour; `draw(in:)` wraps at the rect's width from its top leading corner, as Apple does) |
| `transform`, `translateBy`, `scaleBy`, `rotate(by:)`, `concatenate` | implemented (paths are transformed before recording; text rotation uses the display list's new `concat` op) |
| `opacity`, `clip(to:style:options:)`, `clipBoundingRect`, `drawLayer` | implemented (`ClipOptions.inverse` ignored) |
| `blendMode` | implemented (2026-10-04): each operation composites in a `beginBlend` group over its bounds (`canvas/images`: yellow over cyan multiplied to green) |
| `Shading.color`, `.foreground`, `.backgroundStyle`, `.linearGradient`, `.radialGradient`, `.conicGradient`, `.style(_:)` | implemented (gradients since 2026-09-04, `Docs/elements/Gradient.md`) |
| `Shading.tiledImage(_:origin:sourceRect:scale:)` | implemented: a catalog image tiled from the origin at the scale across the path's bounds, clipped to the path; a `sourceRect` repeats that part of the image (2026-12-23, `canvas/tiled-source`, below) |
| `draw(Image, in:)`, `draw(Image, at:anchor:)`, `resolve(Image)`, `ResolvedImage` (`size`, `baseline`, `shading` as a tint) | implemented: the image's node (catalog images, symbol stand-ins, recordings) is laid out in the rect and painted through the context's transform, clips and effects |
| `resolveSymbol(id:)`, `ResolvedSymbol` (`size`), `draw(_ symbol, at:anchor:)`, `draw(_ symbol, in:)` | implemented: the tagged `symbols` child (a `ForEach` id stands in for a missing tag), painted at its ideal size or resized |
| `addFilter(_:options:)`, `Filter.blur`, `.shadow`, `.colorMatrix`, `.colorMultiply`, `.grayscale`, `.saturation`, `.brightness`, `.contrast`, `.colorInvert`, `.hueRotation`, `.luminanceToAlpha` | implemented: filters wrap each later operation on its own (`beginFilter`/`beginShadow` groups); `.alphaThreshold` accepted without effect; `FilterOptions`, `BlurOptions`, `ShadowOptions` accepted |
| `GraphicsContext.BlendMode` (Core Graphics' 28 modes) | implemented (2026-12-10): the modes a view's `blendMode` has composite exactly; `clear` erases as `destinationOut` does, and `copy`, `sourceIn`, `sourceOut`, `destinationIn`, `destinationAtop` and `xor` draw normally, as a UIKit context's do here |
| `clipToLayer(opacity:options:content:)` | implemented (2026-12-10): the layer `content` draws becomes a mask (`beginMask`) around each later operation, at `opacity`; `ClipOptions.inverse` ignored |
| `Filter.projectionTransform`, `.colorShader`, `.distortionShader`, `.layerShader` | projection: the affine part wraps each later operation in a `concat`; the shader filters are accepted without effect (shaders don't run in a browser) |
| `Shading.meshGradient`, `.palette`, `.shader(_:bounds:)`, `.backdrop` | a mesh fills as a mesh style; a palette fills with its first shading; a shader fills as a shader style; the backdrop fills with nothing (a canvas records, it doesn't read pixels back) |
| `ResolvedText.shading`, `lastBaseline(in:)` | implemented: a shading other than `.foreground` replaces the runs' colours |
| `ColorMatrix` `init()`, `r1`...`a5` | implemented: the identity matrix and its named entries |
| `withCGContext` | Apple platforms only: a scratch Core Graphics context the canvas's size whose drawing is not shown (the web has no Core Graphics) |
| Invalidation | a state read inside the renderer repaints the canvas when it changes (the renderer runs under observation tracking) |

## Behaviour

`CanvasNode` is a `LeafNode` sized like `Color` (fills its proposal, 10 pt when unspecified).
At paint time it creates a `_GraphicsRecorder` (its own display list, the canvas's environment
and the runtime's text engine), a `GraphicsContext` translated to the canvas's absolute origin,
runs the renderer and splices the recorded commands into the frame's list between a
`save`/`clipRect(bounds)` and a `restore`. Copies of a `GraphicsContext` share the recorder but
carry their own transform, opacity and clips: a fill or stroke applies `path.applying(transform)`
(stroke widths scaled by the transform's scale), wraps itself in `beginGroup(opacity)` when
translucent and in `save`/`clipPath`/`restore` when clipped; text lays out through the engine
like `TextNode` and is offset by a translation-only transform, otherwise drawn inside
`save`/`concat(transform)`/`restore`. `DisplayCommand.concat` (op 14) is new: Canvas2D applies
it with `ctx.transform`.

## Measured (macOS 26.2, `canvas/basic`, `canvas/sizing`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| Sizing | a canvas is flexible: it fills the width of its stack and takes the height its stack leaves (320 × 158 under a 16 pt text with 8 pt gaps); a frame sizes it | `fill` (0, 24, 320, 158), `framed` (120, 190, 80, 50) |
| Drawing | pixels within 0.11 % (Chromium) / 0.03 % (WebKit) of Apple's for fills, an ellipse, a 3 pt stroked path, text centred at a point, text from a rect's corner, a translated and rotated square, a 50 % fill and an ellipse clip | `canvas/basic` pixels |
| Text placement | `draw(_:at:anchor: .center)` centres the text's frame on the point; `draw(_:in:)` starts at the rect's top leading corner | pixels ("Canvas" centred at 40, 80; "Corner" at 100, 70) |

## Images, symbols and filters (macOS 26.6, `canvas/images`, 2026-10-04)

A catalog image in a 60 × 40 rect and at its own size, a `star.fill` symbol (the stand-in
glyph), a text and a colour drawn as resolved symbols, two fills multiplied, a blurred ellipse,
a shadowed and a greyscaled rect, and a tiled image at half scale: Tier A exact, Tier C 0.56 %
(the symbol glyph and the blur's spread differ a little). `CanvasImagesTests` cover the symbol
and effect groups, the catalog lookups and the renderer's observation.

## A tiled image's source rectangle (macOS 27.0.1, `canvas/tiled-source`, 2026-12-23)

The 64 × 40 pt swatch (a 2 pt dark border around four 30 × 18 quarters) tiled over 70 × 50 cells
from each cell's corner; runs of colour read along a row and a column of each.

| `sourceRect` | SwiftUI | Probe |
|---|---|---|
| (0, 0, 0.5, 0.5) | 32 × 20 tiles of the top-left quarter: border 2, red 30, repeated | cell (1, 0) |
| (0.5, 0.5, 0.5, 0.5) | 32 × 20 tiles of the bottom-right quarter: yellow 30, border 2 | cell (2, 0) |
| (0.25, 0, 0.5, 1), scale 0.5 | 16 × 20 tiles; the row starts green 8, red 8: the tiles start 8 pt in, the source's offset in the scaled image, as if the image's own corner sat at the origin | cell (3, 0) |
| (0, 0, 0.5, 1), origin (7, 5) inside the cell | 32 × 40 tiles from the origin, also before it | cell (0, 1) |
| (0.5, 0.5, 1, 1), reaching past the image | 64 × 40 tiles (the rectangle's size), filled by the part inside the image stretched to twice its size: yellow 60, border 4; tiles start at (32, 20) | cell (1, 1) |
| (0, 0, 2, 2) | 128 × 80 tiles, the whole image at twice its size | cell (2, 1) |
| empty | nothing | cell (3, 1) |

Here a source rectangle other than the unit square is drawn tile by tile: the image behind a
clip of the tile's cell, stretched so the part of the source inside the image fills the cell
(at most 4096 tiles; a shading that would take more draws nothing). Tier A exact; Tier C 0.87 %:
with a source that starts halfway down, SwiftUI's tiles sit one device pixel (0.5 pt) higher
than ours (yellow 17.5 where ours is 18), and the half-scale tiles differ by resampling. Tier B
in Chromium 0.71 % with the Canvas2D painter and 0.73 % with the WebGL painter.

## Verification (2026-09-03)

Tier A: 2 fixtures exact. Tier B 2/2 in Chromium (≤ 0.11 %) and WebKit (≤ 0.03 %); Firefox 1/2
with the failure the 0.5 pt narrower "Above" (the known hinting class), canvas pixels ≤ 0.08 %.
`CanvasTests` cover canvas-space offsets and clipping, transforms, opacity, clips, rotated text
and flexibility. wasm js tests pass.

## Not yet covered

`ClipOptions.inverse`, `Filter.alphaThreshold`, perspective in
projection filters, the Porter-Duff blend modes beyond `sourceAtop`, `destinationOver` and
`destinationOut`, a backdrop shading, `withCGContext` drawing on the web, `rendersAsynchronously` (the renderer runs at
paint), `Path` text outlines, the exact SF symbol glyphs.
