// The rest of GraphicsContext's surface: its own blend modes (Core Graphics' set, Porter-Duff
// operators included), the option sets' element types, shader and projection filters, the
// backdrop, mesh, palette and shader shadings, a resolved text's shading and last baseline, and
// clipping to a drawn layer.

extension GraphicsContext {
    /// The ways that drawing composites with what is already in the context: the separable and
    /// non-separable modes a view's `blendMode` takes, plus the Porter-Duff operators.
    ///
    /// The Porter-Duff operators composite as Core Graphics' do (`canvas/porter-duff`): a fill
    /// or stroke changes the canvas inside its shape only, so `copy` replaces what is under the
    /// shape and `destinationIn` keeps the canvas whole outside it. `clear` erases under the
    /// shape whatever the shading's alpha (a fill or stroke with a colour; other drawing erases
    /// by its own alpha, as `destinationOut` does).
    public struct BlendMode: RawRepresentable, Equatable, Sendable {
        public typealias RawValue = Int32
        public let rawValue: Int32
        public init(rawValue: Int32) { self.rawValue = rawValue }

        public static var normal: BlendMode { BlendMode(rawValue: 0) }
        public static var multiply: BlendMode { BlendMode(rawValue: 1) }
        public static var screen: BlendMode { BlendMode(rawValue: 2) }
        public static var overlay: BlendMode { BlendMode(rawValue: 3) }
        public static var darken: BlendMode { BlendMode(rawValue: 4) }
        public static var lighten: BlendMode { BlendMode(rawValue: 5) }
        public static var colorDodge: BlendMode { BlendMode(rawValue: 6) }
        public static var colorBurn: BlendMode { BlendMode(rawValue: 7) }
        public static var softLight: BlendMode { BlendMode(rawValue: 8) }
        public static var hardLight: BlendMode { BlendMode(rawValue: 9) }
        public static var difference: BlendMode { BlendMode(rawValue: 10) }
        public static var exclusion: BlendMode { BlendMode(rawValue: 11) }
        public static var hue: BlendMode { BlendMode(rawValue: 12) }
        public static var saturation: BlendMode { BlendMode(rawValue: 13) }
        public static var color: BlendMode { BlendMode(rawValue: 14) }
        public static var luminosity: BlendMode { BlendMode(rawValue: 15) }
        public static var clear: BlendMode { BlendMode(rawValue: 16) }
        public static var copy: BlendMode { BlendMode(rawValue: 17) }
        public static var sourceIn: BlendMode { BlendMode(rawValue: 18) }
        public static var sourceOut: BlendMode { BlendMode(rawValue: 19) }
        public static var sourceAtop: BlendMode { BlendMode(rawValue: 20) }
        public static var destinationOver: BlendMode { BlendMode(rawValue: 21) }
        public static var destinationIn: BlendMode { BlendMode(rawValue: 22) }
        public static var destinationOut: BlendMode { BlendMode(rawValue: 23) }
        public static var destinationAtop: BlendMode { BlendMode(rawValue: 24) }
        public static var xor: BlendMode { BlendMode(rawValue: 25) }
        public static var plusDarker: BlendMode { BlendMode(rawValue: 26) }
        public static var plusLighter: BlendMode { BlendMode(rawValue: 27) }

        /// The display list's mode this composites as (nil for a raw value no mode has).
        package var _displayMode: WebGraphics.BlendMode? {
            switch rawValue {
            case 0: return .normal
            case 1: return .multiply
            case 2: return .screen
            case 3: return .overlay
            case 4: return .darken
            case 5: return .lighten
            case 6: return .colorDodge
            case 7: return .colorBurn
            case 8: return .softLight
            case 9: return .hardLight
            case 10: return .difference
            case 11: return .exclusion
            case 12: return .hue
            case 13: return .saturation
            case 14: return .color
            case 15: return .luminosity
            case 16, 23: return .destinationOut
            case 17: return .copy
            case 18: return .sourceIn
            case 19: return .sourceOut
            case 20: return .sourceAtop
            case 21: return .destinationOver
            case 22: return .destinationIn
            case 24: return .destinationAtop
            case 25: return .xor
            case 26: return .plusDarker
            case 27: return .plusLighter
            default: return nil
            }
        }
    }
}

extension GraphicsContext.BlurOptions {
    public typealias Element = GraphicsContext.BlurOptions
    public typealias ArrayLiteralElement = GraphicsContext.BlurOptions
}

extension GraphicsContext.ClipOptions {
    public typealias Element = GraphicsContext.ClipOptions
    public typealias ArrayLiteralElement = GraphicsContext.ClipOptions
}

