// A text field's delegate (Controls/UITextField.swift): a method the delegate leaves out gets
// UIKit's answer, and with the Objective-C runtime the methods are optional, so an app can ask
// whether its delegate implements one (OldOS's `delegate?.textFieldShouldReturn?(field)`, #479).
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TextFieldDelegateTests {
    private func scene() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
    }

    @MainActor final class Counter { var count = 0 }
    /// Implements nothing.
    final class Quiet: NSObject, UITextFieldDelegate {}
    /// Keeps Return and the clear button from doing anything.
    final class Refuses: NSObject, UITextFieldDelegate {
        var returns = 0
        func textFieldShouldReturn(_ textField: UITextField) -> Bool { returns += 1; return false }
        func textFieldShouldClear(_ textField: UITextField) -> Bool { false }
    }

    @Test func aMethodTheDelegateLeavesOutGetsUIKitsAnswer() {
        scene()
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        let exits = Counter()
        field.addAction(UIAction { _ in exits.count += 1 }, for: .editingDidEndOnExit)
        let quiet = Quiet(), refuses = Refuses()
        field.delegate = quiet
        field.hostDidSubmit()
        #expect(exits.count == 1)
        field.delegate = refuses
        field.hostDidSubmit()
        #expect(exits.count == 1 && refuses.returns == 1)
        field.text = "keep"
        field.clear()
        #expect(field.text == "keep")
        field.delegate = quiet
        field.clear()
        #expect(field.text == "")
    }

    #if canImport(ObjectiveC)
    @Test func anAppAsksWhetherItsDelegateImplementsAMethod() {
        scene()
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        let quiet = Quiet(), refuses = Refuses()
        field.delegate = quiet
        #expect(field.delegate?.textFieldShouldReturn?(field) == nil)
        field.delegate = refuses
        #expect(field.delegate?.textFieldShouldReturn?(field) == false && refuses.returns == 1)
    }
    #endif
}
