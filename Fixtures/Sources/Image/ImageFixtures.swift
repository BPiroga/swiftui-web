// Image fixtures: named images from Fixtures/Assets.xcassets (the asset catalog format Xcode
// writes), intrinsic sizes, resizing, aspect ratio, template tinting, stack spacing, tiling and
// cap insets, and a behaviour fixture that swaps the image name.
import SwiftUI
import FixtureKit

/// Drives `image/swap`: the image shown follows `name`.
@Observable
public final class ImageNameModel {
    public var name = "swatch"
    public init() {}
}

public enum ImageFixtures {
    /// Intrinsic sizes: pixels ÷ scale for 1×+2×, 2×-only and JPEG sets; folder namespaces; the
    /// mac idiom over universal; the light appearance; a missing name is 0 × 0.
    public static let intrinsic = Fixture("image/intrinsic", size: CGSize(width: 300, height: 200)) {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 4) {
                Image("swatch").probe("swatch")
                Image("tall").probe("tall")
                Image("photo").probe("photo")
            }
            .probe("row1")
            HStack(alignment: .top, spacing: 4) {
                Image("Folder/nested").probe("nested")
                Image("loose").probe("loose")
                Image("badge").probe("badge")
                Image("dual").probe("dual")
                Image("missing").probe("missing")
                Image("nested").probe("wrongNamespace")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// `resizable()` takes the proposal; a non-resizable image keeps its size, centred in and
    /// overflowing a smaller frame unless clipped.
    public static let resizable = Fixture("image/resizable", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image("swatch").resizable().frame(width: 30, height: 30).probe("shrunk")
                Image("swatch").resizable().frame(width: 96, height: 30).probe("stretched")
                Image("swatch").frame(width: 30, height: 30).probe("overflow")
                Image("swatch").frame(width: 30, height: 30).clipped().probe("overflowClipped")
            }
            .probe("row1")
            Image("swatch").resizable().frame(height: 24).probe("flexibleWidth")
            HStack(spacing: 0) {
                Image("tall").resizable().probe("flexA")
                Image("swatch").resizable().probe("flexB")
            }
            .frame(height: 40)
            .probe("row3")
            Image("swatch").resizable().padding(10).background(Color.yellow).frame(width: 120, height: 60).probe("padded")
        }
        .probe("stack")
    }

    /// `aspectRatio` / `scaledToFit` / `scaledToFill` with full, partial and no proposals, on
    /// resizable and rigid images and on a colour.
    public static let aspectRatio = Fixture("image/aspect-ratio", size: CGSize(width: 400, height: 340)) {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image("swatch").resizable().scaledToFit().probe("fitWideImage").frame(width: 100, height: 40).probe("fitWide")
                Image("swatch").resizable().scaledToFit().probe("fitTallImage").frame(width: 40, height: 100).probe("fitTall")
                Image("swatch").resizable().scaledToFill().probe("fillImage").frame(width: 40, height: 60).probe("fill")
                Image("swatch").resizable().scaledToFill().probe("fillClippedImage").frame(width: 40, height: 60).clipped().probe("fillClipped")
                Image("swatch").resizable().aspectRatio(1, contentMode: .fit).probe("squareImage").frame(width: 60, height: 40).probe("square")
                Image("swatch").resizable().aspectRatio(CGSize(width: 1, height: 3), contentMode: .fill).probe("thirdImage").frame(width: 30, height: 30).probe("third")
            }
            .probe("row1")
            HStack(alignment: .top, spacing: 8) {
                Image("swatch").resizable().scaledToFit().probe("widthOnlyImage").frame(width: 100).probe("widthOnly")
                Image("swatch").resizable().scaledToFit().probe("heightOnlyImage").frame(height: 30).probe("heightOnly")
                Image("swatch").scaledToFit().probe("rigidImage").frame(width: 100, height: 40).probe("rigid")
                Image("tall").resizable().scaledToFit().probe("flexibleImage")
            }
            .frame(height: 100)
            .probe("row2")
            Color.blue.aspectRatio(2, contentMode: .fit).probe("colorRatio").frame(width: 100, height: 100).probe("colorRatioFrame")
        }
        .probe("stack")
    }

    /// Template images take the foreground colour (primary by default); `renderingMode` forces
    /// either mode; opacity applies on top.
    public static let template = Fixture("image/template", size: CGSize(width: 400, height: 120)) {
        HStack(spacing: 8) {
            Image("icon").probe("default")
            Image("icon").foregroundColor(.red).probe("red")
            Image("icon").foregroundStyle(.blue).probe("blue")
            Image("icon").renderingMode(.original).probe("original")
            Image("swatch").renderingMode(.template).foregroundColor(.green).probe("forced")
            Image("swatch").renderingMode(.template).probe("forcedDefault")
            Image("icon").resizable().frame(width: 48, height: 48).foregroundColor(.orange).probe("big")
            Image("icon").opacity(0.5).probe("faded")
        }
        .probe("row")
    }

    /// Images are plain views for spacing (8 pt) and alignment (baseline at the bottom edge).
    public static let stackSpacing = Fixture("image/stack-spacing", size: CGSize(width: 300, height: 280)) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: nil) {
                Image("swatch").probe("hImage")
                Text("Hg").probe("hText")
                Image("swatch").probe("hImage2")
                Color.clear.frame(width: 10, height: 10).probe("hBox")
            }
            .probe("hstack")
            VStack(spacing: nil) {
                Image("swatch").probe("vImage")
                Text("Hg").probe("vText")
                Image("swatch").probe("vImage2")
                Color.clear.frame(width: 10, height: 10).probe("vBox")
            }
            .probe("vstack")
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("Hg").probe("blText")
                Image("swatch").probe("blImage")
            }
            .probe("baseline")
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                Text("Hg").probe("lblText")
                Image("swatch").probe("lblImage")
            }
            .probe("lastBaseline")
        }
        .probe("stack")
    }

    /// Cap insets (nine-part stretching and tiling), whole-image tiling and nearest-neighbour
    /// interpolation; the frames are fixed, the pixels are the test.
    public static let tiling = Fixture("image/tiling", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image("panel").resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)).frame(width: 120, height: 80).probe("sliced")
                Image("panel").resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8), resizingMode: .tile).frame(width: 120, height: 80).probe("slicedTiled")
            }
            .probe("row1")
            HStack(spacing: 8) {
                Image("swatch").resizable(resizingMode: .tile).frame(width: 150, height: 90).probe("tiled")
                Image("swatch").resizable().interpolation(.none).frame(width: 96, height: 60).probe("nearest")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    private static let caps = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
    private static func tiled(_ width: CGFloat, _ height: CGFloat, _ insets: EdgeInsets) -> some View {
        Image("panel").resizable(capInsets: insets, resizingMode: .tile).frame(width: width, height: height)
    }

    /// Measurements for nine-part tiling and `antialiased`. Row 1 to 3: the panel (40 × 40 pt,
    /// 8 pt caps, a 24 pt centre) tiled with cap insets at sizes whose middle is and is not a
    /// whole number of tiles, at its own size, smaller than a tile, and with uneven insets.
    /// Row 4: the swatch rotated 20°, at its own size and resized, antialiased and not. Row 5:
    /// resized to a fractional size and scaled by 1.26, antialiased and not.
    public static let capTiles = Fixture("image/cap-tiles", size: CGSize(width: 420, height: 410)) {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                tiled(120, 64, caps).probe("wholeRows")
                tiled(112, 80, caps).probe("wholeColumns")
                tiled(112, 64, caps).probe("whole")
            }
            HStack(alignment: .top, spacing: 8) {
                tiled(120, 80, caps).probe("partial")
                tiled(56, 56, caps).probe("small")
                tiled(40, 40, caps).probe("own")
                tiled(120, 30, caps).probe("short")
                tiled(30, 80, caps).probe("narrow")
            }
            HStack(alignment: .top, spacing: 8) {
                tiled(120, 80, EdgeInsets(top: 4, leading: 8, bottom: 12, trailing: 16)).probe("uneven")
                tiled(120, 80, EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)).probe("rowsOnly")
                tiled(120, 80, EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)).probe("columnsOnly")
            }
            // Each in an 84 × 56 cell at whole points, so a pair differs only by the flag.
            HStack(spacing: 0) {
                Image("swatch").rotationEffect(.degrees(20)).probe("rotated").frame(width: 84, height: 56)
                Image("swatch").antialiased(false).rotationEffect(.degrees(20)).probe("rotatedPlain").frame(width: 84, height: 56)
                Image("swatch").resizable().antialiased(true).frame(width: 48, height: 30).rotationEffect(.degrees(20)).probe("resized").frame(width: 84, height: 56)
                Image("swatch").resizable().antialiased(false).frame(width: 48, height: 30).rotationEffect(.degrees(20)).probe("resizedPlain").frame(width: 84, height: 56)
            }
            HStack(spacing: 0) {
                Image("swatch").resizable().antialiased(true).frame(width: 48.5, height: 30.5).probe("fraction").frame(width: 84, height: 56, alignment: .topLeading)
                Image("swatch").resizable().antialiased(false).frame(width: 48.5, height: 30.5).probe("fractionPlain").frame(width: 84, height: 56, alignment: .topLeading)
                Image("swatch").resizable().antialiased(true).frame(width: 48, height: 30).scaleEffect(1.26).probe("scaled").frame(width: 84, height: 56)
                Image("swatch").resizable().antialiased(false).frame(width: 48, height: 30).scaleEffect(1.26).probe("scaledPlain").frame(width: 84, height: 56)
            }
        }
        .probe("stack")
    }

    /// Behaviour: the layout follows the image a name resolves to, including a missing one.
    public static let swap = Fixture(
        "image/swap", size: CGSize(width: 300, height: 200),
        model: { ImageNameModel() },
        steps: [
            FixtureStep("tall") { $0.name = "tall" },
            FixtureStep("missing") { $0.name = "nope" },
            FixtureStep("back") { $0.name = "swatch" },
        ]
    ) { model in
        HStack(alignment: .top) {
            Image(model.name).probe("image")
            Text("Hg").probe("text")
        }
        .probe("row")
    }

    /// Corners (sw-images): vector sets (an SVG and a PDF, 40 × 30 points: natural size and
    /// resized), an image drawn by a `GraphicsContext` closure (natural, resized, as a template),
    /// colour effects on a catalog image, and the placeholder of a redacted catalog image.
    public static let corners = Fixture("image/corners", size: CGSize(width: 420, height: 220)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image("vector").probe("svg")
                Image("vector").resizable().frame(width: 80, height: 60).probe("svgBig")
                Image("document").probe("pdf")
                Image("document").resizable().frame(width: 80, height: 60).probe("pdfBig")
                Image(size: CGSize(width: 40, height: 30)) { context in
                    context.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 30)), with: .color(.orange))
                    context.fill(Path(ellipseIn: CGRect(x: 4, y: 4, width: 22, height: 22)), with: .color(.blue))
                    context.stroke(Path(CGRect(x: 30, y: 4, width: 6, height: 22)), with: .color(.black), lineWidth: 2)
                }
                .probe("drawn")
                Image(size: CGSize(width: 40, height: 30)) { context in
                    context.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 30)), with: .color(.orange))
                    context.fill(Path(ellipseIn: CGRect(x: 4, y: 4, width: 22, height: 22)), with: .color(.blue))
                }
                .resizable().frame(width: 80, height: 60).probe("drawnBig")
            }
            .probe("row1")
            HStack(alignment: .top, spacing: 12) {
                Image(size: CGSize(width: 40, height: 30)) { context in
                    context.fill(Path(ellipseIn: CGRect(x: 4, y: 4, width: 22, height: 22)), with: .color(.blue))
                }
                .renderingMode(.template).foregroundStyle(.green).probe("drawnTemplate")
                Image("swatch").colorMultiply(.red).probe("multiplied")
                Image("swatch").luminanceToAlpha().probe("luminance")
                Image("swatch").saturation(0).probe("desaturated")
                Image("swatch").redacted(reason: .placeholder).probe("placeholder")
            }
            .probe("row2")
        }
    }.rasterized()

    public static let all: [Fixture] = [intrinsic, resizable, aspectRatio, template, stackSpacing, tiling, swap, corners, capTiles]
}