extension GraphicsContext.FilterOptions {
    public typealias Element = GraphicsContext.FilterOptions
    public typealias ArrayLiteralElement = GraphicsContext.FilterOptions
}

extension GraphicsContext.GradientOptions {
    public typealias Element = GraphicsContext.GradientOptions
    public typealias ArrayLiteralElement = GraphicsContext.GradientOptions
}

extension GraphicsContext.ShadowOptions {
    public typealias Element = GraphicsContext.ShadowOptions
    public typealias ArrayLiteralElement = GraphicsContext.ShadowOptions
}

extension GraphicsContext.Filter {
    /// Runs `shader` over each pixel's colour. Shaders don't run in a browser (see `Shader`), so
    /// the drawing is unchanged.
    public static func colorShader(_ shader: Shader) -> GraphicsContext.Filter { GraphicsContext.Filter(kind: .none) }

    /// Runs `shader` to move each pixel; the drawing is unchanged here.
    public static func distortionShader(_ shader: Shader, maxSampleOffset: CGSize) -> GraphicsContext.Filter { GraphicsContext.Filter(kind: .none) }

    /// Runs `shader` over the drawn layer; the drawing is unchanged here.
    public static func layerShader(_ shader: Shader, maxSampleOffset: CGSize) -> GraphicsContext.Filter { GraphicsContext.Filter(kind: .none) }

    /// Transforms each drawing operation that follows by `matrix`, in the canvas's space. The
    /// affine part applies; a perspective component is dropped.
    public static func projectionTransform(_ matrix: ProjectionTransform) -> GraphicsContext.Filter {
        GraphicsContext.Filter(kind: .transform(matrix.affine))
    }
}

extension GraphicsContext.Shading {
    /// What is already drawn behind. A canvas records its drawing rather than reading pixels back,
    /// so the backdrop fills with nothing.
    public static var backdrop: GraphicsContext.Shading { GraphicsContext.Shading(kind: .color(.clear)) }

    /// Fills with a mesh gradient, resolved against the filled path's bounds.
    public static func meshGradient(_ gradient: MeshGradient) -> GraphicsContext.Shading { GraphicsContext.Shading(kind: .style(gradient)) }

    /// A palette of shadings for layered symbols; single-layer drawing uses the first.
    public static func palette(_ array: [GraphicsContext.Shading]) -> GraphicsContext.Shading { array.first ?? .foreground }

    /// Fills with a shader. Shaders don't run in a browser, so this fills as a shader style does.
    public static func shader(_ shader: Shader, bounds: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> GraphicsContext.Shading {
        GraphicsContext.Shading(kind: .style(shader))
    }
}

extension GraphicsContext.ResolvedText {
    /// The shading the text draws with: `.foreground`, the default, keeps each run's own colour;
    /// anything else replaces them.
    public var shading: GraphicsContext.Shading {
        get { _shading ?? .foreground }
        set {
            if case .foreground = newValue.kind { _shading = nil } else { _shading = newValue }
        }
    }

    /// The last baseline of the text when drawn in the given amount of space.
    public func lastBaseline(in size: CGSize) -> CGFloat {
        _runOnMainActor((self, size)) { pair in
            pair.0.layout(width: pair.1.width.isFinite ? pair.1.width : nil).lastBaseline
        }
    }
}

extension GraphicsContext {
    /// Clips what follows to the alpha of a layer that `content` draws, scaled by `opacity`. The
    /// `inverse` option is accepted; the layer always masks by its own alpha.
    public mutating func clipToLayer(opacity: Double = 1, options: GraphicsContext.ClipOptions = ClipOptions(),
                                     content: (inout GraphicsContext) throws -> Void) rethrows {
        let mark = _runOnMainActor(recorder) { $0.list.commands.count }
        var layer = self
        layer.opacity = 1
        layer.blendMode = .normal
        layer.filters = []
        layer.clips = []
        layer.layerMasks = []
        do {
            try content(&layer)
        } catch {
            // A layer that throws masks nothing; what it drew goes with it.
            _runOnMainActor((recorder, mark)) { pair in pair.0.list.commands.removeSubrange(pair.1...) }
            throw error
        }
        let recorded: [DisplayCommand] = _runOnMainActor((recorder, mark)) { pair in
            let commands = Array(pair.0.list.commands[pair.1...])
            pair.0.list.commands.removeSubrange(pair.1...)
            return commands
        }
        guard opacity < 1 else {
            layerMasks.append(recorded)
            return
        }
        layerMasks.append([.beginGroup(opacity: max(opacity, 0))] + recorded + [.endGroup])
    }
}
