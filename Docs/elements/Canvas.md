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
| `opacity`, `clip(to:style:options:)`, `clipBoundingRect` | implemented; `ClipOptions.inverse` keeps the drawing outside the path (2026-12-23, `canvas/clip-inverse`) |
| `drawLayer(content:)` | implemented (2026-12-23, `canvas/draw-layer`): the closure's drawing is one layer, composited through the context's opacity, clips, layer masks, filters and blend mode once |
| `blendMode` | implemented (2026-10-04): each operation composites in a `beginBlend` group over its bounds (`canvas/images`: yellow over cyan multiplied to green) |
| `Shading.color`, `.foreground`, `.backgroundStyle`, `.linearGradient`, `.radialGradient`, `.conicGradient`, `.style(_:)` | implemented (gradients since 2026-09-04, `Docs/elements/Gradient.md`) |
| `Shading.tiledImage(_:origin:sourceRect:scale:)` | implemented: a catalog image tiled from the origin at the scale across the path's bounds, clipped to the path (`sourceRect` ignored) |
| `draw(Image, in:)`, `draw(Image, at:anchor:)`, `resolve(Image)`, `ResolvedImage` (`size`, `baseline`, `shading` as a tint) | implemented: the image's node (catalog images, symbol stand-ins, recordings) is laid out in the rect and painted through the context's transform, clips and effects |
| `resolveSymbol(id:)`, `ResolvedSymbol` (`size`), `draw(_ symbol, at:anchor:)`, `draw(_ symbol, in:)` | implemented: the tagged `symbols` child (a `ForEach` id stands in for a missing tag), painted at its ideal size or resized |
| `addFilter(_:options:)`, `Filter.blur`, `.shadow`, `.colorMatrix`, `.colorMultiply`, `.grayscale`, `.saturation`, `.brightness`, `.contrast`, `.colorInvert`, `.hueRotation`, `.luminanceToAlpha` | implemented: filters wrap each later operation on its own (`beginFilter`/`beginShadow` groups), the filter added last innermost; `FilterOptions`, `BlurOptions`, `ShadowOptions` accepted |
| `Filter.alphaThreshold(min:max:color:)` | implemented (2026-12-23, `canvas/alpha-threshold`): the colour where the operation's alpha is in range, through a colour matrix group; a `max` under 1 draws the operation twice (the cut at `min` under a mask without the cut at `max`) |
| `GraphicsContext.BlendMode` (Core Graphics' 28 modes) | implemented (2026-12-10): the modes a view's `blendMode` has composite exactly; `clear` erases as `destinationOut` does, and `copy`, `sourceIn`, `sourceOut`, `destinationIn`, `destinationAtop` and `xor` draw normally, as a UIKit context's do here |
| `clipToLayer(opacity:options:content:)` | implemented (2026-12-10): the layer `content` draws becomes a mask (`beginMask`) around each later operation, at `opacity`; with `ClipOptions.inverse` the mask is the operation's box with the layer erased from it (2026-12-23, `canvas/clip-layer`) |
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

## Layer clips (macOS 27.0.1, `canvas/clip-layer`, 2026-12-23)

Fifteen 60 × 40 cells, each filled after one or two `clipToLayer` calls, rendered by SwiftUI 8.

| Property | Value | Probe |
|---|---|---|
| Plain layer | the fill shows with the layer's alpha times `opacity`: an opaque ellipse layer at 0.5 leaves the red at alpha 128 inside it and nothing outside | pixels, cells (0, 0) and (3, 0) |
| `.inverse` | the fill shows with one minus the layer's alpha: clear (alpha 0) under an opaque ellipse layer, whole in the cell's corners | cell (1, 0) |
| `.inverse` with `opacity` | one minus the layer's alpha times `opacity`: an opaque layer at 0.5 and a 50 % black layer at 1 both leave the blue at alpha 127 under the ellipse | cells (2, 0) and (0, 1) |
| Gradient layer | the inverse follows the alpha point by point: a black-to-clear gradient across the cell leaves the red at alpha 9, 66, 128, 193, 248 at x = 2, 15, 30, 45, 58 of 60 | cell (0, 2) |
| Several layers | the masks multiply: a plain ellipse then an inverse bar draws the ellipse without the bar; two inverse bars leave the four corners | cells (2, 1) and (3, 1) |
| Reach | an inverse layer hides nothing it does not cover: a fill beside the layer, and a later fill of the same context elsewhere, are whole | cells (1, 2) and (2, 3) |
| Space | the layer draws in the context's space at the time of the call (a rotated context's layer is rotated with its fill); the context's own `opacity` applies after the mask | cells (0, 3) and (3, 2) |

