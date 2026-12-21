// Path.normalized(eoFill:): overlapping subpaths merge into one area, and under the even-odd
// rule a subpath inside another becomes a hole that either fill rule leaves empty.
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
}
