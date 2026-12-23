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
| `Shading.tiledImage(_:origin:sourceRect:scale:)` | implemented: a catalog image tiled from the origin at the scale across the path's bounds, clipped to the path (`sourceRect` ignored) |
| `draw(Image, in:)`, `draw(Image, at:anchor:)`, `resolve(Image)`, `ResolvedImage` (`size`, `baseline`, `shading` as a tint) | implemented: the image's node (catalog images, symbol stand-ins, recordings) is laid out in the rect and painted through the context's transform, clips and effects |
| `resolveSymbol(id:)`, `ResolvedSymbol` (`size`), `draw(_ symbol, at:anchor:)`, `draw(_ symbol, in:)` | implemented: the tagged `symbols` child (a `ForEach` id stands in for a missing tag), painted at its ideal size or resized |
| `addFilter(_:options:)`, `Filter.blur`, `.shadow`, `.colorMatrix`, `.colorMultiply`, `.grayscale`, `.saturation`, `.brightness`, `.contrast`, `.colorInvert`, `.hueRotation`, `.luminanceToAlpha` | implemented: filters wrap each later operation on its own (`beginFilter`/`beginShadow` groups); `.alphaThreshold` accepted without effect; `FilterOptions`, `BlurOptions`, `ShadowOptions` accepted |
| `GraphicsContext.BlendMode` (Core Graphics' 28 modes) | implemented (2026-12-10): the modes a view's `blendMode` has composite exactly; the Porter-Duff operators composite as Core Graphics' do (2026-12-23, `canvas/porter-duff`, below) |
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

## Porter-Duff blend modes (macOS 27.0.1, `canvas/porter-duff`, 2026-12-23)

Each cell is a blue square, then a red circle over its right half drawn with the mode, opaque in
rows 0 and 1 and at half alpha in rows 2 and 3. Sampled in the square alone, in the overlap, in
the circle alone, and in the square's corner beside the circle (inside the circle's box).

| Mode | Overlap, opaque source | Circle alone | Overlap, half-alpha source |
|---|---|---|---|
| `clear` | erased | erased | erased whole (alpha 0), whatever the source's alpha |
| `copy` | red | red | red at alpha 128, the blue gone |
| `sourceIn` | red | nothing | red at alpha 128, the blue gone |
| `sourceOut` | erased | red | erased |
| `sourceAtop` | red | nothing | red over blue, opaque (128, 96, 157) |
| `destinationOver` | blue | red | blue |
| `destinationIn` | blue | nothing | blue at alpha 128 |
| `destinationOut` | erased | nothing | blue at alpha 127 |
| `destinationAtop` | blue | red | blue at alpha 128 |
| `xor` | erased | red | blue at alpha 127 |

- **Inside the shape only.** In every mode the square outside the circle is untouched, also
  inside the circle's bounding box: `copy` and `destinationIn` do not clear around the shape.
- **The destination is the canvas.** `sourceIn` and `sourceAtop` draw nothing where the canvas
  is empty, though the window under it is opaque. Inside a `drawLayer` the destination is the
  layer's drawing (row 4: a grey bar under the layer is not part of it).

Here each of the six operators is a display-list blend mode with the painters' own operator
(Canvas2D's composite operations, WebGL blend functions over premultiplied colours, Core
Graphics' blend modes, cairo's operators). A blend group in `copy`, `sourceIn`, `sourceOut`,
`destinationIn` or `destinationAtop` composites over the whole of its bounds, since those change
the destination where the source is clear; a fill or stroke is confined to its shape by a clip
around the group, the colour filling the shape's box inside it. `clear` is `destinationOut` with
an opaque source. A canvas that uses any of these paints in a group of its own, so the views
under it are not its destination. Tier A exact; Tier C 0.00 %; Tier B in Chromium 0.18 % with
the Canvas2D painter and 0.15 % with the WebGL painter; the Cairo painter's groups are checked
by pixels in `CairoPorterDuffTests`.

## A blend mode with opacity, filters and masks (macOS 27.0.1, `canvas/blend-effects`, 2026-12-23)

Yellow drawn with `multiply` over a cyan square (row 0) and other modes over a blue one (row 1).

| Combination | SwiftUI | Probe |
|---|---|---|
| `multiply`, context opacity 0.5 | the multiplied result at half strength: (0, 255, 127) in the overlap, yellow at alpha 128 beside it | cell (0, 0) |
| `multiply`, blur 3 | the blurred yellow is multiplied: green with a soft edge in the overlap | cell (1, 0) |
| `multiply`, grayscale | the grey of yellow (237) is multiplied over the cyan: (0, 237, 237) | cell (2, 0) |
| `multiply`, shadow | the shadow is multiplied too: system red over cyan is (0, 56, 60) | cell (3, 0) |
| `multiply`, `clipToLayer` | multiplied inside the layer's ellipse only | cell (4, 0) |
| `destinationOut`, opacity 0.5 | the blue under the shape at alpha 127 | cell (0, 1) |
| `destinationOut`, blur 3 | a hole with a soft edge | cell (1, 1) |
| `copy`, opacity 0.5 | red at alpha 128 in the shape, the blue under it gone | cell (2, 1) |
| `plusLighter`, blur 3 | the blurred red added to the blue | cell (3, 1) |

The operation is finished first (its filters, the layer masks, the context's opacity) and the
result is blended with the canvas. Here the blend group is therefore the outermost group of an
operation, inside its clips. Before 2026-12-23 it was the innermost, where it blended with the
empty layer of the opacity, mask or filter group around it: no blend at all. A fill or stroke
under a filter is not confined to its shape for the modes that change the canvas where the
source is clear (not measured: `copy` with a blur). Tier A exact; Tier C 0.00 %; Tier B in
Chromium 0.03 % with the Canvas2D and the WebGL painter.

## Images, symbols and filters (macOS 26.6, `canvas/images`, 2026-10-04)

A catalog image in a 60 × 40 rect and at its own size, a `star.fill` symbol (the stand-in
glyph), a text and a colour drawn as resolved symbols, two fills multiplied, a blurred ellipse,
a shadowed and a greyscaled rect, and a tiled image at half scale: Tier A exact, Tier C 0.56 %
(the symbol glyph and the blur's spread differ a little). `CanvasImagesTests` cover the symbol
and effect groups, the catalog lookups and the renderer's observation.

## Verification (2026-09-03)

Tier A: 2 fixtures exact. Tier B 2/2 in Chromium (≤ 0.11 %) and WebKit (≤ 0.03 %); Firefox 1/2
with the failure the 0.5 pt narrower "Above" (the known hinting class), canvas pixels ≤ 0.08 %.
`CanvasTests` cover canvas-space offsets and clipping, transforms, opacity, clips, rotated text
and flexibility. wasm js tests pass.

## Not yet covered

`tiledImage`'s `sourceRect`, `ClipOptions.inverse`, `Filter.alphaThreshold`, perspective in
projection filters, the Porter-Duff blend modes on text (confined to the text's box, not its
glyphs) and `clear` on images and gradients (they erase by their own alpha), a backdrop shading, `withCGContext` drawing on the web, `rendersAsynchronously` (the renderer runs at
paint), `Path` text outlines, the exact SF symbol glyphs.
