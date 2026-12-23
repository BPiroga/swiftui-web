// A package built with MemberImportVisibility sees UIKit's members through `import SwiftUI`
// (MemberImportFixtures), as swiftui-introspect's selector does with `viewIfLoaded`.
import Testing
import SwiftUI
import MemberImportFixtures

@Suite @MainActor struct MemberImportTests {
    @Test func aControllerViewIsReachedThroughSwiftUI() {
        let controller = UIViewController()
        #expect(controller._fixtureViewIfLoaded == nil)
        _ = controller.view
        #expect(controller._fixtureViewIfLoaded != nil)
    }
}
