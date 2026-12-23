// Core Animation's explicit animations and transactions (Docs/elements/UIKit/Animation.md):
// `CABasicAnimation` / `CAKeyframeAnimation` added to a layer drive its presented value over
// the scene's animation groups without touching the model (removed on completion unless the
// fill mode keeps them); `CATransaction` groups a standalone layer's implicit property
// animations (0.25 s by default), disables them, and runs a completion block.

/// A timing function: the named curves or a cubic bezier's control points.
public final class CAMediaTimingFunction: @unchecked Sendable {
    public let curve: AnimationCurveBox

    public init(name: CAMediaTimingFunctionName) {
        switch name.rawValue {
        case "linear": curve = AnimationCurveBox(.linear)
        case "easeIn": curve = AnimationCurveBox(.easeIn)
        case "easeOut": curve = AnimationCurveBox(.easeOut)
        case "easeInEaseOut": curve = AnimationCurveBox(.easeInOut)
        default: curve = AnimationCurveBox(.cubic(0.25, 0.1, 0.25, 1))
        }
    }

    public init(controlPoints c1x: Float, _ c1y: Float, _ c2x: Float, _ c2y: Float) {
        curve = AnimationCurveBox(.cubic(Double(c1x), Double(c1y), Double(c2x), Double(c2y)))
    }
}

/// The curve behind a timing function (the enum stays internal).
public final class AnimationCurveBox: @unchecked Sendable {
    let curve: AnimationCurve
    init(_ curve: AnimationCurve) { self.curve = curve }
}

public struct CAMediaTimingFunctionName: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = CAMediaTimingFunctionName(rawValue: "linear")
    public static let easeIn = CAMediaTimingFunctionName(rawValue: "easeIn")
    public static let easeOut = CAMediaTimingFunctionName(rawValue: "easeOut")
    public static let easeInEaseOut = CAMediaTimingFunctionName(rawValue: "easeInEaseOut")
    public static let `default` = CAMediaTimingFunctionName(rawValue: "default")
}

public struct CAMediaTimingFillMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let forwards = CAMediaTimingFillMode(rawValue: "forwards")
    public static let backwards = CAMediaTimingFillMode(rawValue: "backwards")
    public static let both = CAMediaTimingFillMode(rawValue: "both")
    public static let removed = CAMediaTimingFillMode(rawValue: "removed")
}

/// The methods an animation's delegate implements.
@preconcurrency @MainActor
public protocol CAAnimationDelegate: AnyObject {
    func animationDidStart(_ anim: CAAnimation)
    func animationDidStop(_ anim: CAAnimation, finished flag: Bool)
}

extension CAAnimationDelegate {
    public func animationDidStart(_ anim: CAAnimation) {}
    public func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {}
}

/// The abstract superclass for animations.
@preconcurrency @MainActor
open class CAAnimation {
    open var duration: Double = 0.25
    open var beginTime: Double = 0
    open var timingFunction: CAMediaTimingFunction?
    open var isRemovedOnCompletion = true
    open var fillMode: CAMediaTimingFillMode = .removed
    open var repeatCount: Float = 0
    open var repeatDuration: Double = 0
    open var autoreverses = false
    open var speed: Float = 1
    open weak var delegate: (any CAAnimationDelegate)?

    public init() {}

    /// The group that plays this animation on `layer` (nil when nothing animates).
    func makeGroup(for layer: CALayer) -> UIViewAnimationGroup? {
        let entries = self.entries(for: layer, window: 0...1)
        guard !entries.isEmpty else { return nil }
        let group = UIViewAnimationGroup(duration: duration, delay: max(0, beginTime), curve: curve)
        configure(group)
        for entry in entries { group.add(entry) }
        return group
    }

    /// The entries this animation contributes, timed within `window` (its share of a group's cycle).
    func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] { [] }

    /// The curve: the timing function's, else Core Animation's default.
    var curve: AnimationCurve { timingFunction?.curve.curve ?? .cubic(0.25, 0.1, 0.25, 1) }

    func configure(_ group: UIViewAnimationGroup) {
        group.repeatCount = repeatCount > 0 ? Double(repeatCount) : 1
        if repeatDuration > 0, duration > 0 { group.repeatCount = repeatDuration / duration }
        group.autoreverses = autoreverses
        group.retainsFinalValue = !isRemovedOnCompletion && (fillMode == .forwards || fillMode == .both)
    }
}

