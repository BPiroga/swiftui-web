// Apps run on wasm, where `import SwiftUI` names WebCombine's `AnyCancellable` once. On Apple
// platforms SwiftUI keeps an alias beside Apple's Combine class, so this check is for the rest.
#if !canImport(Darwin)
import Testing
import SwiftUI

// OldOS's Safari model, which imports SwiftUI alone.
@MainActor private final class PageModel { var cancellables = [AnyCancellable]() }

@Suite @MainActor struct CombineNamesTests {
    @Test func anEmptyArrayOfCancellablesIsMadeByItsType() {
        let model = PageModel()
        model.cancellables.append(AnyCancellable {})
        #expect(model.cancellables.count == 1)
    }
}
#endif
