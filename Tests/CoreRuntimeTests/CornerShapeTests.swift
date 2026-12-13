// Corner styles and rounded rectangular shapes (iOS 26): corner sets, literal and animatable
// styles, the corners the built-in shapes report, the pairwise ConcentricRectangle forms, and a
// container shape of the app's own that reports its corners.
import Testing
import SwiftUI
import SwiftUIWebHeadless
import SwiftUIWebCore

@Suite struct CornerShapeTests {
    @Test func cornerSetsCombineCorners() {
        let top: Edge.Corner.Set = .top
        #expect(top.contains(.topLeading) && top.contains(.topTrailing) && !top.contains(.bottomLeading))
        #expect(Edge.Corner.Set.leading == [.topLeading, .bottomLeading])
        #expect(Edge.Corner.Set.all == [.top, .bottom] && Edge.Corner.Set.all == [.leading, .trailing])
        #expect(Edge.Corner.Set.none.isEmpty && Edge.Corner.Set(.bottomTrailing) == .bottomTrailing)
        #expect(Edge.Corner.Set.trailing.debugDescription == "[topTrailing, bottomTrailing]")
        #expect(Edge.Corner.topLeading.debugDescription == "topLeading")
    }

    @Test func stylesComeFromLiteralsAndAnimateTheirRadius() {
        let twelve: Edge.Corner.Style = 12
        let half: Edge.Corner.Style = 0.5
        #expect(twelve == .fixed(12) && half == .fixed(0.5))
        #expect(Edge.Corner.Style.concentric(minimum: nil) == .concentric)
        #expect(Edge.Corner.Style.concentric(minimum: 8) == .concentric(minimum: .fixed(8)))

        // A style animates its radius and keeps its kind.
        var concentric = Edge.Corner.Style.concentric(minimum: 4)
        concentric.animatableData = concentric.animatableData + .init(radius: 6)
        #expect(concentric == .concentric(minimum: 10))
        var fixed = Edge.Corner.Style.fixed(10)
        fixed.animatableData.scale(by: 0.5)
        #expect(fixed == .fixed(5) && fixed.animatableData.magnitudeSquared == 25)
    }

    @Test func roundedRectangularCornersHoldFourStyles() {
        var corners = RoundedRectangularShapeCorners(topLeading: .fixed(1), topTrailing: .fixed(2),
                                                     bottomLeading: .concentric, bottomTrailing: .fixed(4))
        #expect(corners[.topTrailing] == .fixed(2) && corners[.bottomLeading] == .concentric)
        corners[.bottomLeading] = .fixed(3)
        #expect(corners.bottomLeading == .fixed(3))
        #expect(RoundedRectangularShapeCorners.fixed(6) == RoundedRectangularShapeCorners(all: .fixed(6)))
        #expect(RoundedRectangularShapeCorners.concentric == RoundedRectangularShapeCorners(all: .concentric))
        #expect(RoundedRectangularShapeCorners.concentric(minimum: .fixed(2)).topLeading == .concentric(minimum: 2))

        // Interpolating halfway between two sets of fixed corners.
        let from = RoundedRectangularShapeCorners.fixed(0)
        var to = RoundedRectangularShapeCorners(topLeading: .fixed(10), topTrailing: .fixed(20), bottomLeading: .fixed(30), bottomTrailing: .fixed(40))
        to.animatableData = from.animatableData.interpolated(towards: to.animatableData, amount: 0.5)
        #expect(to == RoundedRectangularShapeCorners(topLeading: .fixed(5), topTrailing: .fixed(10), bottomLeading: .fixed(15), bottomTrailing: .fixed(20)))
    }

