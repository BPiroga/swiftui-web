// Tier C: the native painter must reproduce Apple's goldens. Every enabled fixture is laid out
// with the CoreText engine (frames exact, like Tier A) and painted with `CoreGraphicsPainter`
// into a 2x bitmap that is compared pixel by pixel with the golden PNG the way Tier B compares
// browser renders (composited over white, a pixel differs when a channel is more than 32 off,
// at most 3 % of the pixels may differ). Symbol fixtures draw stand-in glyphs: frames only.
#if canImport(AppKit)
import AppKit
import Foundation
import Testing
import SwiftUI
import SwiftUIWebNative
import SwiftUIWebHeadless
import FixtureKit
import SwiftUIWebFixtures

struct NativeGoldenFrames: Decodable {
    struct Rect: Decodable { let x, y, width, height: Double }
    struct Step: Decodable { let name: String; let frames: [String: Rect] }
    let frames: [String: Rect]
    let steps: [Step]?
}

enum NativeGoldens {
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "Tests" { url.deleteLastPathComponent() }
        url.deleteLastPathComponent()
        return url.appendingPathComponent("Fixtures/Goldens")
    }()

    static let enabledPrefixes = ["layout/", "paint/", "text/", "button/", "foreach/", "section/", "scroll/", "image/", "color/", "shape/", "toggle/", "label/", "textfield/", "list/", "nav/", "picker/", "slider/", "stepper/", "form/", "lifecycle/", "animation/", "presentation/", "customlayout/", "grid/", "canvas/", "observable/", "timeline/", "focus/", "accessibility/", "transform/", "gradient/", "menu/", "symbol/", "keyboard/", "progress/", "groupbox/", "labeledcontent/", "link/", "disclosure/", "lazy/", "tabview/", "unavailable/", "sharelink/", "splitview/", "gauge/", "datepicker/", "texteditor/", "table/", "colorpicker/", "effects/", "textstyle/", "dark/", "position/", "hover/", "toolbar/", "gesture/", "redacted/", "asyncimage/", "pressure/", "textscale/", "animator/", "matched/", "dragdrop/", "symboleffect/", "shapebool/", "charts/", "frameworks/", "ios/"]

    /// Fixtures whose browser render is held to a looser bound (font fallbacks); natively the
    /// fonts are real, but the bound is kept for parity with Tier B.
    static let approximate: Set<String> = ["datepicker/looks", "ios/datepicker/wheel", "ios/representable/hostingsafearea-tabs", "text/system-fonts", "text/fit", "button/styles", "progress/indeterminate",
                                           "texteditor/basic",   // NSTextView's tighter letters and wider spaces wrap one more word onto the first line
                                           "symboleffect/basic",   // four 26 pt stand-in glyphs against SF Symbols (3.2 %)
                                           "unavailable/basic", "unavailable/corners", "ios/unavailable/basic",   // 36 pt stand-in symbols above the titles
                                           "charts/bar", "charts/line", "charts/area", "charts/scales"]   // Swift Charts modelled from measurements (Docs/elements/Charts.md)
    /// Probes allowed two points (symbol sizes the metrics table scales to), as in Tier A.
    static let approximateProbes: [String: Set<String>] = [
        "form/grouped": ["nested", "nestedToggle"],   // macOS 26.6 draws the nested checkbox 14 wide (26.2: 16)
        "dark/controls": ["bordered", "buttons", "checkOff", "checkOn", "checks", "disabledButton", "disabledField", "emptyField", "filledField", "groupBox", "inside", "menuPicker", "plain", "progress", "prominent", "segmented", "slider", "stack", "stepper", "switchOff", "switchOn", "switches"],   // the macOS 26.2 golden holds the 26 pt stepper (macOS 27: 24, stepper/sizes), which moves the centred stack a point
        "form/basic": ["button", "field", "form", "picker", "slider", "stepper", "text", "toggle"],   // the macOS 26.2 golden holds the 26 pt stepper (macOS 27: 24, stepper/sizes), which moves the centred stack a point
        "toggle/sizes": ["miniCheckbox"],   // CoreText lays the 9 pt label's line 12 tall (the recorded AppKit label: 11), 0.17 past the 12 pt box
        "textfield/formatted": ["int", "double", "percent", "currency", "formatter", "fixedText", "fixedEmpty", "stack"],
        "symbol/basic": ["size24", "size40", "baselineText40", "largeSize24", "light", "black", "blue30", "chevronSemibold", "approximateRow", "stack", "button"],   // the button follows the approximate row
        "unavailable/corners": ["inList", "inNav", "listDescription", "listIcon", "listLabel", "listTitle", "navIcon", "navLabel", "navTitle", "plainDescription", "plainIcon", "plainLabel", "plainTitle"],   // the 36 pt tray scales to 37.5 tall (Apple 36.5)
        "unavailable/basic": ["titled", "search", "stack"],   // the same stand-in symbols a point taller
    ]
    static let pixelTolerance = 0.03
    /// Probes Apple reports but nothing reproduces (a hidden tab's stale frame), as in Tier A.
    static let ignoredProbes: [String: Set<String>] = [
        "ios/unavailable/basic": ["inList"],   // `plain` sits under the 20 pt pop-up row
        "ios/search/active/present": ["row-Apple", "row-Banana", "row-Cherry", "row-Date", "row-Elderberry"],   // UIKit scrolls the hidden content list while the search presents
        "ios/list/footer": ["footer", "footer2"],
        "ios/textfield/vertical": ["reserved", "stack"],
        "ios/nav/list-scroll/row1": ["row0", "row1", "row2", "row3", "row4", "row5", "row6", "row7", "row8", "row9", "row10", "row11", "row12", "row13", "row14", "row15", "row16", "row17", "row18", "row19"],
        "ios/nav/list-scroll/row8": ["row0", "row1", "row2", "row3", "row4", "row5", "row6", "row7", "row8", "row9", "row10", "row11", "row12", "row13", "row14", "row15", "row16", "row17", "row18", "row19"],
        "list/pinning": ["b1", "b2", "b3", "b4", "b5", "b6"],
        "list/pinning/scroll": ["a1", "a2", "a3", "a4", "a5", "a6"],
        "list/outline": ["dgFruits"],
        "ios/list/footer-header": ["footer"],
        "tabview/basic/second": ["first"],
        "splitview/visibility": ["sidebar", "row1", "detail"],
        "splitview/visibility/detailOnly": ["sidebar", "row1", "detail"],
        "table/sorting/byCount": ["name2", "name3", "count2", "count3"],
    ]

    static func frames(for name: String) throws -> NativeGoldenFrames? {
        let file = root.appendingPathComponent(name).appendingPathComponent("frames.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(NativeGoldenFrames.self, from: Data(contentsOf: file))
    }

    static func assets() throws -> AssetCatalog {
        try AssetCatalog(contentsOf: root.deletingLastPathComponent().appendingPathComponent("Assets.manifest.json"))
    }

    /// The full symbol layout table, as a browser host fetches it (symbol/extended), parsed once.
    static let symbolMetrics: [String: [Double]] = {
        guard let text = try? String(contentsOf: root.appendingPathComponent("symbol/metrics-full.txt"), encoding: .utf8) else { return [:] }
        return SystemSymbolMetricsTable.parse(text)
    }()

    static var assetBase: URL { root.deletingLastPathComponent() }
}