/// An animation of one of a layer's properties, named by key path.
@preconcurrency @MainActor
open class CAPropertyAnimation: CAAnimation {
    public let keyPath: String?
    open var isAdditive = false
    open var isCumulative = false

    public init(keyPath path: String?) {
        keyPath = path
        super.init()
    }
}

/// An animation from one value to another.
@preconcurrency @MainActor
open class CABasicAnimation: CAPropertyAnimation {
    open var fromValue: Any?
    open var toValue: Any?
    open var byValue: Any?

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        guard let keyPath, let property = LayerKeyPath(keyPath) else { return [] }
        let model = property.value(of: layer)
        // Additive: the values are deltas from zero added to the model while it plays.
        let zero = model.zero
        let from = fromValue.flatMap { property.value(from: $0, model: isAdditive ? zero : model) } ?? (isAdditive ? zero : property.current(of: layer))
        var to = toValue.flatMap { property.value(from: $0, model: isAdditive ? zero : model) } ?? (isAdditive ? zero : model)
        if toValue == nil, let by = byValue.flatMap({ property.value(from: $0, model: isAdditive ? zero : model) }) { to = from.adding(by) }
        var entry = UIViewAnimationGroup.Entry(layer: layer, property: property.property, from: from, to: to)
        entry.start = window.lowerBound
        entry.end = window.upperBound
        entry.curve = window == 0...1 ? nil : curve
        entry.additive = isAdditive
        return [entry]
    }
}

/// How a keyframe animation moves between its keyframes.
public struct CAAnimationCalculationMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = CAAnimationCalculationMode(rawValue: "linear")
    public static let discrete = CAAnimationCalculationMode(rawValue: "discrete")
    public static let paced = CAAnimationCalculationMode(rawValue: "paced")
    public static let cubic = CAAnimationCalculationMode(rawValue: "cubic")
    public static let cubicPaced = CAAnimationCalculationMode(rawValue: "cubicPaced")
}

/// Whether a layer moving along a keyframe path turns to follow it.
public struct CAAnimationRotationMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let rotateAuto = CAAnimationRotationMode(rawValue: "auto")
    public static let rotateAutoReverse = CAAnimationRotationMode(rawValue: "autoReverse")
}

/// An animation through a series of values at `keyTimes` (evenly spread without any),
/// interpolated piecewise (`calculationMode` linear and cubic; discrete holds each value; paced
/// spreads the time by distance). A `path` moves a point property (`position`) along it, each
/// segment taking an equal share of the time (by length when paced), curves sampled along
/// their parameter; `rotationMode` turns the layer to the path's direction.
@preconcurrency @MainActor
open class CAKeyframeAnimation: CAPropertyAnimation {
    open var values: [Any]?
    open var keyTimes: [Double]?
    open var path: Path?
    open var calculationMode: CAAnimationCalculationMode = .linear
    open var rotationMode: CAAnimationRotationMode?
    /// Stored; each span uses the animation's own curve.
    open var timingFunctions: [CAMediaTimingFunction]?

