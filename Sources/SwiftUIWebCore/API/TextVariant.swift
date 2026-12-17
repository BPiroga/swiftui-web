// Text size variants (`Text.textVariant(_:)`). SwiftUI lets text such as `Text(_:format:)` pick a
// shorter string when the widest one does not fit. Text here always draws its widest variant,
// which is what `.fixed`, the default, asks for, so the preference is accepted and kept as is.

/// A way of choosing which size variant of a text to show.
public protocol TextVariantPreference: Sendable {}

/// The default preference: text always shows its largest variant.
public struct FixedTextVariant: TextVariantPreference {
    nonisolated public init() {}
}

/// A preference that lets text choose a smaller variant to fit the space it is offered.
public struct SizeDependentTextVariant: TextVariantPreference {
    nonisolated public init() {}
}

extension TextVariantPreference where Self == FixedTextVariant {
    /// Always chooses the largest available variant.
    public static var fixed: FixedTextVariant { FixedTextVariant() }
}

extension TextVariantPreference where Self == SizeDependentTextVariant {
    /// Takes the available space into account when choosing the variant.
    public static var sizeDependent: SizeDependentTextVariant { SizeDependentTextVariant() }
}

extension Text {
    /// Controls how this text chooses among its size variants. The browser draws the widest
    /// variant, so the text is returned unchanged.
    public func textVariant<V: TextVariantPreference>(_ preference: V) -> Text { self }
}