/// An RGBA8 bitmap over white, for rendering and for the golden.
struct Bitmap {
    let width: Int, height: Int
    var data: [UInt8]

    /// Paints the list onto a transparent bitmap (as the harness captures a transparent window)
    /// and composites the result over white afterwards, like `golden`: blend modes that read
    /// the backdrop (`destinationOut`) then see the same transparency Apple's did.
    /// Composites the premultiplied pixels over `ground` (white, or black for a dark fixture: the
    /// window an iPhone draws behind its content).
    private static func composite(_ data: inout [UInt8], over ground: UInt8) {
        var index = 0
        while index < data.count {
            let inverse = Int(255 - data[index + 3]) * Int(ground) / 255
            data[index] = UInt8(min(255, Int(data[index]) + inverse))
            data[index + 1] = UInt8(min(255, Int(data[index + 1]) + inverse))
            data[index + 2] = UInt8(min(255, Int(data[index + 2]) + inverse))
            data[index + 3] = 255
            index += 4
        }
    }

    @MainActor static func render(_ list: DisplayList, size: CGSize, scale: CGFloat, painter: CoreGraphicsPainter, ground: UInt8 = 255) -> Bitmap {
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { bytes in
            let ctx = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            // The bitmap's origin is at the bottom left: flip to the display list's y-down points.
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: scale, y: -scale)
            painter.paint(list, into: ctx)
        }
        composite(&data, over: ground)
        return Bitmap(width: width, height: height, data: data)
    }

    /// The golden PNG composited over `ground` (white, or black for a dark fixture).
    static func golden(_ url: URL, ground: UInt8 = 255) -> Bitmap? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { bytes in
            let ctx = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        composite(&data, over: ground)
        return Bitmap(width: width, height: height, data: data)
    }

    /// Writes the bitmap as a PNG (debugging: `TIER_C_DUMP`).
    func writePNG(to url: URL) throws {
        var copy = data
        let image: CGImage? = copy.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        guard let image, let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    /// The fraction of pixels differing by more than 32 in a channel, or nil for a size mismatch.
    func differingFraction(from other: Bitmap) -> Double? {
        guard width == other.width, height == other.height else { return nil }
        var differing = 0
        var index = 0
        while index < data.count {
            let d = max(abs(Int(data[index]) - Int(other.data[index])), abs(Int(data[index + 1]) - Int(other.data[index + 1])),
                        abs(Int(data[index + 2]) - Int(other.data[index + 2])))
            if d > 32 { differing += 1 }
            index += 4
        }
        return Double(differing) / Double(width * height)
    }
}