Here an inverse layer is recorded with ops every painter already has: `beginMask`, a black
`fillRect` over the operation's bounds grown by a point, the layer inside a
`beginBlend(.destinationOut)` group, `beginMasked`. An inverse layer at `opacity` 0 records no
mask. Tier A exact; Tier C (CoreGraphics painter) 0.00 % of the pixels differ; Tier B in
Chromium 0.18 % with the Canvas2D painter and 0.16 % with the WebGL painter; `CairoPainterTests`
paints the same ops through cairo (`inverseLayerMask`).

## Verification (2026-09-03)

Tier A: 2 fixtures exact. Tier B 2/2 in Chromium (≤ 0.11 %) and WebKit (≤ 0.03 %); Firefox 1/2
with the failure the 0.5 pt narrower "Above" (the known hinting class), canvas pixels ≤ 0.08 %.
`CanvasTests` cover canvas-space offsets and clipping, transforms, opacity, clips, rotated text
and flexibility. wasm js tests pass.

## Layers (macOS 27.0.1, `canvas/draw-layer`, 2026-12-23)

Sixteen 60 × 40 cells rendered by SwiftUI 8, each a `drawLayer` under one piece of context state.

| Property | Value | Probe |
|---|---|---|
| Opacity | applied to the finished layer: two overlapping red circles in a layer of a 0.5 context are alpha 128 everywhere, the overlap included; the same fills drawn straight into the context are 128 and 192 in the overlap | cells (0, 0) and (1, 0) |
| Filters | applied to the finished layer: one blur over a blue and a yellow rect, one shadow under two overlapping rects (none of the upper rect on the lower), one greyscale | cells (2, 0), (3, 0), (0, 3), (1, 3) |
| Blend mode | the layer's contents composite normally among themselves, and the layer is multiplied into the canvas | cell (0, 1) |
| Clips and layer masks | cut the finished layer: an ellipse clip, and a `clipToLayer` mask at 0.5 (alpha 128 over the whole union of two circles) | cells (1, 1) and (2, 1) |
| The layer's context | starts with `opacity` 1 and `blendMode` `.normal` whatever the outer context has, with the outer `transform`, and reports the outer `clipBoundingRect` | cell (3, 1): six marks, green for true |
| State set inside | stays inside: an opacity set in the layer multiplies with the outer one (0.5 × 0.5 leaves alpha 64), a filter added in the layer applies to its later drawing only and is gone after it, and a layer in a layer composites the same way | cells (0, 2), (2, 2), (3, 2) |
| Empty and throwing layers | an empty layer draws nothing; what a closure drew before it threw is drawn | cell (3, 3) |

Here `drawLayer` records the closure's commands apart (a context with the transform kept and the
rest reset), takes them out of the list and records them again as one operation over the union
of their bounds, so the opacity group, the clips, the masks and the filter and blend groups each
open once around the whole layer. A context with none of that state draws its layer straight in.
The CoreGraphics painter now paints a mask's content in a transparency layer of its own, as the
Canvas2D, WebGL and Cairo painters already composited it: drawn straight under the mask's clip,
the two circles of cell (2, 1) were each halved and their overlap showed (0.65 % of the pixels).
Tier A exact; Tier C 0.01 %; Tier B in Chromium 0.09 % (Canvas2D) and 0.07 % (WebGL).

## Inverse clips (macOS 27.0.1, `canvas/clip-inverse`, 2026-12-23)

