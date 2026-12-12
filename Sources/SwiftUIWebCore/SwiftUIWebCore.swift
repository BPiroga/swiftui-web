// The graphics substrate (Packages/WebGraphics) is part of this module's surface: CGRect and
// friends on wasm, Path, the display list, text engines.
@_exported import WebGraphics
@_exported import CoreTransferable   // Transferable and its representations, as SwiftUI re-exports them

/// Version of the SwiftUIWeb implementation. Bumped by release tooling.
public enum SwiftUIWebVersion {
    public static let string = "0.0.1-dev"
}