    var paced: Bool { calculationMode == .paced || calculationMode == .cubicPaced }

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        guard let keyPath, let property = LayerKeyPath(keyPath) else { return [] }
        let model = property.value(of: layer)
        let base = isAdditive ? model.zero : model
        if let path, property.property == .position, property.component == .whole,
           let track = Self.track(path, keyTimes: keyTimes, paced: paced), !track.isEmpty {
            var entries = [entry(layer: layer, property: property.property, window: window,
                                 keyframes: track.map { ($0.time, AnimatableValue.point($0.point)) })]
            if let rotationMode, let turn = LayerKeyPath("transform.rotation") {
                let reverse = rotationMode == .rotateAutoReverse ? Double.pi : 0
                let transform = turn.value(of: layer)
                let angles = track.compactMap { sample in turn.value(from: sample.angle + reverse, model: transform).map { (sample.time, $0) } }
                if !angles.isEmpty {
                    var spin = entry(layer: layer, property: turn.property, window: window, keyframes: angles)
                    spin.additive = false
                    entries.append(spin)
                }
            }
            return entries
        }
        guard let values, !values.isEmpty else { return [] }
        let converted = values.compactMap { property.value(from: $0, model: base) }
        guard !converted.isEmpty else { return [] }
        let times: [Double]
        if keyTimes?.count == converted.count, !paced {
            times = keyTimes!
        } else if paced, let spread = Self.pacedTimes(converted) {
            times = spread
        } else {
            times = converted.indices.map { converted.count > 1 ? Double($0) / Double(converted.count - 1) : 0 }
        }
        return [entry(layer: layer, property: property.property, window: window, keyframes: Array(zip(times, converted)))]
    }

    private func entry(layer: CALayer, property: AnimatableProperty, window: ClosedRange<Double>, keyframes: [(Double, AnimatableValue)]) -> UIViewAnimationGroup.Entry {
        var entry = UIViewAnimationGroup.Entry(layer: layer, property: property, from: keyframes[0].1, to: keyframes[keyframes.count - 1].1)
        entry.start = window.lowerBound
        entry.end = window.upperBound
        entry.curve = window == 0...1 ? nil : curve
        entry.keyframes = keyframes
        entry.discrete = calculationMode == .discrete
        entry.additive = isAdditive
        return entry
    }

    /// Key times spread by the distance between successive values (numbers and points); nil
    /// for values without a distance or of no length.
    static func pacedTimes(_ values: [AnimatableValue]) -> [Double]? {
        guard values.count > 1 else { return values.isEmpty ? nil : [0] }
        var lengths: [Double] = [0]
        for index in 1..<values.count {
            let step: Double
            switch (values[index - 1], values[index]) {
            case (.scalar(let a), .scalar(let b)): step = abs(b - a)
            case (.point(let a), .point(let b)): step = distance(a, b)
            default: return nil
            }
            lengths.append(lengths[index - 1] + step)
        }
        guard let total = lengths.last, total > 0 else { return nil }
        return lengths.map { $0 / total }
    }

    /// The straight-line distance between two points.
    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// A sample along a keyframe path: when it is reached, where, and the path's direction there.
    struct PathSample { var time: Double; var point: CGPoint; var angle: Double }

    /// Curves are followed through this many points.
    static let curveSteps = 16

    /// The path as timed samples: each segment (line, curve, or a subpath's close) takes an equal
    /// share of the time, or the share of the given key times (one per segment end, the start
    /// included), or its share of the length when `paced`. Nil for a path with no segment.
    static func track(_ path: Path, keyTimes: [Double]?, paced: Bool) -> [PathSample]? {
        // Each segment as its points, the segment's start first.
        var segments: [[CGPoint]] = []
        var current: CGPoint?
        var subpathStart: CGPoint?
        var origin: CGPoint?
        func bezier(_ points: (CGFloat) -> CGPoint) -> [CGPoint] { (0...curveSteps).map { points(CGFloat($0) / CGFloat(curveSteps)) } }
        for element in path.elements {
            switch element {
            case .move(let to):
                current = to; subpathStart = to
                if origin == nil { origin = to }
            case .line(let to):
                let from = current ?? to
                segments.append([from, to]); current = to
            case .quadCurve(let to, let c):
                let p0 = current ?? to
                segments.append(bezier { t in
                    let u = 1 - t
                    return CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * to.x, y: u * u * p0.y + 2 * u * t * c.y + t * t * to.y)
                })
                current = to
            case .curve(let to, let c1, let c2):
                let p0 = current ?? to
                segments.append(bezier { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * to.x, y: a * p0.y + b * c1.y + c * c2.y + d * to.y)
                })
                current = to
            case .closeSubpath:
                if let from = current, let to = subpathStart, from != to { segments.append([from, to]) }
                current = subpathStart
            }
        }
        guard !segments.isEmpty else { return nil }
        func length(_ points: [CGPoint]) -> Double {
            zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
        }
        let total = segments.reduce(0) { $0 + length($1) }
        // The time each segment starts and ends.
        var bounds: [Double]
        if paced, total > 0 {
            bounds = [0]
            for segment in segments { bounds.append(bounds[bounds.count - 1] + length(segment) / total) }
        } else if let keyTimes, keyTimes.count == segments.count + 1 {
            bounds = keyTimes
        } else {
            bounds = (0...segments.count).map { Double($0) / Double(segments.count) }
        }
        var samples: [PathSample] = []
        for (index, segment) in segments.enumerated() {
            let (t0, t1) = (bounds[index], bounds[index + 1])
            let segmentLength = length(segment)
            var walked = 0.0
            for (step, point) in segment.enumerated() {
                if step > 0 { walked += distance(segment[step - 1], point) }
                // A segment's start repeats the previous one's end at the same time, with the new
                // direction, so a turn at a corner is sudden as Core Animation's is.
                // Within a segment: by length when paced, else along the curve's parameter.
                let fraction = paced ? (segmentLength > 0 ? walked / segmentLength : 1) : Double(step) / Double(segment.count - 1)
                let ahead = step + 1 < segment.count ? segment[step + 1] : point
                let behind = step > 0 ? segment[step - 1] : point
                let direction = ahead != point ? (point, ahead) : (behind, point)
                let angle = Double(_atan2(direction.1.y - direction.0.y, direction.1.x - direction.0.x))
                samples.append(PathSample(time: t0 + (t1 - t0) * fraction, point: point, angle: angle))
            }
        }
        return samples
    }
}