| Property | Value | Probe |
|---|---|---|
| `clip(to:options: .inverse)` | the drawing is kept outside the path's fill, by the path's fill rule (an even-odd ring keeps its middle and its outside) | cells (0, 0), (1, 0) |
| With other clips | intersects with plain clips and with other inverse clips, in either order | cells (2, 0), (3, 0) |
| Space | the path is placed by the transform at the time of the call; a later translation moves the drawing, not the hole | cell (0, 1) |
| Opacity, layers | the context's opacity and a `drawLayer` are cut once, like any clip | cells (1, 1), (2, 1) |
| `clipBoundingRect` | unchanged by an inverse clip: alone it reports what it did before; over a plain clip, the plain clip's box, even when the inverse path covers all of it and nothing can draw | row 2 |

Here an inverse clip is the mask an inverse `clipToLayer` makes, with the path's fill as the
layer. Tier A exact; Tier C 0.00 %; Tier B in Chromium 0.12 % with the Canvas2D and the WebGL
painter.

## Alpha threshold (macOS 27.0.1, `canvas/alpha-threshold`, 2026-12-23)

Sixteen 60 × 40 cells rendered by SwiftUI 8, each one operation under `.alphaThreshold`.

| Property | Value | Probe |
|---|---|---|
| Colour | the output is the filter's colour whatever the drawing's colours are (black by default; a red and a blue rect in one layer are one grey rect), at the colour's own alpha: `.red.opacity(0.5)` over an opaque fill is red at alpha 128 | cells (0, 0), (2, 1), (2, 2) |
| Minimum | a fill at alpha 0.3 under `min: 0.5` draws nothing, one at 0.7 is opaque; a fade from clear to opaque across 60 pt is cut at x = 30 for 0.5, x = 6 for 0.1 and x = 54 for 0.9, by the alpha alone (a white fade cuts at the same place) | cells (1, 0), (2, 0), (3, 0), (0, 3), (1, 3), (2, 3) |
| Maximum | `min: 0.25, max: 0.75` over the same fade paints x = 15 to 45; an opaque fill under `max: 0.6` draws nothing while a 0.4 fill inside it does | cells (0, 1), (3, 3) |
| Edge | hard: one part-covered pixel at 2x across the fade (under 1/120 in alpha), about one along a blurred edge | cells (3, 0), (3, 1) |
| Order | the filter added last applies first: a threshold then a blur added to the context cuts the blurred drawing (two blurred circles in a layer join with a neck; a blurred rect gets round corners), a blur then a threshold blurs the cut shapes | cells (3, 1), (0, 2), (3, 2) |
| Opacity | the context's opacity applies after the filter: an opaque fill in a 0.4 context under `min: 0.5` is drawn, at alpha 102 | cell (1, 2) |
| Each operation | is cut on its own: two fills in one context are two cuts, a `drawLayer` is one | cells (3, 3), (2, 2) |

Here the cut is a colour matrix over straight alpha (`beginFilter`): the colour rows are the
filter's colour and the alpha row is 128 × alpha + 1 − 128 × `min`, clamped, so an alpha equal
to `min` passes whole and the ramp is two 8-bit levels wide. A translucent colour is an opacity
group around the cut. With `max` under 1 the operation is recorded twice: cut at `min`, inside a
mask that is its box with the cut at `max` (128 × alpha − 128 × `max`) erased from it. A filter
group's box takes in the halo of the blurs and shadows inside it (three sigma): a painter filters
a group within its box, so the cut of a blurred shape left an uncut rim in the browser until the
box grew (1.67 % of this fixture). Tier A exact; Tier C 0.30 %; Tier B in Chromium 0.36 % with
the Canvas2D and the WebGL painter (an ellipse's antialiased edge comes out stepped where
SwiftUI's stays smooth, and SwiftUI's cut through a dithered fade is ragged by a pixel). The
Cairo painter leaves filter groups as they are, so under GTK the threshold does not cut yet.

## Not yet covered

`tiledImage`'s `sourceRect`, a blend mode together with a filter (the blend group sits inside the filter's), perspective in
projection filters, the Porter-Duff blend modes beyond `sourceAtop`, `destinationOver` and
`destinationOut`, a backdrop shading, `withCGContext` drawing on the web, `rendersAsynchronously` (the renderer runs at
paint), `Path` text outlines, the exact SF symbol glyphs.
