// Small SwiftUICore gaps: transformed shapes keep their base's role and layout direction,
// direction and corner sets from one member, timer and colour-name interpolations, and
// resolved colours that animate in linear light.
import Testing
import Foundation
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct CoreGapsDec21bTests {
    private struct Mark: Shape {
        nonisolated static var role: ShapeRole { .separator }
        nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
        nonisolated func path(in rect: CGRect) -> Path { Path(rect) }
    }

    @Test func transformedShapesKeepTheirBasesRoleAndDirection() {
        #expect(OffsetShape<Mark>.role == .separator)
        #expect(RotatedShape<Mark>.role == .separator)
        #expect(ScaledShape<Mark>.role == .separator)
        #expect(TransformedShape<Mark>.role == .separator)
        #expect(Mark().offset(x: 3).layoutDirectionBehavior == .fixed)
        #expect(Mark().rotation(.degrees(10)).layoutDirectionBehavior == .fixed)
        let inset: OffsetShape<Circle>.InsetShape = Circle().offset(x: 2).inset(by: 1)
        #expect(inset.offset == CGSize(width: 2, height: 0))
    }

    @Test func setsFromOneMember() {
        #expect(HorizontalDirection.Set(.trailing) == .trailing)
        #expect(VerticalDirection.Set(.up) == .up)
        #expect(Edge.Corner.Set.top.contains(.topLeading))
        #expect(!Edge.Corner.Set.top.contains(.bottomTrailing))
    }

    @Test func interpolationsAddTimersAndColourNames() {
        let key: LocalizedStringKey = "Shade: \(accessibilityName: Color(red: 0, green: 0, blue: 0.3))"
        #expect(key.key == "Shade: dark blue")
        #expect(Color.Resolved(red: 1, green: 1, blue: 1)._accessibilityName == "white")
        #expect(Color.Resolved(red: 1, green: 0, blue: 0)._accessibilityName == "red")
        let start = Date(timeIntervalSince1970: 0)
        let timer: LocalizedStringKey = "Left \(timerInterval: start...start.addingTimeInterval(60))"
        #expect(timer.key.hasPrefix("Left "))
    }

    @Test func resolvedColoursAnimateInLinearLight() {
        var color = Color.Resolved(red: 1, green: 0, blue: 0, opacity: 1)
        let black = Color.Resolved(red: 0, green: 0, blue: 0, opacity: 1).animatableData
        var data = color.animatableData
        data.scale(by: 0.5)
        data += black
        color.animatableData = data
        #expect(abs(color.linearRed - 0.5) < 0.001)
        #expect(color.red > 0.7)
        #expect(color.opacity == 0.5)
    }
}