/// Several animations played together over the group's duration: each child runs in its own
/// window (its `beginTime` and `duration` as fractions of the group's), with its own curve.
@preconcurrency @MainActor
open class CAAnimationGroup: CAAnimation {
    open var animations: [CAAnimation]?

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        guard duration > 0 else { return [] }
        let span = window.upperBound - window.lowerBound
        return (animations ?? []).flatMap { child -> [UIViewAnimationGroup.Entry] in
            let start = window.lowerBound + span * min(1, max(0, child.beginTime / duration))
            let end = window.lowerBound + span * min(1, max(0, (child.beginTime + child.duration) / duration))
            return child.entries(for: layer, window: start...max(start, end))
        }
    }
}

/// A layer property an animation names: `opacity`, `position`, `position.x` / `.y`, `bounds`,
/// `bounds.size.width` / `.height`, `transform`, `transform.scale`, `transform.rotation` (`.z`),
/// `cornerRadius`, `borderWidth`, `backgroundColor`, `borderColor`, `shadowOpacity`.
struct LayerKeyPath {
    enum Component { case whole, x, y, width, height, scale, rotation }
    let property: AnimatableProperty
    let component: Component

    init?(_ keyPath: String) {
        switch keyPath {
        case "opacity": property = .opacity; component = .whole
        case "position": property = .position; component = .whole
        case "position.x": property = .position; component = .x
        case "position.y": property = .position; component = .y
        case "bounds": property = .bounds; component = .whole
        case "bounds.size.width": property = .bounds; component = .width
        case "bounds.size.height": property = .bounds; component = .height
        case "transform": property = .transform; component = .whole
        case "transform.scale", "transform.scale.xy": property = .transform; component = .scale
        case "transform.rotation", "transform.rotation.z": property = .transform; component = .rotation
        case "cornerRadius": property = .cornerRadius; component = .whole
        case "borderWidth": property = .borderWidth; component = .whole
        case "backgroundColor": property = .backgroundColor; component = .whole
        case "borderColor": property = .borderColor; component = .whole
        case "shadowOpacity": property = .shadowOpacity; component = .whole
        default: return nil
        }
    }

    /// The layer's model value of the property.
    @MainActor func value(of layer: CALayer) -> AnimatableValue {
        switch property {
        case .opacity: return .scalar(Double(layer.opacity))
        case .position: return .point(layer.position)
        case .bounds: return .rect(layer.bounds)
        case .transform: return .transform(layer.transform.affine)
        case .cornerRadius: return .scalar(Double(layer.cornerRadius))
        case .borderWidth: return .scalar(Double(layer.borderWidth))
        case .backgroundColor: return .color(layer.backgroundColor.flatMap { RGBA(cgColor: $0) })
        case .borderColor: return .color(layer.borderColor.flatMap { RGBA(cgColor: $0) })
        case .shadowOpacity: return .scalar(Double(layer.shadowOpacity))
        }
    }

