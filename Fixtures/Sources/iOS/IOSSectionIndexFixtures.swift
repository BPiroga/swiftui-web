// iOS 26's list section index (`ios/list/section-index*`): sections with a `sectionIndexLabel`
// list their labels down the list's trailing edge; rendered on the iPhone SE simulator
// (decision 0015) and reproduced by the runtime's iOS profile (Docs/elements/List.md).
import SwiftUI
import FixtureKit

public enum IOSSectionIndexFixtures {
    private static let titles = ["Account", "Preferences", "Fruit"]

    @MainActor @ViewBuilder private static func sections(_ titles: [String], label: Bool = true) -> some View {
        ForEach(titles, id: \.self) { title in
            Section(title) {
                HStack { Text("Row").probe("label\(title)"); Spacer(); Text("Value").probe("value\(title)") }.probe("row\(title)")
                Text("Row")
            }
            .sectionIndexLabel(label ? String(title.prefix(1)) : nil)
        }
    }

    /// Three labelled sections in the automatic (inset grouped) list.
    public static let basic = Fixture("ios/list/section-index", size: CGSize(width: 320, height: 568)) {
        List { sections(titles) }.probe("list")
    }.platform(.iOS)

    /// The same sections in the plain style.
    public static let plain = Fixture("ios/list/section-index-plain", size: CGSize(width: 320, height: 568)) {
        List { sections(titles) }.listStyle(.plain).probe("list")
    }.platform(.iOS)

    /// Hidden: the labels are set and the list shows no index.
    public static let hidden = Fixture("ios/list/section-index-hidden", size: CGSize(width: 320, height: 568)) {
        List { sections(titles) }.listSectionIndexVisibility(.hidden).probe("list")
    }.platform(.iOS)

    /// A section without a label is left out; one label alone still makes an index.
    public static let partial = Fixture("ios/list/section-index-partial", size: CGSize(width: 320, height: 568)) {
        List {
            sections(["Account"])
            sections(["Preferences", "Fruit"], label: false)
        }
        .probe("list")
    }.platform(.iOS)

    /// Twenty-six one-row sections: the whole alphabet down the edge.
    public static let alphabet = Fixture("ios/list/section-index-alphabet", size: CGSize(width: 320, height: 568)) {
        List {
            ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init), id: \.self) { letter in
                Section { Text("Row").probe("row\(letter)") }.sectionIndexLabel(letter)
            }
        }
        .probe("list")
    }.platform(.iOS)

    /// More labels than fit a short list.
    public static let crowded = Fixture("ios/list/section-index-crowded", size: CGSize(width: 320, height: 300)) {
        List {
            ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init), id: \.self) { letter in
                Section { Text("Row").probe("row\(letter)") }.sectionIndexLabel(letter)
            }
        }
        .probe("list")
    }.platform(.iOS)

    /// Under a large-title navigation bar.
    public static let navigation = Fixture("ios/list/section-index-nav", size: CGSize(width: 320, height: 568)) {
        NavigationStack {
            List { sections(titles) }.navigationTitle("Settings").probe("list")
        }
    }.platform(.iOS)

    public static let all: [Fixture] = [basic, plain, hidden, partial, alphabet, crowded, navigation]
}
