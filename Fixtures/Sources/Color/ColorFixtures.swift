// Named colours from Fixtures/Assets.xcassets colour sets (float, hex and integer components;
// the light variant of a set that also has a dark one).
import SwiftUI
import FixtureKit

public enum ColorFixtures {
    public static let named = Fixture("color/named", size: CGSize(width: 340, height: 120)) {
        HStack(spacing: 8) {
            Color("Accent").frame(width: 60, height: 60).probe("accent")
            Color("Panel").frame(width: 60, height: 60).probe("panel")
            Color("Warm").frame(width: 60, height: 60).probe("warm")
            Rectangle().fill(Color("Accent")).frame(width: 60, height: 60).probe("shape")
            Text("Hg").foregroundStyle(Color("Accent")).probe("text")
        }
        .probe("row")
    }

    /// Colours given in Display P3 and in linear sRGB, in code (row 1) and as colour sets
    /// (row 2). Row 1: P3 inside sRGB's gamut, the three P3 primaries (outside it), a P3 gray,
    /// a half-opaque P3 colour, linear sRGB. Row 2: the sets Lagoon (P3 inside the gamut),
    /// Neon (P3 outside it) and Haze (linear); a canvas filling with the shading forms that
    /// name Display P3 (left: components; right: a P3 white over a linear white); one with the
    /// linear form (left), the sRGB form and a P3 `Color` (right); gradients from red to blue
    /// in P3 and in sRGB.
    public static let spaces = Fixture("color/spaces", size: CGSize(width: 400, height: 130)) {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Color(.displayP3, red: 0.3, green: 0.6, blue: 0.8).frame(width: 40, height: 40).probe("p3")
                Color(.displayP3, red: 1, green: 0, blue: 0).frame(width: 40, height: 40).probe("p3Red")
                Color(.displayP3, red: 0, green: 1, blue: 0).frame(width: 40, height: 40).probe("p3Green")
                Color(.displayP3, red: 0, green: 0, blue: 1).frame(width: 40, height: 40).probe("p3Blue")
                Color(.displayP3, white: 0.5).frame(width: 40, height: 40).probe("p3Gray")
                Color(.displayP3, red: 0.9, green: 0.2, blue: 0.4, opacity: 0.5).frame(width: 40, height: 40).probe("p3Half")
                Color(.sRGBLinear, red: 0.3, green: 0.6, blue: 0.8).frame(width: 40, height: 40).probe("linear")
            }
            HStack(spacing: 8) {
                Color("Lagoon").frame(width: 40, height: 40).probe("lagoon")
                Color("Neon").frame(width: 40, height: 40).probe("neon")
                Color("Haze").frame(width: 40, height: 40).probe("haze")
                Canvas { context, size in
                    context.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 40)), with: .color(.displayP3, red: 0.8, green: 0.5, blue: 0.2))
                    context.fill(Path(CGRect(x: 20, y: 0, width: 20, height: 20)), with: .color(.displayP3, white: 0.5))
                    context.fill(Path(CGRect(x: 20, y: 20, width: 20, height: 20)), with: .color(.sRGBLinear, white: 0.5))
                }
                .frame(width: 40, height: 40).probe("shading")
                Canvas { context, size in
                    context.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 40)), with: .color(.sRGBLinear, red: 0.8, green: 0.5, blue: 0.2))
                    context.fill(Path(CGRect(x: 20, y: 0, width: 20, height: 20)), with: .color(.sRGB, red: 0.8, green: 0.5, blue: 0.2))
                    context.fill(Path(CGRect(x: 20, y: 20, width: 20, height: 20)), with: .color(Color(.displayP3, red: 0.8, green: 0.5, blue: 0.2)))
                }
                .frame(width: 40, height: 40).probe("shadings")
                Rectangle().fill(LinearGradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 60, height: 40).probe("gradientS")
                Rectangle().fill(LinearGradient(colors: [Color(.displayP3, red: 1, green: 0, blue: 0), Color(.displayP3, red: 0, green: 0, blue: 1)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 60, height: 40).probe("gradient")
            }
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [named, spaces]
}