    /// The value painting shows now (a running animation's, else the model's).
    @MainActor func current(of layer: CALayer) -> AnimatableValue {
        layer.presented(property, model: value(of: layer))
    }

    /// An animation value (a number, point, rect, colour or transform) as the property's value,
    /// a component (`position.x`, `transform.scale`) applied to the model.
    @MainActor func value(from any: Any, model: AnimatableValue) -> AnimatableValue? {
        let number: Double? = {
            switch any {
            case let value as Double: return value
            case let value as CGFloat: return Double(value)
            case let value as Float: return Double(value)
            case let value as Int: return Double(value)
            default: return nil
            }
        }()
        switch component {
        case .whole:
            switch property {
            case .opacity, .cornerRadius, .borderWidth, .shadowOpacity:
                return number.map { .scalar($0) }
            case .position:
                return (any as? CGPoint).map { .point($0) }
            case .bounds:
                return (any as? CGRect).map { .rect($0) }
            case .transform:
                if let transform = any as? CATransform3D { return .transform(transform.affine) }
                return (any as? CGAffineTransform).map { .transform($0) }
            case .backgroundColor, .borderColor:
                return Self.color(any).map { .color($0) }
            }
        case .x: return number.map { .point(CGPoint(x: CGFloat($0), y: model.point.y)) }
        case .y: return number.map { .point(CGPoint(x: model.point.x, y: CGFloat($0))) }
        case .width: return number.map { .rect(CGRect(origin: model.rect.origin, size: CGSize(width: CGFloat($0), height: model.rect.height))) }
        case .height: return number.map { .rect(CGRect(origin: model.rect.origin, size: CGSize(width: model.rect.width, height: CGFloat($0)))) }
        case .scale: return number.map { .transform(model.transform.scaledBy(x: CGFloat($0), y: CGFloat($0))) }
        case .rotation: return number.map { .transform(model.transform.rotated(by: CGFloat($0))) }
        }
    }
}

extension LayerKeyPath {
    /// A colour value: a `UIColor`, or a `CGColor` (a CoreFoundation type on Apple platforms,
    /// where `as?` cannot test it; the type id can).
    @MainActor static func color(_ any: Any) -> RGBA? {
        if let color = any as? UIColor { return color.rgba(for: .light) }
        #if canImport(CoreGraphics) && !os(WASI)
        if CFGetTypeID(any as CFTypeRef) == CGColor.typeID { return RGBA(cgColor: any as! CGColor) }
        return nil
        #else
        return (any as? CGColor).flatMap { RGBA(cgColor: $0) }
        #endif
    }
}

extension AnimatableValue {
    /// `byValue`: the sum with another value of the same kind (transforms concatenate, a
    /// colour's components add).
    func adding(_ other: AnimatableValue) -> AnimatableValue {
        switch (self, other) {
        case (.scalar(let a), .scalar(let b)): return .scalar(a + b)
        case (.point(let a), .point(let b)): return .point(CGPoint(x: a.x + b.x, y: a.y + b.y))
        case (.rect(let a), .rect(let b)): return .rect(CGRect(x: a.minX + b.minX, y: a.minY + b.minY, width: a.width + b.width, height: a.height + b.height))
        case (.transform(let a), .transform(let b)): return .transform(a.concatenating(b))
        case (.color(let a?), .color(let b?)): return .color(RGBA(red: min(1, a.red + b.red), green: min(1, a.green + b.green), blue: min(1, a.blue + b.blue), alpha: min(1, a.alpha + b.alpha)))
        default: return other
        }
    }

    /// The additive identity of this value's kind (a zero scalar, point or rect, the identity
    /// transform, a clear colour).
    var zero: AnimatableValue {
        switch self {
        case .scalar: return .scalar(0)
        case .point: return .point(.zero)
        case .rect: return .rect(.zero)
        case .transform: return .transform(.identity)
        case .color: return .color(RGBA(red: 0, green: 0, blue: 0, alpha: 0))
        }
    }
}

