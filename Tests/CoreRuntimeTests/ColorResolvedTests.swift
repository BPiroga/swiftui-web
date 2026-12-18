// `Color.Resolved` (iOS 17): `resolve(in:)` gives a colour's sRGB components in an environment,
// as IceCubes' theme and Thunderbird's design system use it, and a resolved colour is a colour
// and a shape style again.
import Testing
import SwiftUI
import SwiftUIWebCore
import WebFoundation

@Suite @MainActor struct ColorResolvedTests {
    @Test func resolvesComponents() {
        let resolved: Color.Resolved = Color(red: 1, green: 0.5, blue: 0, opacity: 0.25).resolve(in: EnvironmentValues())
        #expect(resolved == Color.Resolved(red: 1, green: 0.5, blue: 0, opacity: 0.25))
        #expect(resolved.description == "#FF800040")
        let luminance = 0.299 * resolved.red + 0.587 * resolved.green + 0.114 * resolved.blue
        #expect(abs(luminance - 0.5925) < 0.0001)
    }

    @Test func dynamicColoursResolvePerAppearance() {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        let primaryLight: Color.Resolved = Color.primary.resolve(in: light)
        let primaryDark: Color.Resolved = Color.primary.resolve(in: dark)
        #expect(primaryLight != primaryDark)
        // A fixed colour is the same in both. (Typed, since this package also sees the RGBA overload.)
        let red: Color.Resolved = Color(red: 1, green: 0, blue: 0).resolve(in: light)
        let redDark: Color.Resolved = Color(red: 1, green: 0, blue: 0).resolve(in: dark)
        #expect(red == redDark)
    }

    @Test func linearComponentsAndRoundTrips() throws {
        let mid = Color.Resolved(colorSpace: .sRGBLinear, red: 0.214, green: 0, blue: 1)
        #expect(abs(mid.red - 0.5) < 0.001)
        #expect(abs(mid.linearRed - 0.214) < 0.001)
        #expect(mid.green == 0 && mid.blue == 1)
        let color = Color(mid)
        let back: Color.Resolved = color.resolve(in: EnvironmentValues())
        #expect(abs(back.red - mid.red) < 0.0001)
        let encoded = try JSONEncoder().encode(mid)
        #expect(try JSONDecoder().decode(Color.Resolved.self, from: encoded) == mid)
    }

    @Test func aResolvedColourIsAShapeStyle() {
        let style: any ShapeStyle = Color.Resolved(red: 0, green: 0, blue: 1)
        #expect(style._asColor == Color(red: 0, green: 0, blue: 1))
        #expect(Color.Resolved(red: 0, green: 0, blue: 1).resolveColor(in: EnvironmentValues()) == RGBA(red: 0, green: 0, blue: 1))
    }

    @Test func hdrResolvedColours() throws {
        let hdr = Color(red: 1, green: 0.5, blue: 0).headroom(2).resolveHDR(in: EnvironmentValues())
        #expect(hdr.red == 1 && hdr.green == 0.5 && hdr.opacity == 1 && hdr.headroom == nil)
        var bright = Color.ResolvedHDR(Color.Resolved(red: 0, green: 0, blue: 1), headroom: 1.5)
        bright.linearRed = 0.214
        #expect(abs(bright.red - 0.5) < 0.001 && bright.description == bright.base.description && bright.description.hasSuffix("00FFFF"))
        let back = try JSONDecoder().decode(Color.ResolvedHDR.self, from: JSONEncoder().encode(bright))
        #expect(back == bright && back.headroom == 1.5)
        let style: any ShapeStyle = bright
        #expect(style._asColor == Color(bright.base))
    }
}