@Suite @MainActor struct NativePixelTests {
    /// `TIER_C_FILTER=<prefix>` restricts the run; `TIER_C_DUMP=<dir>` writes every render there.
    nonisolated static var fixtureNames: [String] {
        let filter = ProcessInfo.processInfo.environment["TIER_C_FILTER"] ?? ""
        return AllFixtures.all.filter { fixture in NativeGoldens.enabledPrefixes.contains { fixture.name.hasPrefix($0) } && fixture.name.hasPrefix(filter) }.map(\.name)
    }

    @Test(arguments: fixtureNames)
    func nativeRenderMatchesGolden(name: String) throws {
        let fixture = try #require(AllFixtures.all.first { $0.name == name })
        let golden = try #require(try NativeGoldens.frames(for: name), "missing golden for \(name)")
        let engine = CoreTextEngine()
        CoreTextEngine.registerFonts(try NativeGoldens.assets(), base: NativeGoldens.assetBase)
        let painter = CoreGraphicsPainter(textEngine: engine, assetBase: NativeGoldens.assetBase)
        let runner = FixtureRunner(fixture, textEngine: engine, assets: try NativeGoldens.assets())
        runner.runtime.symbolMetricsDidLoad(NativeGoldens.symbolMetrics)
        // scroll/flash: the capture missed Apple's flash; ours paints the knob at rest.
        // frameworks/: Apple's Map, VideoPlayer and WebView against painted stand-ins and OpenStreetMap tiles.
        let framesOnly = name.hasPrefix("symbol/") || name.hasPrefix("frameworks/") || name == "effects/shadow-offset" || name == "list/tint" || name == "scroll/flash" || name == "ios/nav/list-scroll"
        compare(runner.layoutFrames(), to: golden.frames, label: name)
        try comparePixels(runner, fixture: fixture, png: "image@2x.png", label: name, framesOnly: framesOnly, painter: painter)
        for (index, step) in (golden.steps ?? []).enumerated() where index < fixture.stepNames.count {
            runner.apply(step: index)
            // Like Tier B, compare once the step's animations have settled: the layout after the
            // step starts them, advancing runs them out.
            _ = runner.layoutFrames()
            var remaining = 20
            while remaining > 0, runner.runtime.advanceAnimations(elapsed: 1) || runner.runtime.advanceScrollAnimations(elapsed: 1) {
                remaining -= 1
                _ = runner.layoutFrames()
            }
            compare(runner.layoutFrames(), to: step.frames, label: "\(name)/\(step.name)")
            try comparePixels(runner, fixture: fixture, png: "step-\(index + 1)@2x.png", label: "\(name)/\(step.name)", framesOnly: framesOnly, painter: painter)
        }
    }

