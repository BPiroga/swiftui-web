// Dime's UIKit (objc --ios sweep): a colour sheet through UIColorPickerViewController, a tab
// bar delegate that wraps SwiftUI's and forwards by the runtime, a gesture removed by name
// through the settable `gestureRecognizers`, and an icon field that draws no selection.
import Testing
import WebGraphics
@testable import UIKitWebCore
import UIKit

@Suite(.serialized) @MainActor struct DimeUIKitTests {
    final class ColorPicks: NSObject, UIColorPickerViewControllerDelegate {
        var colors: [UIColor] = []
        var continuous: [Bool] = []
        var selects = 0
        var finished = 0
        func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            colors.append(color)
            continuous.append(continuously)
        }
        func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) { selects += 1 }
        func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) { finished += 1 }
    }

    private func host() -> (UIKitScene, UIViewController) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        scene.colorPanelHandler = nil
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 480))
        return (scene, root)
    }

    private func settle(_ scene: UIKitScene) {
        _ = scene.advanceFrame(elapsed: 0.5)
        scene.layout(in: CGSize(width: 320, height: 480))
    }

    private func near(_ a: RGBA, _ b: RGBA) -> Bool {
        abs(a.red - b.red) < 0.001 && abs(a.green - b.green) < 0.001 && abs(a.blue - b.blue) < 0.001 && abs(a.alpha - b.alpha) < 0.001
    }

    /// A colour well opens the picker (issue 720, SwiftUIExperiments' ink colour): the chooser
    /// opens on its colour, a pick becomes the well's colour with `.valueChanged`, and once the
    /// chooser closes the well opens it again.
    @Test func aColorWellOpensThePicker() {
        let (scene, root) = host()
        var requests: [ColorPanelRequest] = []
        scene.colorPanelHandler = { requests.append($0); return true }
        defer { scene.colorPanelHandler = nil }
        let well = UIColorWell(frame: CGRect(x: 20, y: 20, width: 28, height: 28))
        well.selectedColor = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
        well.supportsAlpha = false
        var changes = 0
        well.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        root.view.addSubview(well)
        scene.layout(in: CGSize(width: 320, height: 480))
        #expect(well.accessibilityActivate())
        settle(scene)
        #expect(requests.count == 1 && !requests[0].supportsOpacity)
        #expect(near(requests[0].color, RGBA(red: 0, green: 0, blue: 1, alpha: 1)))
        #expect(root.presentedViewController === well.presentedPicker && well.presentedPicker != nil)
        // A second tap while it is open opens nothing more.
        well.sendActions(for: .primaryActionTriggered)
        #expect(requests.count == 1)
        scene.colorPanel(requests[0].identifier, didPick: RGBA(red: 1, green: 0.5, blue: 0))
        #expect(changes == 1)
        #expect(near(well.selectedColor!.rgba(for: .light), RGBA(red: 1, green: 0.5, blue: 0, alpha: 1)))
        scene.colorPanelDidClose(requests[0].identifier)
        settle(scene)
        #expect(well.presentedPicker == nil && root.presentedViewController == nil)
        well.sendActions(for: .primaryActionTriggered)
        settle(scene)
        #expect(requests.count == 2 && near(requests[1].color, RGBA(red: 1, green: 0.5, blue: 0, alpha: 1)))
        scene.colorPanelDidClose(requests[1].identifier)
        settle(scene)
        // A disabled well opens nothing.
        well.isEnabled = false
        well.sendActions(for: .primaryActionTriggered)
        settle(scene)
        #expect(requests.count == 2)
    }

    @Test func colorPickerOpensTheHostsChooser() {
        let (scene, root) = host()
        var requests: [ColorPanelRequest] = []
        scene.colorPanelHandler = { requests.append($0); return true }
        defer { scene.colorPanelHandler = nil }
        let picks = ColorPicks()
        let picker = UIColorPickerViewController()
        picker.selectedColor = UIColor(red: 1, green: 0, blue: 0, alpha: 0.5)
        picker.supportsAlpha = false
        picker.title = "Colour"
        picker.delegate = picks
        #expect(picker.modalPresentationStyle == .overFullScreen && picker.presentationController == nil)
        root.present(picker, animated: true)
        settle(scene)
        // The chooser opens on the selected colour; the picker stays presented while it is open.
        #expect(requests.count == 1 && !requests[0].supportsOpacity)
        #expect(near(requests[0].color, RGBA(red: 1, green: 0, blue: 0, alpha: 0.5)))
        #expect(root.presentedViewController === picker && picker.hostRequestIdentifier == requests[0].identifier)
        // A pick becomes the selected colour (keeping its alpha) and reaches the delegate both ways.
        let identifier = requests[0].identifier
        scene.colorPanel(identifier, didPick: RGBA(red: 0, green: 0.5, blue: 1))
        #expect(picks.colors.count == 1 && picks.continuous == [false] && picks.selects == 1)
        #expect(near(picker.selectedColor.rgba(for: .light), RGBA(red: 0, green: 0.5, blue: 1, alpha: 0.5)))
        #expect(picks.colors.first === picker.selectedColor)
        // The chooser closing dismisses the picker and finishes it, once; later answers reach no one.
        scene.colorPanelDidClose(identifier)
        settle(scene)
        #expect(picks.finished == 1 && root.presentedViewController == nil)
        scene.colorPanel(identifier, didPick: .black)
        scene.colorPanelDidClose(identifier)
        #expect(picks.colors.count == 1 && picks.finished == 1)
    }

    @Test func aTapOnTheClearViewClosesThePicker() {
        let (scene, root) = host()
        scene.colorPanelHandler = { _ in true }
        defer { scene.colorPanelHandler = nil }
        let picks = ColorPicks()
        let picker = UIColorPickerViewController()
        picker.delegate = picks
        root.present(picker, animated: false)
        settle(scene)
        #expect(root.presentedViewController === picker && picker.view.frame == CGRect(x: 0, y: 0, width: 320, height: 480))
        scene.pointerDown(at: CGPoint(x: 160, y: 240), type: .touch, time: 0)
        scene.pointerUp(at: CGPoint(x: 160, y: 240), time: 0.05)
        settle(scene)
        #expect(picks.finished == 1 && root.presentedViewController == nil)
    }

    @Test func withoutAChooserThePickerFinishesAtOnce() {
        let (scene, root) = host()
        let picks = ColorPicks()
        let picker = UIColorPickerViewController()
        picker.delegate = picks
        root.present(picker, animated: false)
        settle(scene)
        #expect(picks.finished == 1 && picks.colors.isEmpty && root.presentedViewController == nil)
    }

    @Test func gestureRecognizersCanBeSet() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let pan = UIPanGestureRecognizer { _ in }
        pan.name = "drag-to-add"
        let tap = UITapGestureRecognizer { _ in }
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(tap)
        // Dime's removal by name: the pan leaves the view, the tap stays.
        view.gestureRecognizers?.removeAll { $0.name == "drag-to-add" }
        #expect(view.gestureRecognizers?.count == 1 && view.gestureRecognizers?.first === tap)
        #expect(pan.view == nil && tap.view === view)
        // Setting another view's array moves a recognizer there; nil detaches them all.
        let other = UIView()
        other.gestureRecognizers = [tap, pan, tap]
        #expect(other.gestureRecognizers?.count == 2 && tap.view === other && pan.view === other && view.gestureRecognizers == nil)
        other.gestureRecognizers = nil
        #expect(other.gestureRecognizers == nil && tap.view == nil && pan.view == nil)
    }

    final class IconField: UITextField {
        override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    }

    @Test func aTextFieldSubclassCanDrawNoSelection() {
        let range = UITextRange(start: UITextPosition(offset: 0), end: UITextPosition(offset: 3))
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        field.text = "Hello"
        #expect(field.selectionRects(for: range).count == 1)
        #expect(field.selectionRects(for: UITextRange(start: UITextPosition(offset: 2), end: UITextPosition(offset: 2))).isEmpty)
        let icon = IconField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        icon.text = "Hello"
        let input: any UITextInput = icon
        #expect(input.selectionRects(for: range).isEmpty)
    }

    #if canImport(ObjectiveC)
    final class Selections: NSObject, UITabBarControllerDelegate {
        var selected: [String] = []
        func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
            viewController.title != "Locked"
        }
        func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
            selected.append(viewController.title ?? "?")
        }
    }

    /// Dime's instant tab transition: it answers for the animator and hands every other call to
    /// the delegate it wraps, by the runtime.
    final class Wrapper: NSObject, UITabBarControllerDelegate {
        nonisolated(unsafe) weak var forwarded: (any UITabBarControllerDelegate)?
        nonisolated override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || (forwarded?.responds(to: selector) ?? false)
        }
        nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
            forwarded?.responds(to: selector) == true ? forwarded : nil
        }
        func tabBarController(_ tabBarController: UITabBarController, animationControllerForTransitionFrom fromVC: UIViewController,
                              to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { nil }
    }

    @Test func aWrappingTabDelegateForwardsByTheRuntime() {
        let (scene, _) = host()
        let screens = ["Home", "Locked", "Settings"].map { title -> UIViewController in
            let controller = UIViewController()
            controller.title = title
            controller.tabBarItem = UITabBarItem(title: title, image: nil, tag: 0)
            return controller
        }
        let tabs = UITabBarController()
        tabs.viewControllers = screens
        scene.windows.first?.rootViewController = tabs
        scene.layout(in: CGSize(width: 320, height: 480))
        let selections = Selections()
        let wrapper = Wrapper()
        wrapper.forwarded = selections
        tabs.delegate = wrapper
        #expect(wrapper.responds(to: #selector(UITabBarControllerDelegate.tabBarController(_:didSelect:))))
        #expect(!Wrapper().responds(to: #selector(UITabBarControllerDelegate.tabBarController(_:didSelect:))))
        // The tab bar asks before switching and reports the switch, through the wrapper.
        #expect(tabs.delegateShouldSelect(screens[2]) && !tabs.delegateShouldSelect(screens[1]))
        tabs.selectedIndex = 2
        tabs.delegateDidSelect(screens[2])
        #expect(selections.selected.last == "Settings")
        // With nothing to forward to, the tab bar's own answers stand.
        wrapper.forwarded = nil
        #expect(tabs.delegateShouldSelect(screens[1]))
    }
    #endif
}
