// A file that imports SwiftUI and Combine's names makes an empty array of cancellables with
// the array-type call, as OldOS's Safari model does (`[AnyCancellable]()`).
import Testing
import SwiftUI
import WebCombine

@MainActor private final class PageModel {
    var cancellables = [AnyCancellable]()
}

@Suite @MainActor struct CombineNamesTests {
    @Test func anEmptyArrayOfCancellablesIsMadeByItsType() {
        let model = PageModel()
        model.cancellables.append(AnyCancellable {})
        #expect(model.cancellables.count == 1)
    }
}
