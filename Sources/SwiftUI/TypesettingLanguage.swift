// `typesettingLanguage(_:isEnabled:)` takes a `Locale.Language`, which on wasm is
// WebFoundationFormats' (the `FoundationFormats` trait), so it lives here beside that module's
// re-export rather than in SwiftUIWebCore, which links only WebFoundation.
#if !os(WASI) || FoundationFormats
import SwiftUIWebCore
#if os(WASI)
import WebFoundationFormats
#elseif canImport(Darwin)
import Foundation
#else
import WebFoundation
#endif

extension View {
    /// Sets the language whose line heights and glyph forms the text in this view is set for
    /// (Mlem sets English on its titles). The browser sets each run for its own script, so the
    /// language is accepted and the text is laid out as before.
    nonisolated public func typesettingLanguage(_ language: Locale.Language, isEnabled: Bool = true) -> some View { self }

    /// Sets how the typesetting language of the text in this view is chosen (accepted; the
    /// browser sets each run for its own script).
    nonisolated public func typesettingLanguage(_ language: TypesettingLanguage, isEnabled: Bool = true) -> some View { self }
}

extension Text {
    /// Sets the language this text is set for (accepted; the browser sets each run for its own script).
    public func typesettingLanguage(_ language: Locale.Language, isEnabled: Bool = true) -> Text { self }

    /// Sets how the typesetting language of this text is chosen (accepted, as above).
    public func typesettingLanguage(_ language: TypesettingLanguage, isEnabled: Bool = true) -> Text { self }
}

/// Defines how the typesetting language is determined for text.
public struct TypesettingLanguage: Equatable, Sendable {
    package let language: Locale.Language?

    /// Automatic language behavior: the language comes from the text's own script.
    public static let automatic = TypesettingLanguage(language: nil)

    /// Use an explicit language.
    public static func explicit(_ language: Locale.Language) -> TypesettingLanguage {
        TypesettingLanguage(language: language)
    }
}
#endif
