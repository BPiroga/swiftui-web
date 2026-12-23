# Button

Apple docs: [Button](https://developer.apple.com/documentation/swiftui/button),
[ButtonStyle](https://developer.apple.com/documentation/swiftui/buttonstyle),
[PrimitiveButtonStyle](https://developer.apple.com/documentation/swiftui/primitivebuttonstyle).

## API (2026-10-04, sw-button-looks)

| API | Status |
|---|---|
| `PrimitiveButtonStyle`, `PrimitiveButtonStyleConfiguration` (`label`, `role`, `trigger()`), `buttonStyle(_: PrimitiveButtonStyle)` | implemented: the style's body replaces the button host, so the style decides when `trigger` runs (a `ButtonStyle` set later takes over again) |
| `controlSize` on buttons | implemented, measured: iOS from `ios/button/looks`, macOS from `button/looks` (both below): 13 / 20 / 24 / 28 / 36 pt bezels for mini to extra large |
| Destructive role | implemented: iOS measured (a red label in the bordered and borderless styles, a red capsule with a white label in the prominent one); macOS measured in the harness's window, where the role changes nothing (`button/looks`) |
| Disabled look | implemented: iOS measured (a prominent button wears the bordered fill with its label at 17 %, a plain one its label at 50 %; the bordered label at 24 % from `ios/button/basic`); macOS measured (`button/looks`): the label at a third of its strength over the fill at half, a prominent button's accent at 69 % under a white label at half strength, a plain label at 50 % |
| Pressed look | unverified: the bordered fill darkened to 50/255, the prominent and bordered capsules at 80 / 70 %, borderless and plain labels dimmed |
| Hover | no change, as on macOS |
| Keyboard focus | the runtime's accent ring around the focused button (approximate, `KeyboardNodes.swift`) |

## Measured (macOS 26.2, `button/basic`, `button/styles`; frames from a hosted window since decision 0010)

| Property | Value |
|---|---|
| Bordered (default) height | 24 pt: the label plus 4 pt above and below, at least 24 (a 24 pt `Label` makes a 32 pt button, `label/basic`) |
| Bordered horizontal padding | 12 pt each side: width = label width + 24 |
| Bordered label font | the default 13 pt system font (16 pt line, baseline 13); the same font plain text gets in a window (decision 0010) |
| Bordered corner radius | 6 pt (from the anti-aliasing ramp at 2×) |
| Bordered fill | black at 19/255 ≈ 7.5 % (sampled from the earlier ImageRenderer goldens; the window golden reads 20/255) |
| Prominent | same geometry; fill accent blue (0, 136, 255); white label |
| Plain | label only, default-font metrics (16 pt line) |
| Borderless | label only (65 pt for "Borderless"), default-font metrics; the label is black at 128/255, the ink at half strength, whatever the role |
| Spacing between buttons | 8 pt default |
| Pressed appearance | unverified (fill darkened to 50/255) |

## Behaviour

`Button` is a composite: its body reads the `buttonStyle` environment, calls `makeBody(configuration:)`
and wraps the result in `_ButtonHost`, the primitive that owns hit testing, press state (a
`@State` inside `Button`, exposed through `ButtonStyleConfiguration.isPressed`) and activation.
The runtime's `pointerDown/pointerUp` find the deepest interactive node under the pointer; the
action fires only when the release is inside the pressed node. `semanticsTree()` lists buttons
with their labels for the accessibility overlay; `activate(semanticsIdentifier:)` is the keyboard
path.

Runtime note: stdlib key-path reflection refuses structs with plain closure fields, which is why
dynamic-property installation uses `_forEachField` offsets (`DynamicPropertyFields.swift`).

`disabled(_:)` stops activation (and the pressed state); the dimmed look is not drawn yet.

## iOS (iPhone SE simulator, iOS 26, `ios/button/looks`, 2026-10-04)

| Property | Value |
|---|---|
| Mini, small | a 31 pt capsule: the 15 pt subheadline label (a 21 pt line) 10 in and 5 above and below; the two sizes are the same |
| Regular | 38.5: the body label 12 in and 7 above and below (`ios/button/basic`) |
| Large, extra large | a 54.5 pt capsule: the body label 20 in and 15 above and below; the two sizes are the same on iPhone |
| Prominent | the same capsules in the accent colour with a white label (large 118 wide for "Prominent", mini 48.5 for "Mini") |
| Destructive | the label (255, 56, 60) in the bordered and borderless styles; the prominent capsule in that red with a white label |
| Disabled prominent | the bordered fill (233, 233, 234) with the label at (194, 194, 196): black at 17 % |
| Disabled plain | the label at (127): 50 % |

## Control sizes, roles and the disabled look (macOS 27.0.1, `button/looks`, 2026-12-23)

`button/looks` joined the golden set. (The "macOS 26.6" numbers this section held before, a
white 20 pt bezel with mini 13, small 16 and large 28, came from a harness whose SDK stamp made
macOS draw the pre-26 controls: decision 0019.)

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Bezel height | 13 | 20 | 24 | 28 | 36 |
| Label | 9 pt (11 pt line) | 11 pt (14) | 13 pt (16) | 13 pt | 13 pt |
| Side padding | 8 | 10 | 12 | 14 | 18 |
| Shape | corners 4 | corners 5 | corners 6 | capsule | capsule |
| Width of its fixture label | 34.5 "Mini" | 49 "Small" | 70.5 "Regular" | 62.5 "Large" | 67.5 "Extra" |

The corner radii are read from the anti-aliasing ramps at 2×, which the runtime's render
reproduces within 2/255 a pixel. A prominent button takes the same shapes (`prominentLarge`: a
28 pt accent capsule).

| Look | Measured |
|---|---|
| Bezel and label | black at 20/255; the label black at 219/255 |
| Destructive, bordered | the same label: no red |
| Destructive, prominent | the accent (0, 123, 255) with a white label: no red |
| Destructive, borderless | the borderless label, black at 128/255 |
| Disabled bordered | the fill at 10/255, the label at 73/255 (a third of 219) |
| Disabled prominent | the accent at 176/255 (69 %) under a white label at half strength (the composite reads (151, 201, 255) at 216/255) |
| Disabled plain | the label at 108/255 (50 %) |

These are the looks in the harness's window, which is not the key window; what an active window
does with a destructive role is not measured. Tier A exact; Tier C 0.42 % (the native text
engine lays the 9 pt line 12 tall, so `mini` is allowed there).

## Not yet covered

Keyboard shortcuts, `Label(_:systemImage:)` labels, the pressed look, the macOS role colours
in an active window, `ButtonRepeatBehavior`, the glass styles.