extension CALayer {
    /// Adds an explicit animation: its presented value runs from the start; the model stays.
    public func add(_ anim: CAAnimation, forKey key: String?) {
        guard let group = anim.makeGroup(for: self) else { return }
        let name = key ?? "animation\(explicitAnimations.count)"
        removeAnimation(forKey: name)
        explicitAnimations[name] = (anim, group)
        anim.delegate?.animationDidStart(anim)
        group.completion = { [weak self, weak anim, weak group] finished in
            guard let anim else { return }
            if let self, let group, self.explicitAnimations[name]?.group === group, !group.retainsFinalValue { self.explicitAnimations.removeValue(forKey: name) }
            anim.delegate?.animationDidStop(anim, finished: finished)
        }
        UIKitScene.shared.add(group)
    }

    public func removeAnimation(forKey key: String) {
        guard let entry = explicitAnimations.removeValue(forKey: key) else { return }
        entry.group.removeFromLayers()
        entry.group.completion = nil
        UIKitScene.shared.animationGroups.removeAll { $0 === entry.group }
        entry.animation.delegate?.animationDidStop(entry.animation, finished: false)
        setNeedsDisplay()
    }

    public func removeAllAnimations() {
        for key in Array(explicitAnimations.keys) { removeAnimation(forKey: key) }
    }

    public func animation(forKey key: String) -> CAAnimation? { explicitAnimations[key]?.animation }
    public func animationKeys() -> [String]? { explicitAnimations.isEmpty ? nil : Array(explicitAnimations.keys) }
}

/// A grouping of Core Animation property changes: standalone layers' implicit animations run
/// with the transaction's duration (0.25 s by default) unless actions are disabled; the
/// completion block runs when they end. Changes outside any transaction join an implicit one
/// the scene commits at its next frame, as Core Animation commits at the end of the run loop.
@preconcurrency @MainActor
public enum CATransaction {
    final class Transaction {
        var duration: Double = 0.25
        var disableActions = false
        var timingFunction: CAMediaTimingFunction?
        var completion: (() -> Void)?
        var group: UIViewAnimationGroup?
        var implicit = false
    }

    private static var stack: [Transaction] = []
    private static var pending: Transaction?

    public static func begin() { stack.append(Transaction()) }

    public static func commit() {
        guard let transaction = stack.popLast() else { return }
        finish(transaction)
    }

    /// Commits every open transaction (and the implicit one).
    public static func flush() {
        while !stack.isEmpty { commit() }
        commitImplicit()
    }

    public static func animationDuration() -> Double { stack.last?.duration ?? 0.25 }
    public static func setAnimationDuration(_ duration: Double) { stack.last?.duration = duration }
    public static func disableActions() -> Bool { stack.last?.disableActions ?? false }
    public static func setDisableActions(_ flag: Bool) { stack.last?.disableActions = flag }
    public static func animationTimingFunction() -> CAMediaTimingFunction? { stack.last?.timingFunction }
    public static func setAnimationTimingFunction(_ function: CAMediaTimingFunction?) { stack.last?.timingFunction = function }
    public static func completionBlock() -> (() -> Void)? { stack.last?.completion }
    public static func setCompletionBlock(_ block: (() -> Void)?) { stack.last?.completion = block }

    /// The group a standalone layer's property change joins now, if actions are enabled.
    static func implicitGroup() -> UIViewAnimationGroup? {
        let transaction: Transaction
        if let open = stack.last {
            transaction = open
        } else {
            if pending == nil {
                let implicit = Transaction()
                implicit.implicit = true
                pending = implicit
                UIKitScene.shared.setNeedsFrame()
            }
            transaction = pending!
        }
        guard !transaction.disableActions else { return nil }
        if transaction.group == nil {
            transaction.group = UIViewAnimationGroup(duration: transaction.duration, delay: 0, curve: transaction.timingFunction?.curve.curve ?? .cubic(0.25, 0.1, 0.25, 1))
        }
        return transaction.group
    }

    /// The scene commits the implicit transaction before advancing a frame.
    static func commitImplicit() {
        guard let transaction = pending else { return }
        pending = nil
        finish(transaction)
    }

    private static func finish(_ transaction: Transaction) {
        if let group = transaction.group, !group.entries.isEmpty {
            let completion = transaction.completion
            group.completion = { _ in completion?() }
            UIKitScene.shared.add(group)
        } else if let completion = transaction.completion {
            UIKitScene.shared.schedule(after: 0) { completion() }
        }
    }
}
