// swift-tools-version: 6.2
// Modules named after Apple's, for wasm only (decision 0021): `Combine` re-exports WebCombine
// and `Foundation` re-exports WebFoundation (decision 0017) with the names Apple's Foundation
// re-exports, so an app file's `import Foundation` or `import Combine` means what it does on
// iOS. An app's Package.swift adds them next to the SwiftUI product:
//     .package(name: "Shadows", path: "<SwiftUIWeb>/Packages/Shadows"),
//     .product(name: "Foundation", package: "Shadows", condition: .when(platforms: [.wasi])),
//     .product(name: "Combine", package: "Shadows", condition: .when(platforms: [.wasi])),
// `os` and `OSLog` (`Logger` over the console), `CoreGraphics` (the geometry and image types),
// `ImageIO` (image sources over WebImageIO, and destinations), `CoreImage` (WebGraphics's WebCoreImage),
// `MobileCoreServices` (the `kUTType` names and tag functions) and `CoreServices` (which
// re-exports it), `SystemConfiguration` (network reachability over the browser's online state),
// `Network` (`NWPathMonitor` over the same state), `dnssd` (DNS Service Discovery, which reports
// no daemon, and its TXT records),
// `LocalAuthentication` (an `LAContext` that
// reports no biometry, as on a device without it), `Vision` (the requests and observations, whose
// handler reports that a page can't run them), `FoundationNetworking` (the URLSession names,
// where Linux's Foundation keeps them), `FoundationXML` (XMLParser, likewise) and
// `UniformTypeIdentifiers` (`UTType`), `CommonCrypto` (the C digest and HMAC functions over
// SwiftUIWeb's CryptoKit), `Compression` and `zlib` (the coders over WebFoundationFormats' formats),
// `CoreText` (the font manager's registration calls, `CTFont` as UIKitWeb's `UIFont`, and the typesetter, lines and runs over WebGraphics' `TextTypesetter`), `QuartzCore` (UIKitWeb's Core Animation layers, animations, display links and 3D transforms under their module name), `Metal` (no GPU device, so `MTLCreateSystemDefaultDevice()` is nil, with the types and descriptors apps store), `MetalKit` (`MTKView` and its delegate, with no drawable), `Symbols` (the symbol effect types), `Accelerate` (vImage's buffers and box filter), `simd` (the vector names and functions over the standard library's SIMD types),
// `XCTest` (`XCTFail` and the test observation names that libraries use outside tests)
// are here for the same reason as the rest, and so is
// `CoreData` (WebCoreData; the app's models go through SwiftUIWeb's CoreDataModel plugin). With
// `CoreGraphics` importable on wasm, SwiftUIWeb's own sources test for Apple's with
// `canImport(CoreGraphics) && !os(WASI)`.
// `Dispatch` (WebFoundation's queues, for packages that import it by name), `CoreFoundation`
// (WebFoundation's CF names, which `Security` re-exports as Apple's does),
// `Security` (the keychain item functions over a host store, which `Foundation` re-exports as
// Apple's does) and `SafariServices`
// (`SFSafariViewController` over `WKWebView`) live here for the same reason (decision 0021, the
// Ember app): a root-package module named `Security` would shadow Apple's for every macOS
// build, the testing library's included. Their sources are `#if os(WASI)` too.
// A module named `Foundation` must never be built on macOS or Linux (it would shadow the
// system module for every target compiled after it; the sources are `#if os(WASI)`), and must
// stay out of SwiftUIWeb's own test builds: SwiftPM's wasm test discovery imports XCTest, whose
// binary module wants the SDK's Foundation.
import PackageDescription

