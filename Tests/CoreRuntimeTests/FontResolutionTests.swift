// Font traits switched on and off, `pointSize(_:)`, and `Font.resolve(in:)` against the
// environment's `fontResolutionContext` (Docs/elements/Text.md, "Fonts").
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
@Suite struct FontResolutionTests {
    private func context(_ size: DynamicTypeSize = .large, profile: PlatformProfile = .iOS) -> Font.Context {
        var environment = EnvironmentValues()
        environment.platformProfile = profile
        environment.dynamicTypeSize = size
        return environment.fontResolutionContext
    }

    @Test func aContextFollowsTheEnvironment() {
        #expect(context() == context())
        #expect(context() != context(.xxxLarge))
        #expect(context() != context(profile: .macOS))
        #expect(Set([context(), context(), context(.xxxLarge)]).count == 2)
        #expect(context().debugDescription == "Font.Context(profile: iOS, dynamicTypeSize: \(DynamicTypeSize.large.rawValue))")
    }

    @Test func textStylesResolveAtTheDynamicTypeSize() {
        let body = Font.body.resolve(in: context())
        #expect(body.pointSize == 17 && body.weight == .regular && !body.isBold && !body.isItalic)
        #expect(body.width == .standard && body.leading == .standard)
        #expect(Font.body.resolve(in: context(.xxxLarge)).pointSize == Font.body.resolve(profile: .iOS, dynamicTypeSize: .xxxLarge).size)
        #expect(Font.headline.resolve(in: context()).isBold)
        #expect(Font.default.resolve(in: context()) == Font.body.resolve(in: context()))
    }

    @Test func theDefaultFontFollowsTheEnvironmentsFont() {
        // Under `.font(.system(size: 32))`, `Font.default` resolves to 32 points (#749), and
        // to the body style when no view sets a font.
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        #expect(Font.default.resolve(in: environment.fontResolutionContext).pointSize == 17)
        environment.font = .system(size: 32)
        let context = environment.fontResolutionContext
        #expect(Font.default.resolve(in: context).pointSize == 32)
        #expect(Font.default.bold().resolve(in: context).isBold)
        #expect(Font.default.bold().resolve(in: context).pointSize == 32)
        environment.font = .system(size: 20)
        #expect(Font.default.resolve(in: environment.fontResolutionContext).pointSize == 20)
        #expect(environment.fontResolutionContext != context)
        // Other fonts ignore it, and an environment font of `.default` falls back to body.
        #expect(Font.title.resolve(in: context).pointSize == Font.title.resolve(in: self.context()).pointSize)
        environment.font = .default
        #expect(Font.default.resolve(in: environment.fontResolutionContext).pointSize == 17)
    }

    @Test func traitsSwitchOnAndOff() {
        let on = Font.body.bold(true).italic(true).monospaced(true).width(.condensed).leading(.tight).resolve(in: context())
        #expect(on.isBold && on.isItalic && on.isMonospaced && on.width == .condensed && on.leading == .tight)
        let off = Font.body.bold().italic().monospaced().bold(false).italic(false).monospaced(false).resolve(in: context())
        #expect(!off.isBold && !off.isItalic && !off.isMonospaced)
        #expect(Font.body.bold(false) == Font.body)
    }

    @Test func smallCapsByCase() {
        let both = Font.body.smallCaps().resolve(in: context())
        #expect(both.isSmallCaps && both.isLowercaseSmallCaps && both.isUppercaseSmallCaps)
        let lower = Font.body.lowercaseSmallCaps().resolve(in: context())
        #expect(lower.isLowercaseSmallCaps && !lower.isUppercaseSmallCaps && !lower.isSmallCaps)
        let upper = Font.body.uppercaseSmallCaps(true).resolve(in: context())
        #expect(upper.isUppercaseSmallCaps && !upper.isLowercaseSmallCaps)
        #expect(!Font.body.smallCaps(true).smallCaps(false).resolve(in: context()).isSmallCaps)
    }

    @Test func aPointSizeReplacesTheStylesSize() {
        #expect(Font.body.pointSize(30).resolve(in: context()).pointSize == 30)
        #expect(Font.body.pointSize(30).resolve(in: context(.xxxLarge)).pointSize == 30)
        #expect(Font.body.pointSize(30).resolve(profile: .iOS).textStyle == nil)
        #expect(Font.system(size: 12).pointSize(20).scaled(by: 2).resolve(in: context()).pointSize == 40)
    }
}
#endif
