// Font traits switched on and off, an explicit point size, and resolving a font against a
// context (Docs/elements/Text.md, "Fonts"): `Font.Context` and `Font.Resolved`.

extension Font {
    /// The font for the current context: the environment's font when a view sets one, and
    /// otherwise the font iOS text uses when nothing sets one, the body text style.
    public static let `default`: Font = {
        var font = Font.body
        font.modifiers.followsEnvironment = true
        return font
    }()

    /// Turns the bold trait on or off.
    public func bold(_ isActive: Bool) -> Font { var f = self; f.modifiers.bold = isActive; return f }
    /// Turns the italic trait on or off.
    public func italic(_ isActive: Bool) -> Font { var f = self; f.modifiers.italic = isActive; return f }
    /// Turns the monospaced design on or off.
    public func monospaced(_ isActive: Bool) -> Font { var f = self; f.modifiers.monospaced = isActive; return f }
    /// Turns small capitals on or off, for lowercase and uppercase letters alike.
    public func smallCaps(_ isActive: Bool) -> Font {
        var f = self
        f.modifiers.lowercaseSmallCaps = isActive
        f.modifiers.uppercaseSmallCaps = isActive
        return f
    }
    /// Turns small capitals for lowercase letters on or off.
    public func lowercaseSmallCaps(_ isActive: Bool) -> Font { var f = self; f.modifiers.lowercaseSmallCaps = isActive; return f }
    /// Turns small capitals for uppercase letters on or off.
    public func uppercaseSmallCaps(_ isActive: Bool) -> Font { var f = self; f.modifiers.uppercaseSmallCaps = isActive; return f }
    /// The same font at a point size of its own; a text style no longer scales it.
    public func pointSize(_ size: CGFloat) -> Font { var f = self; f.modifiers.pointSize = size; return f }

    /// What a font resolves against: the platform's text styles, the Dynamic Type size and the
    /// legibility weight. Read one from `EnvironmentValues.fontResolutionContext`.
    public struct Context: Hashable, Sendable, CustomDebugStringConvertible {
        package var profile: PlatformProfile
        package var dynamicTypeSize: DynamicTypeSize
        package var legibilityWeight: LegibilityWeight?
        /// The font a view set on this environment, which `Font.default` resolves to.
        package var font: Font?

        package init(profile: PlatformProfile, dynamicTypeSize: DynamicTypeSize, legibilityWeight: LegibilityWeight?, font: Font? = nil) {
            self.profile = profile
            self.dynamicTypeSize = dynamicTypeSize
            self.legibilityWeight = legibilityWeight
            self.font = font
        }

        public static func == (a: Context, b: Context) -> Bool {
            a.profile.name == b.profile.name && a.dynamicTypeSize == b.dynamicTypeSize && a.legibilityWeight == b.legibilityWeight
                && a.font == b.font
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(profile.name)
            hasher.combine(dynamicTypeSize)
            hasher.combine(legibilityWeight)
            hasher.combine(font)
        }

        public var debugDescription: String {
            "Font.Context(profile: \(profile.name), dynamicTypeSize: \(dynamicTypeSize.rawValue))"
        }
    }

    /// A font resolved against a context: its point size, weight, width, leading and traits.
    public struct Resolved: Hashable, Sendable {
        public let pointSize: CGFloat
        public let weight: Font.Weight
        public let width: Font.Width
        public let leading: Font.Leading
        /// The weight is semibold or heavier, or the bold trait is on.
        public let isBold: Bool
        public let isItalic: Bool
        public let isMonospaced: Bool
        public let isLowercaseSmallCaps: Bool
        public let isUppercaseSmallCaps: Bool
        /// Small capitals for lowercase and uppercase letters alike.
        public var isSmallCaps: Bool { isLowercaseSmallCaps && isUppercaseSmallCaps }
    }

    /// Resolves the font against a context.
    public func resolve(in context: Context) -> Resolved {
        if modifiers.followsEnvironment, let inherited = context.font, !inherited.modifiers.followsEnvironment {
            return inherited.applyingChanges(of: modifiers).resolve(in: context)
        }
        // As text draws it: the profile's text styles at the Dynamic Type size.
        let font = resolve(profile: context.profile, dynamicTypeSize: context.dynamicTypeSize)
        return Resolved(pointSize: font.size, weight: font.weight, width: modifiers.width ?? .standard,
                        leading: modifiers.leading ?? .standard,
                        isBold: modifiers.bold || font.weight.value >= Font.Weight.semibold.value,
                        isItalic: font.italic, isMonospaced: font.family == "system-monospaced",
                        isLowercaseSmallCaps: modifiers.lowercaseSmallCaps, isUppercaseSmallCaps: modifiers.uppercaseSmallCaps)
    }
}

extension Font {
    /// This font with the modifiers that `changes` sets away from a plain font's laid over it,
    /// so `Font.default.bold()` is the environment's font made bold.
    fileprivate func applyingChanges(of changes: Modifiers) -> Font {
        let plain = Modifiers()
        var font = self
        if let weight = changes.weight { font.modifiers.weight = weight }
        if changes.bold != plain.bold { font.modifiers.bold = changes.bold }
        if changes.italic != plain.italic { font.modifiers.italic = changes.italic }
        if changes.monospacedDigit != plain.monospacedDigit { font.modifiers.monospacedDigit = changes.monospacedDigit }
        if changes.monospaced != plain.monospaced { font.modifiers.monospaced = changes.monospaced }
        if let width = changes.width { font.modifiers.width = width }
        if let leading = changes.leading { font.modifiers.leading = leading }
        if changes.lowercaseSmallCaps != plain.lowercaseSmallCaps { font.modifiers.lowercaseSmallCaps = changes.lowercaseSmallCaps }
        if changes.uppercaseSmallCaps != plain.uppercaseSmallCaps { font.modifiers.uppercaseSmallCaps = changes.uppercaseSmallCaps }
        if let size = changes.pointSize { font.modifiers.pointSize = size }
        if changes.scale != plain.scale { font.modifiers.scale *= changes.scale }
        return font
    }
}

extension EnvironmentValues {
    /// What fonts in this environment resolve against.
    public var fontResolutionContext: Font.Context {
        Font.Context(profile: platformProfile, dynamicTypeSize: dynamicTypeSize, legibilityWeight: legibilityWeight, font: font)
    }
}
