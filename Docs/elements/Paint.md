# Painting: Color, shapes, background/overlay, opacity, clipping, display list

Apple docs: [Color](https://developer.apple.com/documentation/swiftui/color),
[Shape](https://developer.apple.com/documentation/swiftui/shape),
[background(_:alignment:)](https://developer.apple.com/documentation/swiftui/view/background(_:alignment:)),
[clipShape](https://developer.apple.com/documentation/swiftui/view/clipshape(_:style:)).

## Display list

`Runtime.render(scale:)` walks the laid-out tree and emits `DisplayCommand`s in absolute points:
`save/restore`, `clipRect/clipRRect/clipPath`, `beginGroup(opacity)/endGroup`,
`fillRect/fillRRect/fillPath/strokePath`, `drawText(line, font, baseline origin, colour)`.
Frame edges are rounded to `1/scale` independently (`PaintContext.absoluteRect`), so a view at
y = 40.75 paints at 41 at 2× while its 84.5 x stays on the half-pixel grid. Canvas and native
painters consume the same list (decision 0002); the flat `Float64` encoding for JS is step 10.

## Measured constants (macOS 26.2 light appearance, `paint/system-colors`, 2026-09-02)

| Colour | sRGB |
|---|---|
| red | 255, 56, 60 |
| orange | 255, 141, 40 |
| yellow | 255, 204, 0 |
| green | 52, 199, 89 |
| mint | 0, 200, 179 |
| teal | 0, 195, 208 |
| cyan | 0, 192, 232 |
| blue / accentColor | 0, 136, 255 |
| indigo | 97, 85, 245 |
| purple | 203, 48, 224 |
| pink | 255, 45, 85 |
| brown | 172, 127, 94 |
| gray | 142, 142, 147 |
| primary (text, shape default) | black at 85 % (216/255) |
| secondary | black at 50 % (127/255) |
| `Color(red:green:blue:)` | component × 255, rounded |
| `.opacity(x)` | multiplies alpha (`red.opacity(0.5)` → alpha 128/255) |

## Confirmed layout behaviours

- `background`/`overlay` propose the content's size to the layer and align it inside the
  content's frame; they never change the content's size (`paint/background-overlay`).
- Shapes are flexible with a 10 × 10 ideal; `Circle` takes the smaller proposed dimension
  (`paint/shapes`). `clipShape`, `cornerRadius`, `opacity` are layout-transparent (`paint/clipping`).

## ImagePaint (macOS 27.0.1, `paint/image-paint`, 2026-12-23)

A shape filled or stroked with `.image(_:sourceRect:scale:)`. The swatch is 64 × 40 pt: a 2 pt
dark border around four 30 × 18 quarters.

| Property | SwiftUI | Probe |
|---|---|---|
| Where the tiles start | at the corner of the rect the shape is asked for (its frame), not of the path's bounding box: a path that starts 13 × 9 pt inside its frame shows the tile from 13 × 9 pt in | `fill`, `circle`, `offcentre` |
| A stroke | the same grid, from the shape's rect; the stroke's outer half shows the tiles before it | `stroke`, `border` |
| `scale` | tiles of the image's point size times the scale | `half`, `background` |
| `sourceRect` inside the image | tiles of the rectangle's size showing that part: (0.5, 0.5, 0.5, 0.5) is 32 × 20 tiles of the bottom-right quarter | `quarter` |
| The grid with a `sourceRect` | the image's own corner sits at the shape's corner, so the tiles start at the rectangle's offset: (0.25, 0, 0.5, 1) at half scale starts 8 pt in (a row reads green 8, red 8) | `middle` |
| `sourceRect` past the image | the tile keeps the rectangle's size and the part inside the image is stretched over it: (0.5, 0.5, 1, 1) is the bottom-right quarter at twice its size in 64 × 40 tiles; (0, 0, 2, 2) the whole image at twice its size | `past`, `double` |
| A template image | the foreground colour through the image's alpha: an opaque image fills with the colour | `template` |

Here a `sourceRect` other than the unit square is drawn tile by tile, the image behind a clip
of each tile's cell (at most 4,096 tiles; beyond that the whole image is tiled). Until
2026-12-23 the tiles of a cropped paint started at the shape's corner and a rectangle past the
image was cut to the image. Tier A exact; Tier C 0.18 %; Tier B in Chromium 1.40 % with the
Canvas2D painter and 1.41 % with the WebGL painter: the half-scale tiles are resampled
differently there, and with a source that starts halfway down SwiftUI's tiles sit one device
pixel higher than ours.

### Symbols and drawn images (`paint/image-paint-symbols`, 2026-12-23)

| Image | SwiftUI | Probe |
|---|---|---|
| `Image(systemName: "star.fill")` | tiles of the glyph's own box, smaller than its layout size: 14.5 × 14 pt at the body font (layout 16.5 × 16), so the stars touch | `symbol`, `stroke` |
| under a foreground colour, a font, an image scale | the tiles take them: purple stars; 28.5 × 27.5 pt at the large title (layout 33.5 × 32.5); 11.5 × 11 pt at the small scale (layout 13.5 × 13) | `coloured`, `large`, `small` |
| `scale: 2` | the body-size tile enlarged to 29 × 28 pt (a bitmap: its edges are soft) | `double` |
| `symbolRenderingMode(.multicolor)` on the image | no change: the foreground colour | `multicolor` |
| `Image(size: 20 × 12) { … }` (`paint/image-paint-drawn`) | tiles of the image's size from the shape's corner; `scale`, `sourceRect`, strokes and other shapes as for a file | `drawn`, `drawnHalf`, `drawnSource`, `drawnStroke`, `drawnCircle` |

Here these images have no file to tile, so each tile replays their commands behind a clip of
its cell (at most 4,096 tiles; beyond that nothing is drawn). A drawn image follows the
measurement (`paint/image-paint-drawn` is compared by pixels). A symbol's tile is approximate: the stand-ins carry no glyph box,
so it is 86 % of the layout size on the half point (14 × 14, 29 × 28 and 11.5 × 11 for the
three measured above, each within half a point), the glyph is the stand-in, and an enlarged
tile stays sharp. `paint/image-paint-symbols` is compared by frames only for that reason.

## Not yet covered

Gradients, materials, `shadow`, dark appearance, `blendMode`, `mask`. Shapes, strokes, `border`
and `Path` are in `Shape.md`; `RoundedRectangle` and `Capsule` default to continuous corners,
so only the `.circular` style uses the `fillRRect`/`clipRRect` commands.
