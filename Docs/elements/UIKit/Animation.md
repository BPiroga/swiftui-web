# UIView.animate

`Packages/UIKitWeb/Sources/UIKitWebCore/Layers/LayerAnimation.swift` (decision 0014, Phase 3);
`AnimationTests` holds the mechanics. Animations in flight cannot be captured as goldens
(Docs/ELEMENT_WORKFLOW.md), so the curves are UIKit's documented ones, not measured.

## API

`UIView.animate(withDuration:animations:)`, `animate(withDuration:delay:options:animations:completion:)`,
`animate(withDuration:delay:usingSpringWithDamping:initialSpringVelocity:options:animations:completion:)`,
`transition(with:duration:options:animations:completion:)` (the changes apply at once; the
completion runs after the duration), `performWithoutAnimation`, `setAnimationsEnabled`,
`areAnimationsEnabled`. The `curveEaseInOut` (default), `curveEaseIn`, `curveEaseOut` and
`curveLinear` options; `repeat` (the group cycles until its layers' animations are removed),
`autoreverse` and `beginFromCurrentState` (a new block on a running property starts from the
presented value) since 2026-10-09.

## How it works

The animation block runs with a recording group current: every animatable layer property set
inside it (`position`, `bounds`, `opacity`, `backgroundColor`, `transform`, `cornerRadius`,
`borderWidth`, `borderColor`, `shadowOpacity`; a view's `frame`, `center`, `alpha`,
`transform`, `backgroundColor` go through them) records its old and new value. The model takes
the new value at once, as in UIKit; painting reads the presented value, the interpolation at
the group's eased progress, while the group runs. The scene advances every group in
`advanceFrame(elapsed:)` (the hosts' frame clock; a hosted tree's through its node), reports
`isAnimating` while any runs, and calls the completion with `true` when one ends. A block that
animates nothing still waits the duration out before its completion. Nested blocks record into
the innermost. Curves: CSS's cubic-bezier for ease in-out (0.42, 0, 0.58, 1), ease in
(0.42, 0, 1, 1), ease out (0, 0, 0.58, 1); the spring is a damped oscillator settling at the
end of the duration (ζ = damping, ω = 6.9 / ζ, the initial velocity as UIKit scales it).

Without `beginFromCurrentState` a new block on a running property starts from the model's
value, as UIKit's does. Open: `layoutIfNeeded` inside a block animating Auto Layout changes
(it does: the constraint pass sets frames inside the block), hit testing during an animation
(the model's frame), the transition options' flips and cross-dissolves.

## Core Animation (2026-09-11)

`Layers/CAAnimation.swift`. `CABasicAnimation(keyPath:)` (`fromValue`, `toValue`, `byValue`,
`isAdditive`), `CAKeyframeAnimation` (`values`, `keyTimes`, `calculationMode`),
`CAAnimationGroup` (`animations`), `duration`, `beginTime` (a delay), `timingFunction` (`CAMediaTimingFunction` named or by
control points), `repeatCount`, `repeatDuration`, `autoreverses`, `fillMode`,
`isRemovedOnCompletion`, `delegate` (`animationDidStart`, `animationDidStop(_:finished:)`);
`CALayer.add(_:forKey:)`, `removeAnimation(forKey:)`, `removeAllAnimations`,
`animation(forKey:)`, `animationKeys()`. Key paths: `opacity`, `position` (`.x`, `.y`),
`bounds` (`.size.width`, `.size.height`), `transform` (`.scale`, `.rotation`), `cornerRadius`,
`borderWidth`, `backgroundColor`, `borderColor`, `shadowOpacity`. An explicit animation drives
the layer's presented value from the scene's frame clock and leaves the model alone; on
completion it is removed (the presented value snaps back to the model, as Core Animation's
does) unless `fillMode` is `forwards` and `isRemovedOnCompletion` is false, when it stays until
removed. `CATransaction` (`begin`, `commit`, `setAnimationDuration`, `setDisableActions`,
`setAnimationTimingFunction`, `setCompletionBlock`, `flush`): a standalone layer's property
changes animate implicitly over the transaction's duration (0.25 s by default); a view's
backing layer animates only inside `UIView.animate`, as in UIKit. Changes made outside any
transaction join an implicit one the scene commits at its next frame. A standalone layer
animates implicitly only once it has been painted (committed): one added and configured in the
same transaction shows its values at once, as Core Animation's does (2026-10-09).

Each animation becomes entries in a scene group, every entry with its own window of the
group's cycle, curve and optional keyframes (2026-10-09). A keyframe animation passes through
every value: `keyTimes` place them (evenly spaced without), `linear` interpolates between
neighbours, `discrete` holds each until the next, and `paced` spreads the time by the distance
between values. A `path` moves `position` along it: each line or curve takes an equal share of
the time (or of `keyTimes`, one per segment end), or its share of the length when paced, and a
curve is followed through 16 points along its parameter; `rotationMode` (`rotateAuto`,
`rotateAutoReverse`) turns the layer to the path's direction, at once at a corner
(2026-12-23). An additive animation's values are deltas
added to the layer's model at paint time, so the model may move underneath. A
`CAAnimationGroup` plays its children windowed by their `beginTime` and `duration` within the
group's duration, each with its own timing function. Open: `cubic` interpolation (it is
linear), per-span `timingFunctions` (stored), `removedOnCompletion` semantics for a group's children, timing functions beyond the
four names and control points.

## CAGradientLayer and CATextLayer (2026-10-09)

`Layers/CALayer.swift`; measured on the simulator in `uikit/layer/content` (Tier A exact, Tier C
2.7 %). `CAGradientLayer`: `colors`, `locations` (evenly spaced without), `startPoint` (0.5, 0)
and `endPoint` (0.5, 1) in unit coordinates, `type` (`axial`, `radial`, `conic`). The radial
gradient is an ellipse centred on the start point whose radii are the end point's x and y
offsets (drawn as a circle under a vertical scale); the conic one starts toward the end point
and sweeps clockwise. `CATextLayer`: `string` (a `String` or an attributed string's text),
`font` (a `UIFont` or a font name), `fontSize` (36), `foregroundColor` (black), `isWrapped`,
`alignmentMode`, `truncationMode`. The text draws from the layer's top edge in Helvetica, the
default Core Animation font, lines `lineHeight` apart; `Fixtures/UIKit/TextMetrics` records
the strings. Open: attributed runs beyond their plain text, `allowsFontSubpixelQuantization`.

## CAEmitterLayer and CAEmitterCell (2026-11-24)

`Layers/CAEmitterLayer.swift`. While an emitter layer has cells to emit or particles alive it
joins the scene's clock, as an animating activity indicator does. Each frame every enabled
cell gives birth at `birthRate` (times the layer's) a second, the births spread over the
frame; a particle starts at a point of the emitter shape (`point`: `emitterPosition`; `line`:
along `emitterSize.width`; `rectangle`: inside, or on the edge for the `outline` mode;
`circle`: inside the circle of diameter `emitterSize.width`, or on it), leaves at `velocity`
in the direction `emissionLongitude` (radians from the x axis, y down as in UIKit), moves
under `xAcceleration` and `yAcceleration`, and scales, fades, recolours and spins at
`scaleSpeed`, `alphaSpeed`, the colour speeds and `spin` until `lifetime` is up. Each value
varies uniformly by its range either side (`emissionRange` either side of the longitude, so
π emits all round); the random numbers come from the layer's `seed`. The layer's `birthRate`,
`lifetime`, `velocity`, `scale` and `spin` multiply the cells'. A particle draws the cell's
`contents` CGImage, its size the image's pixels over `contentsScale` times the particle's
scale, centred on the particle, turned by its angle, at its alpha; `renderMode` `oldestLast`
draws the newest underneath. At most 4,000 particles live at once. Open: a particle's own
`emitterCells`, tinting the contents by the colour, `emissionLatitude` and depth, cell timing.

## CADisplayLink (2026-10-09)

`Layers/CADisplayLink.swift`. `CADisplayLink(target:handler:)` and `CADisplayLink(handler:)`
(the handler gets the link and runs while the target lives), iOS's
`CADisplayLink(target:selector:)` where there is an Objective-C runtime, `add(to:forMode:)`
(taking a `RunLoop` and a `RunLoop.Mode`, as iOS's does), `remove(from:forMode:)`, `invalidate`, `isPaused`, `timestamp`,
`targetTimestamp`, `duration`, `preferredFramesPerSecond`, `preferredFrameRateRange`
(`CAFrameRateRange`, also as `CAFrameRateRange(minimum:maximum:__preferred:)`). An added link keeps the scene animating; the scene ticks it from its
frame clock in `advanceFrame(elapsed:)` (and a hosted tree's `advanceTimers`) before the
animation groups and painting, with the frame's elapsed time as `duration`. The host's requestAnimationFrame cadence is the rate; the
preferred rates are stored. Open: run loop modes, rate throttling.

## UIViewPropertyAnimator (2026-09-11)

`Layers/PropertyAnimator.swift`. `init(duration:curve:animations:)`, `init(duration:controlPoint1:controlPoint2:)`,
`init(duration:dampingRatio:)`, `init(duration:timingParameters:)` (`UICubicTimingParameters`,
`UISpringTimingParameters`), `runningPropertyAnimator(withDuration:delay:options:animations:completion:)`,
`addAnimations`, `addCompletion`, `startAnimation` / `startAnimation(afterDelay:)`,
`pauseAnimation`, `fractionComplete` (scrubbing), `isReversed`, `stopAnimation(_:)`,
`finishAnimation(at:)`, `state`, `isRunning`, `pausesOnCompletion`. The blocks run inside an
animation group as `UIView.animate`'s do (the models take the end values; painting interpolates);
pausing takes the group off the clock and keeps the presented values, reversing swaps the
group's ends and mirrors its clock, stopping writes the presented values into the models
(`withoutFinishing` leaves the animator stopped for `finishAnimation(at:)`, which puts the views
at the start, the end or where they are), and completions get the position the run ended at.
`addAnimations(_:delayFactor:)` records a block that starts at the factor of the remaining
duration (recorded now with its own window when the animator runs, else when it starts);
`scrubsLinearly` shows the values without the curve while paused or scrubbed, the curve
returning when the animator runs; `continueAnimation(withTimingParameters:durationFactor:)`
restarts the group from the presented values over the factor of the duration with the new
curve (a spring's initial velocity carries) (2026-10-09). Open: `isManualHitTestingEnabled`,
`isInterruptible`, `isUserInteractionEnabled` during a run.
