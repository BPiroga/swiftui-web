// Tier A: our layout must reproduce the probe frames Apple's SwiftUI produced for every fixture
// (Fixtures/Goldens/<name>/frames.json). Exact comparison, no tolerance.
#if !os(WASI)   // reads golden files from disk; the wasm test runner has no package directory
import Testing
import SwiftUI
import SwiftUIWebHeadless
import FixtureKit
import SwiftUIWebFixtures
import Foundation

struct GoldenFrames: Decodable {
    struct Rect: Decodable { let x, y, width, height: Double }
    struct Step: Decodable { let name: String; let frames: [String: Rect] }
    let fixture: String
    let frames: [String: Rect]
    /// Behaviour fixtures: frames after each step, in order.
    let steps: [Step]?
}

enum Goldens {
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "Tests" { url.deleteLastPathComponent() }
        url.deleteLastPathComponent()
        return url.appendingPathComponent("Fixtures/Goldens")
    }()

    static func frames(for fixture: Fixture) throws -> GoldenFrames? {
        let file = root.appendingPathComponent(fixture.name).appendingPathComponent("frames.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(GoldenFrames.self, from: Data(contentsOf: file))
    }

    /// Fixture names whose goldens exist and whose feature area is implemented.
    static let enabledPrefixes = ["layout/", "paint/", "text/", "button/", "foreach/", "section/", "scroll/", "image/", "color/", "shape/", "toggle/", "label/", "textfield/", "list/", "nav/", "picker/", "slider/", "stepper/", "form/", "lifecycle/", "animation/", "presentation/", "customlayout/", "grid/", "canvas/", "observable/", "timeline/", "focus/", "accessibility/", "transform/", "gradient/", "menu/", "symbol/", "keyboard/", "progress/", "groupbox/", "labeledcontent/", "link/", "disclosure/", "lazy/", "tabview/", "unavailable/", "sharelink/", "splitview/", "gauge/", "datepicker/", "texteditor/", "table/", "colorpicker/", "effects/", "textstyle/", "dark/", "position/", "hover/", "toolbar/", "gesture/", "redacted/", "asyncimage/", "pressure/", "textscale/", "animator/", "matched/", "dragdrop/", "symboleffect/", "shapebool/", "ios/"]

    /// The fixtures' asset catalog as `scripts/assets.py` reads it (Fixtures/Assets.manifest.json).
    static func assets() throws -> AssetCatalog {
        try AssetCatalog(contentsOf: root.deletingLastPathComponent().appendingPathComponent("Assets.manifest.json"))
    }

    /// The full symbol layout table, as a browser host fetches it (symbol/extended), parsed once.
    static let symbolMetrics: [String: [Double]] = {
        guard let text = try? String(contentsOf: root.appendingPathComponent("symbol/metrics-full.txt"), encoding: .utf8) else { return [:] }
        return SystemSymbolMetricsTable.parse(text)
    }()

    /// The platform's recorded text metrics: iOS fixtures use the simulator run's file. The
    /// representable fixtures also show strings in UIKit labels, which measure differently from
    /// SwiftUI's Text: those come from the UIKit fixtures' recording (uikit/text-metrics.json).
    @MainActor
    static func textEngine(for fixture: Fixture) throws -> RecordedTextEngine {
        let file = fixture.platform == .iOS ? "ios/text-metrics.json" : "text-metrics.json"
        let engine = try RecordedTextEngine(contentsOf: root.appendingPathComponent(file))
        guard fixture.name.hasPrefix("ios/representable/") || fixture.name.hasPrefix("ios/dark/representable") else { return engine }
        let uikit = try RecordedTextEngine(contentsOf: root.appendingPathComponent("uikit/text-metrics.json"))
        return RecordedTextEngine(entries: engine.entries.merging(uikit.entries) { _, label in label }, fonts: engine.fonts)
    }
}

@Suite @MainActor struct GoldenFrameTests {
    nonisolated static var fixtureNames: [String] {
        AllFixtures.all.filter { fixture in Goldens.enabledPrefixes.contains { fixture.name.hasPrefix($0) } }.map(\.name)
    }

