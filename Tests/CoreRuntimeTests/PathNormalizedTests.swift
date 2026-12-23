// Path.normalized(eoFill:): overlapping subpaths merge into one area, and under the even-odd
// rule a subpath inside another becomes a hole that either fill rule leaves empty. A single
// subpath that crosses itself (a bowtie) comes back as loops that don't cross (#918), and one
// that doesn't comes back as it was, curves and all.
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct PathNormalizedTests {
    @Test func overlapsMergeUnderNonZero() {
        var path = Path()
        path.addRect(CGRect(x: 0, y: 0, width: 20, height: 20))
        path.addRect(CGRect(x: 10, y: 0, width: 20, height: 20))
        let merged = path.normalized(eoFill: false)
        #expect(merged.boundingRect == CGRect(x: 0, y: 0, width: 30, height: 20))
        #expect(merged.contains(CGPoint(x: 15, y: 10), eoFill: true))
    }

    @Test func anInnerSubpathBecomesAHoleUnderEvenOdd() {
        var path = Path()
        path.addRect(CGRect(x: 0, y: 0, width: 30, height: 30))
        path.addRect(CGRect(x: 10, y: 10, width: 10, height: 10))
        let holed = path.normalized()
        #expect(!holed.contains(CGPoint(x: 15, y: 15), eoFill: false))
        #expect(holed.contains(CGPoint(x: 5, y: 5), eoFill: false))
    }

    /// Whether any two edges of the path's loops cross (sharing an end doesn't count).
    private func crossesItself(_ path: Path) -> Bool {
        let edges = path.flattenedPolygons().flatMap { polygon in
            polygon.indices.map { (polygon[$0], polygon[($0 + 1) % polygon.count]) }
        }
        func side(_ a: CGPoint, _ b: CGPoint, _ p: CGPoint) -> CGFloat { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
        for i in edges.indices {
            for j in edges.indices where j > i {
                let (a, b) = edges[i], (c, d) = edges[j]
                let d1 = side(a, b, c), d2 = side(a, b, d), d3 = side(c, d, a), d4 = side(c, d, b)
                if d1 * d2 < -1e-9 && d3 * d4 < -1e-9 { return true }
            }
        }
        return false
    }

    private var bowtie: Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 20, y: 20))
        path.addLine(to: CGPoint(x: 0, y: 20))
        path.addLine(to: CGPoint(x: 20, y: 0))
        path.closeSubpath()
        return path
    }

    @Test func aSubpathThatCrossesItselfBecomesLoopsThatDont() {
        #expect(crossesItself(bowtie))
        for eoFill in [true, false] {
            let normalized = bowtie.normalized(eoFill: eoFill)
            #expect(!crossesItself(normalized), "\(normalized)")
            // The same two triangles stay filled under either rule, and the sides stay empty.
            for rule in [true, false] {
                #expect(normalized.contains(CGPoint(x: 10, y: 3), eoFill: rule))
                #expect(normalized.contains(CGPoint(x: 10, y: 17), eoFill: rule))
                #expect(!normalized.contains(CGPoint(x: 3, y: 10), eoFill: rule))
                #expect(!normalized.contains(CGPoint(x: 17, y: 10), eoFill: rule))
            }
            #expect(normalized.boundingRect == CGRect(x: 0, y: 0, width: 20, height: 20))
        }
    }

    @Test func aSubpathThatDoesntCrossItselfStaysAsItWas() {
        func curves(_ path: Path) -> Int {
            var count = 0
            path.forEach { if case .curve = $0 { count += 1 } }
            return count
        }
        let circle = Path(ellipseIn: CGRect(x: 0, y: 0, width: 40, height: 40))
        let normalized = circle.normalized()
        #expect(curves(normalized) == curves(circle) && curves(circle) > 0)
        #expect(normalized.boundingRect == circle.boundingRect)
        let square = Path(CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(square.normalized(eoFill: false).boundingRect == square.boundingRect)
    }
}