let package = Package(
    name: "Shadows",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Foundation", targets: ["Foundation"]),
        .library(name: "Combine", targets: ["Combine"]),
        .library(name: "Security", targets: ["Security"]),
        .library(name: "SafariServices", targets: ["SafariServices"]),
        .library(name: "os", targets: ["os"]),
        .library(name: "OSLog", targets: ["OSLog"]),
        .library(name: "CoreGraphics", targets: ["CoreGraphics"]),
        .library(name: "ImageIO", targets: ["ImageIO"]),
        .library(name: "CoreImage", targets: ["CoreImage"]),
        .library(name: "MobileCoreServices", targets: ["MobileCoreServices"]),
        .library(name: "CoreServices", targets: ["CoreServices"]),
        .library(name: "SystemConfiguration", targets: ["SystemConfiguration"]),
        .library(name: "Network", targets: ["Network"]),
        .library(name: "dnssd", targets: ["dnssd"]),
        .library(name: "LocalAuthentication", targets: ["LocalAuthentication"]),
        .library(name: "Vision", targets: ["Vision"]),
        .library(name: "FoundationNetworking", targets: ["FoundationNetworking"]),
        .library(name: "FoundationXML", targets: ["FoundationXML"]),
        .library(name: "UniformTypeIdentifiers", targets: ["UniformTypeIdentifiers"]),
        .library(name: "CoreData", targets: ["CoreData"]),
        .library(name: "Dispatch", targets: ["Dispatch"]),
        .library(name: "CoreFoundation", targets: ["CoreFoundation"]),
        .library(name: "CommonCrypto", targets: ["CommonCrypto"]),
        .library(name: "Compression", targets: ["Compression"]),
        .library(name: "zlib", targets: ["zlib"]),
        .library(name: "Accelerate", targets: ["Accelerate"]),
        .library(name: "simd", targets: ["simd"]),
        .library(name: "CoreText", targets: ["CoreText"]),
        .library(name: "QuartzCore", targets: ["QuartzCore"]),
        .library(name: "Metal", targets: ["Metal"]),
        .library(name: "MetalKit", targets: ["MetalKit"]),
        .library(name: "Symbols", targets: ["Symbols"]),
        .library(name: "XCTest", targets: ["XCTest"]),
    ],
    // `CoreData` (decision 0024): `import Foundation` re-exports WebCoreData too, as Apple's
    // declares `NSPredicate`, `NSSortDescriptor` and `NSExpression`. Enable it with SwiftUIWeb's.
    // `DecimalFormatting`: `import Foundation` re-exports WebDecimalFormats (`Decimal.FormatStyle`),
    // for an app that names Decimal (Tools/Traits/traits.py).
    traits: [
        .trait(name: "CoreData", description: "`import Foundation` re-exports WebCoreData (`NSPredicate`, `NSSortDescriptor`)."),
        .trait(name: "DecimalFormatting", description: "`import Foundation` re-exports WebDecimalFormats (`Decimal.formatted`, `Decimal.FormatStyle`)."),
    ],
    dependencies: [
        .package(path: "../WebGraphics"),
        .package(path: "../UIKitWeb"),
        .package(name: "SwiftUIWeb", path: "../.."),
    ],
    targets: [
        .target(
            name: "Foundation",
            dependencies: [
                .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebFoundationFormats", package: "WebGraphics"), "Combine", "CoreGraphics",
                "Security", .product(name: "WebGraphics", package: "WebGraphics"),
                .product(name: "WebCoreData", package: "SwiftUIWeb", condition: .when(traits: ["CoreData"])),
                .product(name: "WebDecimalFormats", package: "WebGraphics", condition: .when(traits: ["DecimalFormatting"])),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Combine",
            dependencies: [.product(name: "WebCombine", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Dispatch",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebCombine", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreFoundation",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebCGFloat", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Security",
            dependencies: ["CoreFoundation", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            // A page runs no test, so this XCTest only reports failures and keeps observers (wasm only).
            name: "XCTest",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Symbols",
            dependencies: [.product(name: "SwiftUI", package: "SwiftUIWeb")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SafariServices",
            dependencies: [.product(name: "SwiftUI", package: "SwiftUIWeb"), .product(name: "WebKit", package: "SwiftUIWeb")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "os",
            // `import os.log` and the other submodules resolve through this clang module of the same
            // name (wasm only: on Apple platforms the SDK's own `os` is the one in scope).
            dependencies: [.target(name: "OSSubmodules", condition: .when(platforms: [.wasi])),
                           .product(name: "WebFoundation", package: "WebGraphics", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(name: "OSSubmodules"),
        .target(
            name: "OSLog",
            dependencies: ["os", "Foundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreGraphics",
            dependencies: [.product(name: "WebGraphics", package: "WebGraphics"), .product(name: "WebCGFloat", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "ImageIO",
            dependencies: ["CoreGraphics", .product(name: "WebImageIO", package: "WebGraphics"), .product(name: "WebImageDestination", package: "WebGraphics"),
                           .product(name: "WebFoundationFormats", package: "WebGraphics"), .product(name: "WebGraphics", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreImage",
            dependencies: ["CoreGraphics", .product(name: "WebCoreImage", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SystemConfiguration",
            // `import SystemConfiguration.CaptiveNetwork` resolves through this clang module of the
            // same name (wasm only, as `os`'s submodules do).
            dependencies: ["CoreFoundation", .product(name: "WebFoundation", package: "WebGraphics"),
                           .target(name: "SCSubmodules", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(name: "SCSubmodules"),
        .target(
            name: "FoundationNetworking",
            dependencies: ["Foundation", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "FoundationXML",
            dependencies: ["Foundation", .product(name: "WebFoundationFormats", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CommonCrypto",
            dependencies: [.product(name: "CryptoKit", package: "SwiftUIWeb")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Compression",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebFoundationFormats", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "zlib",
            dependencies: [.product(name: "WebFoundationFormats", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Accelerate",
            dependencies: [.product(name: "WebFoundationFormats", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "simd",
            dependencies: [.product(name: "WebSIMD", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreText",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebGraphics", package: "WebGraphics"),
                           .product(name: "WebFoundationFormats", package: "WebGraphics"),
                           .product(name: "UIKitWebCore", package: "UIKitWeb", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "QuartzCore",
            dependencies: ["Foundation", "CoreGraphics",
                           .product(name: "UIKitWebCore", package: "UIKitWeb", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Metal",
            dependencies: ["Foundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "MetalKit",
            dependencies: ["Metal", "CoreGraphics",
                           .product(name: "UIKitWebCore", package: "UIKitWeb", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Network",
            dependencies: ["Security", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "LocalAuthentication",
            dependencies: ["Foundation", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Vision",
            dependencies: ["ImageIO", "CoreImage", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "MobileCoreServices",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "dnssd",
            dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreServices",
            dependencies: ["MobileCoreServices"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "UniformTypeIdentifiers",
            dependencies: ["Foundation", .product(name: "WebGraphics", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "CoreData",
            dependencies: [.product(name: "WebCoreData", package: "SwiftUIWeb")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ]
)