    @Test func builtInShapesReportTheirCorners() {
        let size = CGSize(width: 40, height: 100)
        #expect(Rectangle().corners(in: size) == .fixed(0))
        #expect(RoundedRectangle(cornerRadius: 12).corners(in: size) == .fixed(12))
        #expect(RoundedRectangle(cornerRadius: 50).corners(in: size) == .fixed(20))
        #expect(RoundedRectangle(cornerRadius: 50).corners(in: nil) == .fixed(50))
        #expect(UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 8, bottomTrailingRadius: 30, topTrailingRadius: 2).corners(in: size)
                == RoundedRectangularShapeCorners(topLeading: .fixed(4), topTrailing: .fixed(2), bottomLeading: .fixed(8), bottomTrailing: .fixed(20)))
        #expect(Capsule().corners(in: size) == .fixed(20) && Capsule().corners(in: nil) == .fixed(.infinity))
        #expect(Circle().corners(in: size) == .fixed(20))
    }

    @Test func pairwiseConcentricRectangles() {
        let topBottom = ConcentricRectangle(uniformTopCorners: .fixed(24), uniformBottomCorners: .concentric)
        #expect(topBottom.corners == [.fixed(24), .fixed(24), .concentric, .concentric] && !topBottom.isUniform)
        let leadingTrailing: ConcentricRectangle = .rect(uniformLeadingCorners: 4, uniformTrailingCorners: 8)
        #expect(leadingTrailing.corners == [.fixed(4), .fixed(8), .fixed(4), .fixed(8)])
        #expect(ConcentricRectangle(uniformTopCorners: 1, bottomLeadingCorner: 2, bottomTrailingCorner: 3).corners == [1, 1, 2, 3])
        #expect(ConcentricRectangle(uniformBottomCorners: 1, topLeadingCorner: 2, topTrailingCorner: 3).corners == [2, 3, 1, 1])
        #expect(ConcentricRectangle(uniformLeadingCorners: 1, topTrailingCorner: 2, bottomTrailingCorner: 3).corners == [1, 2, 1, 3])
        #expect(ConcentricRectangle(uniformTrailingCorners: 1, topLeadingCorner: 2, bottomLeadingCorner: 3).corners == [2, 1, 3, 1])
        let each: ConcentricRectangle = .rect(topLeadingCorner: 1, topTrailingCorner: 2, bottomLeadingCorner: 3, bottomTrailingCorner: 4)
        #expect(each.corners == [1, 2, 3, 4])

        // A concentric rectangle animates its corners' radii.
        var shape = ConcentricRectangle(corners: .fixed(10))
        shape.animatableData = shape.animatableData.interpolated(towards: ConcentricRectangle(corners: .fixed(30)).animatableData, amount: 0.25)
        #expect(shape.corners == Array(repeating: .fixed(15), count: 4))
    }

    @Test func containerCornerInsetsAreZero() {
        #expect(RectangleCornerInsets() == RectangleCornerInsets(topLeading: .zero, topTrailing: .zero, bottomLeading: .zero, bottomTrailing: .zero))
        var radii = RectangleCornerRadii(topLeading: 1, bottomLeading: 2, bottomTrailing: 3, topTrailing: 4)
        #expect(radii[.bottomTrailing] == 3 && radii[.topTrailing] == 4)
        radii[.topLeading] = 9
        #expect(radii.topLeading == 9)
    }

    #if !os(WASI)
    /// A rounded container of the app's own that reports its corners: a concentric rectangle
    /// inside follows them as it follows a RoundedRectangle's.
    struct Rounded30: RoundedRectangularShape {
        nonisolated func path(in rect: CGRect) -> Path { RoundedRectangle(cornerRadius: 30).path(in: rect) }
        nonisolated func inset(by amount: CGFloat) -> _InsetShape<RoundedRectangle> { RoundedRectangle(cornerRadius: 30).inset(by: amount) }
        nonisolated func corners(in size: CGSize?) -> RoundedRectangularShapeCorners? { .fixed(30) }
    }

    @MainActor @Test func customContainersGiveTheirCorners() {
        func path<V: View>(_ view: V) -> String {
            let runtime = Runtime()
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 80, height: 80))
            let list = runtime.render(scale: 1)
            return DisplayListDecoder.decode(DisplayListEncoder.encode(list, font: DisplayListEncoder.cssFont)).first { $0.hasPrefix("fillPath") || $0.hasPrefix("fillRRect") } ?? ""
        }
        let custom = path(ConcentricRectangle().fill(Color.red).padding(10).frame(width: 80, height: 80).containerShape(Rounded30()))
        let builtIn = path(ConcentricRectangle().fill(Color.red).padding(10).frame(width: 80, height: 80).containerShape(RoundedRectangle(cornerRadius: 30)))
        #expect(!custom.isEmpty && custom == builtIn)
    }

    /// Each corner follows its own distance from the container's: a view near the top leading
    /// corner rounds that corner and leaves the far ones square.
    @MainActor @Test func farCornersOfAConcentricRectangleAreSquare() {
        func path<S: Shape>(_ shape: S, container: Bool) -> String {
            let runtime = Runtime()
            let placed = shape.fill(Color.red).frame(width: 70, height: 70).padding(10).frame(width: 120, height: 120, alignment: .topLeading)
            if container { runtime.mount(placed.containerShape(Rounded30())) } else { runtime.mount(placed) }
            runtime.layout(in: CGSize(width: 120, height: 120))
            let list = runtime.render(scale: 1)
            return DisplayListDecoder.decode(DisplayListEncoder.encode(list, font: DisplayListEncoder.cssFont)).first { $0.hasPrefix("fillPath") || $0.hasPrefix("fillRRect") } ?? ""
        }
        let concentric = path(ConcentricRectangle(), container: true)
        let nearOnly = path(ConcentricRectangle(topLeadingCorner: .fixed(20), topTrailingCorner: .fixed(0),
                                                bottomLeadingCorner: .fixed(0), bottomTrailingCorner: .fixed(0)), container: false)
        let allTwenty = path(ConcentricRectangle(corners: .fixed(20)), container: false)
        #expect(!concentric.isEmpty && concentric == nearOnly, "\(concentric)\n\(nearOnly)")
        #expect(concentric != allTwenty)
    }
    #endif
}