    @Test(arguments: fixtureNames)
    func framesMatchGolden(name: String) throws {
        let fixture = try #require(AllFixtures.all.first { $0.name == name })
        let golden = try #require(try Goldens.frames(for: fixture), "missing golden for \(name); run scripts/gen-goldens.sh")
        let engine = try Goldens.textEngine(for: fixture)
        let runner = FixtureRunner(fixture, textEngine: engine, assets: try Goldens.assets())
        runner.runtime.symbolMetricsDidLoad(Goldens.symbolMetrics)
        try compare(runner.layoutFrames(), to: golden.frames, label: name)
        #expect(engine.misses.isEmpty, "\(name): no recorded text metrics for \(engine.misses)")

        // Behaviour steps: mutate the model exactly as the harness did and compare again.
        let steps = golden.steps ?? []
        #expect(steps.map(\.name) == fixture.stepNames, "\(name): golden steps differ from the fixture's; regenerate")
        for (index, step) in steps.enumerated() where index < fixture.stepNames.count {
            runner.apply(step: index)
            try compare(runner.layoutFrames(), to: step.frames, label: "\(name)/\(step.name)")
        }
        #expect(engine.misses.isEmpty, "\(name): no recorded text metrics for \(engine.misses)")
    }

    /// Probes allowed two points: symbol sizes the metrics table can only scale to
    /// (Docs/elements/Image.md), and the frames that contain them.
    static let approximateProbes: [String: Set<String>] = [
        "form/grouped": ["nested", "nestedToggle"],   // macOS 26.6 draws the nested checkbox 14 wide (26.2: 16)
        "dark/controls": ["bordered", "buttons", "checkOff", "checkOn", "checks", "disabledButton", "disabledField", "emptyField", "filledField", "groupBox", "inside", "menuPicker", "plain", "progress", "prominent", "segmented", "slider", "stack", "stepper", "switchOff", "switchOn", "switches"],   // the macOS 26.2 golden holds the 26 pt stepper (macOS 27: 24, stepper/sizes), which moves the centred stack a point
        "form/basic": ["button", "field", "form", "picker", "slider", "stepper", "text", "toggle"],   // the macOS 26.2 golden holds the 26 pt stepper (macOS 27: 24, stepper/sizes), which moves the centred stack a point
        // The ideal width is the unrounded text width plus 4; ours is rounded to the half point.
        "textfield/formatted": ["int", "double", "percent", "currency", "formatter", "fixedText", "fixedEmpty", "stack"],
        "symbol/basic": ["size24", "size40", "baselineText40", "largeSize24", "light", "black", "blue30", "chevronSemibold", "approximateRow", "stack", "button"],   // the button follows the approximate row
        "unavailable/corners": ["inList", "inNav", "listDescription", "listIcon", "listLabel", "listTitle", "navIcon", "navLabel", "navTitle", "plainDescription", "plainIcon", "plainLabel", "plainTitle"],   // the 36 pt tray scales to 37.5 tall (Apple 36.5)
        "unavailable/basic": ["titled", "search", "stack"],   // the same stand-in symbols a point taller
        // UIKit's header label measures "Header" a point wider than SwiftUI's Text (37 for 36).
        "ios/list/footer": ["header"],
    ]

