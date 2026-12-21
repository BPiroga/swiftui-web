// SwiftUICore gaps: stops-based gradient styles and the interpolation colour space, an anchored
// shape size, control size order, ProjectionTransform.invert(), Codable angles, unit points,
// text styles and date styles, withTransaction over one key path, transactions on view
// modifiers, and the materials' active appearance.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private struct Bold: ViewModifier {
    func body(content: Content) -> some View { content.padding(2) }
}

@Suite @MainActor struct CoreGapsDec21Tests {
    @Test func stopsGradientsAndColorSpace() {
        let stops = [Gradient.Stop(color: .red, location: 0), Gradient.Stop(color: .blue, location: 1)]
        let radial: RadialGradient = .radialGradient(stops: stops, center: .center, startRadius: 0, endRadius: 10)
        let angular: AngularGradient = .angularGradient(stops: stops, center: .center, startAngle: .zero, endAngle: .degrees(180))
        let conic: AngularGradient = .conicGradient(stops: stops, center: .center, angle: .degrees(90))
        let conicGradient: AngularGradient = .conicGradient(Gradient(stops: stops), center: .center)
        let direct = AngularGradient(stops: stops, center: .top, angle: .zero)
        #expect(radial.gradient.stops.count == 2 && angular.gradient.stops.count == 2)
        #expect(conic.startAngle == .degrees(90) && conicGradient.center == .center && direct.center == .top)
        #expect(Gradient(stops: stops).colorSpace(.perceptual) == AnyGradient(Gradient(stops: stops)))
        #expect(AnyGradient(Gradient(stops: stops)).colorSpace(.device) == AnyGradient(Gradient(stops: stops)))
    }

    @Test func anchoredShapeSize() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 50)
        let centered = Rectangle().size(CGSize(width: 20, height: 10), anchor: .center).path(in: rect)
        #expect(centered.boundingRect == CGRect(x: 40, y: 20, width: 20, height: 10))
        let corner = Rectangle().size(width: 20, height: 10, anchor: .bottomTrailing).path(in: rect)
        #expect(corner.boundingRect == CGRect(x: 80, y: 40, width: 20, height: 10))
    }

    @Test func controlSizesOrder() {
        #expect(ControlSize.mini < .small && ControlSize.regular < .extraLarge && !(ControlSize.large < .regular))
        #expect(ControlSize.allCases.sorted() == ControlSize.allCases)
    }

    @Test func projectionTransformInverts() {
        var transform = ProjectionTransform(CGAffineTransform(a: 2, b: 0, c: 0, d: 4, tx: 10, ty: 20))
        let inverted = transform.invert()
        #expect(inverted)
        let point = CGPoint(x: 30, y: 60).applying(transform)
        #expect(point == CGPoint(x: 10, y: 10))
        var singular = ProjectionTransform(CGAffineTransform(a: 0, b: 0, c: 0, d: 0, tx: 0, ty: 0))
        let singularInverted = singular.invert()
        #expect(!singularInverted)
    }

    @Test func codableValues() throws {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        #expect(try decoder.decode(Angle.self, from: encoder.encode(Angle.degrees(90))) == .degrees(90))
        #expect(try decoder.decode(UnitPoint.self, from: encoder.encode(UnitPoint.bottomTrailing)) == .bottomTrailing)
        #expect(try decoder.decode(Font.TextStyle.self, from: encoder.encode(Font.TextStyle.headline)) == .headline)
        #expect(try decoder.decode(Text.DateStyle.self, from: encoder.encode(Text.DateStyle.relative)) == .relative)
    }

    @Test func withTransactionSetsOneKeyPath() {
        var seen: Bool?
        withTransaction(\.disablesAnimations, true) {
            seen = Transaction._current?.disablesAnimations
        }
        #expect(seen == true)
        #expect(Transaction._current?.disablesAnimations == nil)
    }

    @Test func modifierTransactionsAndActiveAppearance() {
        let runtime = Runtime()
        runtime.mount(VStack {
            Color.red.frame(width: 10, height: 10).modifier(Bold().animation(.default))._probe("animated")
            Color.blue.frame(width: 10, height: 10).modifier(Bold().transaction { $0.disablesAnimations = true })._probe("transacted")
            Rectangle().fill(.thinMaterial.materialActiveAppearance(.active)).frame(width: 10, height: 10)
            Rectangle().fill(Color.green.materialActiveAppearance(.automatic)).frame(width: 10, height: 10)
        })
        runtime.layout(in: CGSize(width: 100, height: 100))
        #expect(runtime.probeFrames["animated"]?.size == CGSize(width: 14, height: 14))
        #expect(runtime.probeFrames["transacted"]?.size == CGSize(width: 14, height: 14))
    }
}
#endif
