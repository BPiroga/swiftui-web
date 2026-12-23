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
        // C's rows start below the window; a press on its label brings them up.
        #expect((r.probeFrames["C0"]?.minY ?? .infinity) > size.height)
        let c = entryCenter(2, of: 3)
        let hit = r.interactiveNode(at: c)
        #expect(hit?.nodeDescription.contains("Tap") == true,
                "hit \(String(describing: hit?.nodeDescription)) at \(String(describing: hit?.frameInRoot)); trailing interactive: \(r.interactiveNodes.filter { $0.frameInRoot.maxX > 340 }.map { "\($0.nodeDescription) \($0.frameInRoot)" })")
        r.pointerDown(at: c)
        r.pointerUp(at: c)
        r.layout(in: size)
        r.layout(in: size)
        let row = try #require(r.probeFrames["C0"])
        #expect(row.minY >= 0 && row.maxY <= size.height, "\(row) A0 \(String(describing: r.probeFrames["A0"])) B0 \(String(describing: r.probeFrames["B0"]))")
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

    @Test func hiddenVisibilityAndMacOSShowNoIndex() {
        #expect(indexLabels(runtime(Screen(visibility: .hidden))).isEmpty)
        #expect(indexLabels(runtime(Screen(), iOS: false)).isEmpty)
    }
}
#endif