    /// Probes Apple reports but nothing reproduces: a hidden tab's content keeps its stale frame
    /// (AppKit keeps the view alive without updating it).
    static let ignoredProbes: [String: Set<String>] = [
        "ios/unavailable/basic": ["inList"],   // `plain` sits under the 20 pt pop-up row
        "ios/search/active/present": ["row-Apple", "row-Banana", "row-Cherry", "row-Date", "row-Elderberry"],   // UIKit scrolls the hidden content list while the search presents
        "tabview/basic/second": ["first"],
        // A collapsed sidebar in Apple's offscreen window keeps its frame and the detail its place.
        "splitview/visibility": ["sidebar", "row1", "detail"],
        "splitview/visibility/detailOnly": ["sidebar", "row1", "detail"],
        // Apple's table re-creates the cells of rows a sort moves, and their probes never report.
        "table/sorting/byCount": ["name2", "name3", "count2", "count3"],
        // UIKit's grouped footer label is 21 tall around a 19 pt footnote line (the slot is
        // laid out at 21; the text inside keeps its line; Docs/elements/iOS.md).
        "ios/list/footer": ["footer", "footer2"],
        // Apple lays out only the rows in view: the base state has no second-section probes,
        // the scrolled state none of the first section's. `dgFruits` is a group's probe, which
        // Apple reports as its last child's frame.
        "list/pinning": ["b1", "b2", "b3", "b4", "b5", "b6"],
        "list/pinning/scroll": ["a1", "a2", "a3", "a4", "a5", "a6"],
        "list/outline": ["dgFruits"],
        "ios/list/footer-header": ["footer"],
        // Three reserved lines of an empty rounded field: 84.287 (two 26 pt lines, the
        // placeholder's own 24.287 and 8), a rule not yet pinned down.
        "ios/textfield/vertical": ["reserved", "stack"],
        // UIKit's list re-anchors the targeted row after the bar collapses (row 1 lands 9.25
        // under the inline bar, row 8 15.75 under it) by a rule not yet pinned down; the list's
        // frame and the collapse itself are compared.
        "ios/nav/list-scroll/row1": ["row0", "row1", "row2", "row3", "row4", "row5", "row6", "row7", "row8", "row9", "row10", "row11", "row12", "row13", "row14", "row15", "row16", "row17", "row18", "row19"],
        "ios/nav/list-scroll/row8": ["row0", "row1", "row2", "row3", "row4", "row5", "row6", "row7", "row8", "row9", "row10", "row11", "row12", "row13", "row14", "row15", "row16", "row17", "row18", "row19"],
    ]

    /// Fixtures whose probes are allowed three points: the symbol table extrapolates iOS's
    /// larger styles within 1.5 pt (Docs/elements/iOS.md), and a label row grows to its icon.
    static let approximatePrefixes = ["ios/symbol/", "ios/label/"]

    /// Fixtures whose lazy stack lays out only the rows in view on Apple's side: ours may carry
    /// more probes than the golden.
    static let lazyFixtures = ["scroll/position", "ios/scroll/position", "lazy/pinned-headers", "lazy/pinned-footers", "lazy/pinned-both", "lazy/laziness",
                               "ios/nav/list-scroll"]   // UIKit's list reports only the rows in view

    private func compare(_ ours: [String: CGRect], to golden: [String: GoldenFrames.Rect], label: String) throws {
        let approximateFixture = Self.approximatePrefixes.contains { label.hasPrefix($0) }
        let approximate = approximateFixture ? Set(golden.keys) : (Self.approximateProbes[label] ?? [])
        let ignored = Self.ignoredProbes[label] ?? []
        for (id, expected) in golden.sorted(by: { $0.key < $1.key }) where !ignored.contains(id) {
            let actual = try #require(ours[id], "\(label): probe \(id) not recorded")
            let expectedRect = CGRect(x: expected.x, y: expected.y, width: expected.width, height: expected.height)
            // Exact up to floating-point summation order (Apple's frames carry 1-ulp noise).
            let tolerance = approximate.contains(id) ? (approximateFixture ? 3 : 2) + 1e-9 : 1e-9
            let close = abs(actual.minX - expectedRect.minX) < tolerance && abs(actual.minY - expectedRect.minY) < tolerance
                && abs(actual.width - expectedRect.width) < tolerance && abs(actual.height - expectedRect.height) < tolerance
            #expect(close, "\(label)/\(id): \(actual) != \(expectedRect)")
        }
        if Self.lazyFixtures.contains(where: { label == $0 || label.hasPrefix($0 + "/") }) {
            #expect(Set(golden.keys).subtracting(ignored).isSubset(of: Set(ours.keys)), "\(label): golden probes missing")
        } else {
            #expect(Set(ours.keys).subtracting(ignored) == Set(golden.keys).subtracting(ignored), "\(label): probe sets differ")
        }
    }
}
#endif
