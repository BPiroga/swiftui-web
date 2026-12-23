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

    private func indexEntries(_ r: Runtime) -> [SemanticsNode] {
        r.semanticsTree().filter { ["A", "B", "C", "Other"].contains($0.label) && $0.role == .button }
    }

    /// The texts drawn in the trailing 30 pt.
    private func trailingTexts(_ r: Runtime) -> [String] {
        r.render(scale: 1).commands.map(\.description).filter { command in
            guard command.hasPrefix("drawText("), let range = command.range(of: " at ") else { return false }
            let x = Double(command[range.upperBound...].split(separator: ",").first ?? "") ?? 0
            return x >= size.width - 30
        }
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
        let entries = indexEntries(r)
        #expect(trailingTexts(r).count == 3, "\(trailingTexts(r))")
        try #require(entries.map(\.label) == ["A", "B", "C"], "\(r.semanticsTree().filter { $0.frame.minX > 300 }.map { "\($0.role) \($0.label) \($0.frame)" })")
        for entry in entries { #expect(entry.frame.maxX == size.width && entry.frame.width == 15 && entry.frame.height == 14) }
        // The column is centred down the list.
        let column = entries[0].frame.union(entries[2].frame)
        #expect(abs(column.midY - size.height / 2) <= 1)
        // C's rows start below the window; a press on its label brings them up.
        #expect((r.probeFrames["C0"]?.minY ?? .infinity) > size.height)
        let c = entries[2].frame
        r.pointerDown(at: CGPoint(x: c.midX, y: c.midY))
        r.pointerUp(at: CGPoint(x: c.midX, y: c.midY))
        r.layout(in: size)
        r.layout(in: size)
        let row = try #require(r.probeFrames["C0"])
        #expect(row.minY >= 0 && row.maxY <= size.height)
        // A press on A goes back to the top.
        let a = try #require(indexEntries(r).first { $0.label == "A" }).frame
        r.pointerDown(at: CGPoint(x: a.midX, y: a.midY))
        r.pointerUp(at: CGPoint(x: a.midX, y: a.midY))
        r.layout(in: size)
        r.layout(in: size)
        let first = try #require(r.probeFrames["A0"])
        #expect(first.minY >= 0 && first.maxY <= size.height)
    }

    /// A drag along the column scrolls to the section under the finger as it goes.
    @Test func draggingAlongTheIndexScrollsToTheSectionUnderIt() throws {
        let r = runtime(Screen())
        let entries = indexEntries(r)
        try #require(entries.count == 3, "\(r.semanticsTree().map { "\($0.role) \($0.label) \($0.frame)" })")
        let a = entries[0].frame, c = entries[2].frame
        r.pointerDown(at: CGPoint(x: a.midX, y: a.midY))
        r.pointerMoved(to: CGPoint(x: a.midX, y: c.midY))
        r.layout(in: size)
        r.layout(in: size)
        let row = try #require(r.probeFrames["C0"])
        #expect(row.minY >= 0 && row.maxY <= size.height)
        r.pointerUp(at: CGPoint(x: a.midX, y: c.midY))
    }

    @Test func hiddenVisibilityAndMacOSShowNoIndex() {
        #expect(indexEntries(runtime(Screen(visibility: .hidden))).isEmpty)
        #expect(indexEntries(runtime(Screen(), iOS: false)).isEmpty)
    }
}
#endif
