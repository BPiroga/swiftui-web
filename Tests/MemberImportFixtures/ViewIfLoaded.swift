// A package that turns on MemberImportVisibility and imports only SwiftUI (swiftui-introspect's
// IntrospectionSelector.swift) reaches UIKit's members through SwiftUI's re-export, as on iOS.
import SwiftUI

extension UIViewController {
    public var _fixtureViewIfLoaded: UIView? { viewIfLoaded }
}
