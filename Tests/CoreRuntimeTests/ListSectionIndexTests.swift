// iOS 26's section index (Mlem's community list): sections with a `sectionIndexLabel` list their
// labels down an iOS list's trailing edge, a press on one scrolls the list to its section, and
// `listSectionIndexVisibility(.hidden)` or macOS shows none.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ListSectionIndexTests {
    struct Screen: View {
        var visibility: Visibility = .automatic
        var body: some View {
            List {
                ForEach(["A", "B", "C"], id: \.self) { letter in
                    Section(letter) {
                        ForEach(0..<12, id: \.self) { row in Text("\(letter)\(row)")._probe("\(letter)\(row)") }
                    }
                    .sectionIndexLabel(letter)
                }
                // A section left out of the index.
                Section("Other") { Text("Z") }.sectionIndexLabel(nil as String?)
            }
            .listSectionIndexVisibility(visibility)
        }
    }

    private let size = CGSize(width: 375, height: 667)

    private func runtime(_ view: some View, iOS: Bool = true) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = IOSToolbarEnvironmentTests.ProportionalTextEngine()
        runtime.mount(view)
        // The rows' layout reports the labels; the index shows from the next layout.
        runtime.layout(in: size)
        runtime.layout(in: size)
        return runtime
    }

    /// The labels drawn in the trailing column, top to bottom, with their baselines.
    private func indexLabels(_ r: Runtime) -> [(label: String, x: Double, y: Double)] {
        r.render(scale: 1).commands.map(\.description).compactMap { command in
            guard command.hasPrefix("drawText(\""), let range = command.range(of: " at ") else { return nil }
            let text = command.dropFirst("drawText(\"".count).prefix { $0 != "\"" }
            let point = command[range.upperBound...].split(separator: " ").first?.split(separator: ",") ?? []
            guard point.count == 2, let x = Double(point[0]), let y = Double(point[1]), x >= size.width - 15 else { return nil }
            return (String(text), x, y)
        }
        .sorted { $0.y < $1.y }
    }

    /// The column's entries are 14 pt apart, centred down the list: the middle of the `index`th
    /// of `count`.
    private func entryCenter(_ index: Int, of count: Int) -> CGPoint {
        CGPoint(x: size.width - 7.5, y: size.height / 2 - CGFloat(count) * 7 + CGFloat(index) * 14 + 7)
    }

    /// The labels come from the content's views, with each `ForEach` section's identity.
    @Test func theLabelsAreReadFromTheContent() {
        let list = List {
            ForEach(["A", "B"], id: \.self) { letter in Section(letter) { Text(letter) }.sectionIndexLabel(letter) }
            Section("Other") { Text("Z") }.sectionIndexLabel(nil as String?)
            Section("D") { Text("D0") }.sectionIndexLabel("D")
        }
        let entries = _sectionIndexEntriesOf(list.content, id: nil)
        #expect(entries.map(\.label) == ["A", "B", "D"])
        #expect(entries.map(\.id) == [AnyHashable("A"), AnyHashable("B"), nil])
        let single = _sectionIndexEntriesOf(Section("E") { Text("E0") }.sectionIndexLabel("E"), id: nil)
        #expect(single.map(\.label) == ["E"], "\(type(of: Section("E") { Text("E0") }.sectionIndexLabel("E")))")
    }

    @Test func labelledSectionsListDownTheTrailingEdgeAndAPressScrollsToOne() throws {
        let r = runtime(Screen())
        let labels = indexLabels(r)
        #expect(labels.map(\.label) == ["A", "B", "C"])
        // 14 pt apart, the column centred down the list.
        if labels.count == 3 {
            #expect(labels[1].y - labels[0].y == 14 && labels[2].y - labels[1].y == 14)
            #expect(abs((labels[0].y + labels[2].y) / 2 - (size.height / 2 + 4)) <= 6)
        }
        // Each label is a button to assistive technology.
        #expect(r.semanticsTree().filter { $0.role == .button && $0.frame.minX >= size.width - 15 }.map(\.label) == ["A", "B", "C"])
        // C's rows start below the window; a press on its label brings them up.
        #expect((r.probeFrames["C0"]?.minY ?? .infinity) > size.height)
        let c = entryCenter(2, of: 3)
        r.pointerDown(at: c)
        r.pointerUp(at: c)
        r.layout(in: size)
        r.layout(in: size)
        let row = try #require(r.probeFrames["C0"])
        #expect(row.minY >= 0 && row.maxY <= size.height)
        // A press on A goes back to the top.
        let a = entryCenter(0, of: 3)
        r.pointerDown(at: a)
        r.pointerUp(at: a)
        r.layout(in: size)
        r.layout(in: size)
        let first = try #require(r.probeFrames["A0"])
        #expect(first.minY >= 0 && first.maxY <= size.height)
    }

    /// A drag along the column scrolls to the section under the finger as it goes.
    @Test func draggingAlongTheIndexScrollsToTheSectionUnderIt() throws {
        let r = runtime(Screen())
        let a = entryCenter(0, of: 3), c = entryCenter(2, of: 3)
        r.pointerDown(at: a)
        r.pointerMoved(to: c)
        r.layout(in: size)
        r.layout(in: size)
        let row = try #require(r.probeFrames["C0"])
        #expect(row.minY >= 0 && row.maxY <= size.height)
        r.pointerUp(at: c)
    }

    /// The labels a list too short for all of them shows, as the iOS 27 simulator drew them
    /// (26 or more one-letter sections in lists of these heights; "." is a bullet).
    @Test func aShortListThinsItsLabelsAsMeasured() {
        func shown(_ count: Int, _ height: CGFloat) -> String {
            _sectionIndexSlots(count: count, height: height).map { slot in
                switch slot {
                case .bullet: return "."
                case .title(let index): return String(UnicodeScalar(UInt8(65 + index % 26)))
                }
            }.joined()
        }
        let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        #expect(shown(26, 100) == "A.F.P.Z")
        #expect(shown(26, 140) == "A.E.L.S.YZ")
        #expect(shown(26, 180) == "A.D.H.L.Q.U.YZ")
        #expect(shown(26, 220) == "A.C.G.K.N.R.V.Z")
        #expect(shown(26, 260) == "A.C.F.J.M.P.S.V.Z")
        #expect(shown(26, 300) == "A.C.E.H.J.M.O.R.T.W.Z")   // ios/list/section-index-crowded
        #expect(shown(26, 340) == "A.C.E.G.I.L.N.P.S.U.W.YZ")
        #expect(shown(26, 358) == "A.C.E.G.I.K.M.O.Q.S.U.W.Z")
        #expect(shown(22, 300) == "A.C.E.G.I.K.M.O.Q.S.V")
        #expect(shown(23, 300) == "A.C.E.G.I.K.N.P.R.T.VW")
        #expect(shown(24, 300) == "A.C.E.G.J.L.N.Q.S.U.X")
        #expect(shown(60, 667) == "A.C.E.H.K.M.P.R.U.W.Z.C.E.H.J.M.O.R.U.W.Z.B.E.H")
        #expect(shown(5, 60) == "A.E")
        #expect(shown(4, 55) == "A.D")
        #expect(shown(3, 41) == "AC")
        #expect(shown(26, 30) == "AZ")
        // Every label shows once the list holds them: 13.8 pt a label.
        #expect(shown(26, 359) == alphabet)
        #expect(shown(26, 568) == alphabet)   // ios/list/section-index-alphabet
        #expect(shown(21, 300) == String(alphabet.prefix(21)))
        #expect(shown(4, 56) == "ABCD")
        #expect(shown(3, 42) == "ABC")
        #expect(shown(2, 28) == "AB")
        // No index in a list too short for two entries, or for one label alone
        // (ios/list/section-index-partial).
        #expect(shown(2, 27) == "")
        #expect(shown(26, 20) == "")
        #expect(shown(1, 568) == "")
    }

    /// ios/list/section-index-crowded: labels are 14 pt entries and bullets 12 pt ones, the
    /// column centred down the list.
    @Test func bulletsStandBetweenThinnedLabels() {
        let crowded = CGSize(width: 320, height: 300)
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = IOSToolbarEnvironmentTests.ProportionalTextEngine()
        r.mount(List {
            ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init), id: \.self) { letter in
                Section { Text("Row") }.sectionIndexLabel(letter)
            }
        })
        r.layout(in: crowded)
        r.layout(in: crowded)
        let commands = r.render(scale: 1).commands.map(\.description)
        let labels = commands.compactMap { command -> (String, Double)? in
            guard command.hasPrefix("drawText(\""), let range = command.range(of: " at ") else { return nil }
            let text = String(command.dropFirst("drawText(\"".count).prefix { $0 != "\"" })
            let point = command[range.upperBound...].split(separator: " ").first?.split(separator: ",") ?? []
            guard point.count == 2, let x = Double(point[0]), let y = Double(point[1]), x >= 305 else { return nil }
            return (text, y)
        }.sorted { $0.1 < $1.1 }
        #expect(labels.map(\.0) == ["A", "C", "E", "H", "J", "M", "O", "R", "T", "W", "Z"])
        // A label and the bullet after it take 26 pt; eleven labels and ten bullets are 274 pt,
        // 13 from the top of a 300 pt list.
        for (previous, next) in zip(labels, labels.dropFirst()) { #expect(abs(next.1 - previous.1 - 26) < 1e-9) }
        let targets = r.semanticsTree().filter { $0.role == .button && $0.frame.minX >= 305 }.map(\.frame).sorted { $0.minY < $1.minY }
        #expect(targets.first == CGRect(x: 305, y: 13, width: 15, height: 14))
        #expect(targets.last == CGRect(x: 305, y: 273, width: 15, height: 14))
    }

    @Test func hiddenVisibilityAndMacOSShowNoIndex() {
        #expect(indexLabels(runtime(Screen(visibility: .hidden))).isEmpty)
        #expect(indexLabels(runtime(Screen(), iOS: false)).isEmpty)
    }
}
#endif