    /// Tier A's rule: list-backed iOS fixtures (UIKit cells) and iOS symbols within 3 pt.
    static let approximatePrefixes = ["ios/list/", "ios/form/", "ios/nav/", "ios/dark/list", "ios/dark/form", "ios/dark/nav", "ios/symbol/", "ios/label/"]

    private func compare(_ ours: [String: CGRect], to golden: [String: NativeGoldenFrames.Rect], label: String) {
        let approximateFixture = Self.approximatePrefixes.contains { label.hasPrefix($0) }
        let approximate = approximateFixture ? Set(golden.keys) : (NativeGoldens.approximateProbes[label] ?? [])
        // text/fit: the scale search and tightening are approximate; CoreText's natural widths
        // differ from SwiftUI's, so the fitted lines land a few points off (Docs/elements/Text.md).
        let loose = label == "text/fit"
        let ignored = NativeGoldens.ignoredProbes[label] ?? []
        for (id, expected) in golden.sorted(by: { $0.key < $1.key }) where !ignored.contains(id) {
            guard let actual = ours[id] else { Issue.record("\(label): probe \(id) not recorded"); continue }
            let looseTolerance: Double = max(3, Double(expected.height) * 0.1, Double(expected.width) * 0.1)
            let exactTolerance: Double = approximate.contains(id) ? (approximateFixture ? 3 : 2) : 0
            let tolerance = (loose ? looseTolerance : exactTolerance) + 1e-9
            // Text fixtures: CoreText's truncated widths land within the half point (Tier B's rule).
            let widthTolerance = label.hasPrefix("text/") ? max(tolerance, 0.5 + 1e-9, abs(expected.width) * 0.03) : tolerance
            let close = abs(actual.minX - expected.x) < widthTolerance && abs(actual.minY - expected.y) < tolerance
                && abs(actual.width - expected.width) < widthTolerance && abs(actual.height - expected.height) < tolerance
            #expect(close, "\(label)/\(id): \(actual) != (\(expected.x), \(expected.y), \(expected.width), \(expected.height))")
        }
    }

    private func comparePixels(_ runner: FixtureRunner, fixture: Fixture, png: String, label: String, framesOnly: Bool, painter: CoreGraphicsPainter) throws {
        guard !framesOnly else { return }
        let file = NativeGoldens.root.appendingPathComponent(fixture.name).appendingPathComponent(png)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        // An iPhone draws a black window behind a dark fixture's content; macOS goldens carry their
        // window's greys themselves.
        let ground: UInt8 = fixture.platform == .iOS && fixture.colorScheme == .dark ? 0 : 255
        let golden = try #require(Bitmap.golden(file, ground: ground), "\(label): unreadable golden \(png)")
        let ours = Bitmap.render(runner.runtime.render(scale: 2), size: fixture.size, scale: 2, painter: painter, ground: ground)
        if let dump = ProcessInfo.processInfo.environment["TIER_C_DUMP"] {
            try ours.writePNG(to: URL(fileURLWithPath: dump).appendingPathComponent(label.replacingOccurrences(of: "/", with: "_") + ".png"))
        }
        let fraction = try #require(ours.differingFraction(from: golden), "\(label): size \(ours.width)x\(ours.height) vs \(golden.width)x\(golden.height)")
        let tolerance = NativeGoldens.pixelTolerance * (NativeGoldens.approximate.contains(fixture.name) ? 3 : 1)
        if ProcessInfo.processInfo.environment["TIER_C_REPORT"] != nil { print("TierC \(label) pixels=\(String(format: "%.2f", fraction * 100))%") }
        #expect(fraction <= tolerance, "\(label): \(String(format: "%.2f", fraction * 100)) % of pixels differ (limit \(String(format: "%.0f", tolerance * 100)) %)")
    }
}
#endif
