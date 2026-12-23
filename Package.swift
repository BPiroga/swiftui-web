// swift-tools-version: 6.2
import PackageDescription
import CompilerPluginSupport

// SwiftUIWeb: an open-source SwiftUI reimplementation that runs unmodified SwiftUI
// source in the browser (WebAssembly + Canvas) and, later, natively.
//
// Module layout (see Docs/ARCHITECTURE.md):
//   SwiftUI              thin re-export so apps can `import SwiftUI` unchanged
//   SwiftUIWebCore       API + runtime + layout + text + display list
//   SwiftUIWebHeadless   headless renderer over the substrate's recorded text metrics
//   SwiftUIWebCanvas     the runtime in the substrate's wasm canvas host
//   SwiftUIWebNative     the runtime in the substrate's AppKit host
//   SwiftUIWebTestSupport fixture registry, golden codecs, comparators
//   SwiftUIWebUIKit      UIViewRepresentable / UIViewControllerRepresentable over UIKitWeb (decision 0014)
//   Packages/WebGraphics the graphics substrate shared with UIKitWeb (decision 0014)
//   Packages/UIKitWeb    the UIKit reimplementation SwiftUI depends on, as Apple's does on iOS

// The wasm test binary's stack, as every app's (Examples/*/Package.swift): 4 MiB. Swift links wasm
// with the data at a fixed base and the stack after it, growing down toward the data, so running
// past the default stack writes over the runtime's and malloc's state with no trap at the time
// (which showed up as crashes in unrelated places, PR 748). (--stack-first can't be added: the
// toolchain's --global-base sits below any stack that size.)
let wasmTestStack: [LinkerSetting] = [
    .unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))
]

let package = Package(
    name: "SwiftUIWeb",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SwiftUI", targets: ["SwiftUI"]),
        .library(name: "Charts", targets: ["Charts"]),
        .library(name: "MapKit", targets: ["MapKit"]),
        .library(name: "SceneKit", targets: ["SceneKit"]),
        .library(name: "SpriteKit", targets: ["SpriteKit"]),
        .library(name: "ARKit", targets: ["ARKit"]),
        .library(name: "AVFoundation", targets: ["AVFoundation"]),
        .library(name: "AVFAudio", targets: ["AVFAudio"]),
        .library(name: "AVKit", targets: ["AVKit"]),
        .library(name: "Speech", targets: ["Speech"]),
        .library(name: "SwiftData", targets: ["SwiftData"]),
        // Core Data (the shadow `CoreData` module in Packages/Shadows re-exports it on wasm), and
        // the build plugin that turns an app's `.xcdatamodeld` into Swift.
        .library(name: "WebCoreData", targets: ["WebCoreData"]),
        .plugin(name: "CoreDataModel", targets: ["CoreDataModel"]),
        // The build plugin that writes an app's asset symbols (`ImageResource.logo`,
        // `ColorResource.accent`) from its `.xcassets`, as Xcode does.
        .plugin(name: "AssetSymbols", targets: ["AssetSymbols"]),
        // The build plugin that writes an app's intent classes from its `.intentdefinition` files, as Xcode does.
        .plugin(name: "IntentDefinitions", targets: ["IntentDefinitions"]),
        .library(name: "CryptoKit", targets: ["CryptoKit"]),
        .library(name: "CoreHaptics", targets: ["CoreHaptics"]),
        .library(name: "WidgetKit", targets: ["WidgetKit"]),
        .library(name: "EventKit", targets: ["EventKit"]),
        .library(name: "EventKitUI", targets: ["EventKitUI"]),
        .library(name: "Intents", targets: ["Intents"]),
        .library(name: "IntentsUI", targets: ["IntentsUI"]),
        .library(name: "Contacts", targets: ["Contacts"]),
        .library(name: "ContactsUI", targets: ["ContactsUI"]),
        .library(name: "CoreTransferable", targets: ["CoreTransferable"]),
        .library(name: "ActivityKit", targets: ["ActivityKit"]),
        .library(name: "BackgroundTasks", targets: ["BackgroundTasks"]),
        .library(name: "Translation", targets: ["Translation", "_Translation_SwiftUI"]),
        .library(name: "TipKit", targets: ["TipKit"]),
        .library(name: "JavaScriptCore", targets: ["JavaScriptCore"]),
        .library(name: "CloudKit", targets: ["CloudKit"]),
        .library(name: "Photos", targets: ["Photos"]),
        .library(name: "PhotosUI", targets: ["PhotosUI"]),
        .library(name: "AuthenticationServices", targets: ["AuthenticationServices"]),
        .library(name: "CoreMotion", targets: ["CoreMotion"]),
        .library(name: "AudioToolbox", targets: ["AudioToolbox"]),
        .library(name: "PDFKit", targets: ["PDFKit"]),
        .library(name: "CoreSpotlight", targets: ["CoreSpotlight"]),
        .library(name: "NaturalLanguage", targets: ["NaturalLanguage"]),
        .library(name: "FoundationModels", targets: ["FoundationModels"]),
        .library(name: "QuickLook", targets: ["QuickLook"]),
        .library(name: "LinkPresentation", targets: ["LinkPresentation"]),
        .library(name: "WeatherKit", targets: ["WeatherKit"]),
        .library(name: "MediaPlayer", targets: ["MediaPlayer"]),
        .library(name: "CoreTelephony", targets: ["CoreTelephony"]),
        .library(name: "WatchConnectivity", targets: ["WatchConnectivity"]),
        .library(name: "PencilKit", targets: ["PencilKit"]),
        .library(name: "SQLite3", targets: ["SQLite3"]),
        .library(name: "GameKit", targets: ["GameKit"]),
        .library(name: "HealthKit", targets: ["HealthKit"]),
        .library(name: "StoreKit", targets: ["StoreKit"]),
        .library(name: "AppIntents", targets: ["AppIntents"]),
        .library(name: "WebKit", targets: ["WebKit"]),
        .library(name: "SwiftUIWebCanvas", targets: ["SwiftUIWebCanvas"]),
        .library(name: "SwiftUIWebNative", targets: ["SwiftUIWebNative"]),
        .library(name: "SwiftUIWebHeadless", targets: ["SwiftUIWebHeadless"]),
        .library(name: "FixtureKit", targets: ["FixtureKit"]),
        .library(name: "SwiftUIWebFixtures", targets: ["SwiftUIWebFixtures"]),
    ],
    // Opt-in parts of the `SwiftUI` module (decision 0024). An app enables one on its dependency,
    // `.package(name: "SwiftUIWeb", path: ..., traits: ["CoreData"])`; Tools/Traits/traits.py
    // says which an app needs. Off by default, so Counter's bundle stays as it is (decision 0006).
    traits: [
        .trait(name: "CoreData", description: "`import SwiftUI` re-exports WebCoreData on wasm (`@FetchRequest`, `FetchedResults`), as Apple's SwiftUI declares them."),
        .trait(name: "FoundationFormats", description: "`import SwiftUI` re-exports WebFoundationFormats on wasm (`DateComponentsFormatter`, `ByteCountFormatter`, list and duration formatting), as Apple's SwiftUI re-exports Foundation."),
        .trait(name: "DecimalFormatting", description: "Charts plots `Decimal` values on wasm (`.value(\"Price\", price)` with a `Decimal` price)."),
        .trait(name: "ImageWriting", description: "`import AVFoundation` (and so AVKit) re-exports ImageIO's image destinations on wasm (`CGImageDestinationCreateWithData`), as Apple's AVFoundation re-exports ImageIO."),
    ],
    dependencies: [
        // The graphics substrate shared with UIKitWeb (decision 0014), and UIKitWeb itself: the
        // `SwiftUI` module re-exports `UIKit` the way Apple's does on iOS.
        .package(path: "Packages/WebGraphics"),
        .package(path: "Packages/UIKitWeb"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
        // Only for the `#Preview` macro plugin (expands to nothing); SwiftPM uses prebuilt libraries.
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "601.0.1"),
        // SQLite's C library for the SQLite3 module, kept out of this repository: SwiftPM fetches
        // it only for an app that uses the SQLite3 product. Exact, so every build has the same SQLite.
        .package(url: "https://github.com/swiftlang/swift-toolchain-sqlite", exact: "1.0.13"),
    ],
    targets: [
        .target(
            name: "SwiftUI",
            dependencies: [
                "SwiftUIWebCore",
                "SwiftUIWebMacros",
                "SwiftUIWebUIKit",
                .product(name: "UIKit", package: "UIKitWeb"),
                .product(name: "WebFoundation", package: "WebGraphics"),
                .product(name: "WebCombine", package: "WebGraphics"),
                .target(name: "SwiftUIWebCanvas", condition: .when(platforms: [.wasi])),
                .target(name: "SwiftUIWebNative", condition: .when(platforms: [.macOS])),
                .target(name: "WebCoreData", condition: .when(platforms: [.wasi], traits: ["CoreData"])),
                .product(name: "WebFoundationFormats", package: "WebGraphics", condition: .when(platforms: [.wasi], traits: ["FoundationFormats"])),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Swift Charts over the display list (sw-frameworks, decision 0018): `import Charts`.
        .target(
            name: "Charts",
            dependencies: ["SwiftUI"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Map, VideoPlayer and WebView (sw-frameworks): painted tiles, host elements over the canvas.
        .target(name: "CoreLocationHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        // CLLocationCoordinate2D as a C struct, imported only on wasm with the Objective-C runtime
        // (CLLocation.swift), so `@objc` properties and MapKit's `@objc` MKAnnotation can take it.
        .systemLibrary(name: "WebCLGeometry"),
        .target(name: "CoreLocation", dependencies: ["CoreLocationHost", "WebCLGeometry", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "MapKit", dependencies: ["SwiftUI", "CoreLocation", .product(name: "UIKit", package: "UIKitWeb")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Scene graphs drawn by projecting their triangles on the CPU, far to near, with flat shading.
        .target(name: "SceneKit", dependencies: ["SwiftUI", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebSIMD", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // SpriteKit: nodes, actions and scenes painted into an SKView or SpriteView.
        .target(name: "SpriteKit", dependencies: ["SwiftUI", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Audio (AVFAudio, which the browser host links), and the player and the camera (AVFoundation,
        // which re-exports AVFAudio as Apple's does). The camera's preview is a CALayer (UIKitWebCore's);
        // its host hook is a module of its own so the host links no capture code (decision 0006).
        // AVFAudio's, Speech's, UserNotifications' and SwiftData's host hooks are modules of their own
        // too (AVFAudioHost and the like), so the browser host installs them without linking the
        // frameworks into every app (decision 0006).
        .target(name: "AVFAudioHost", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AVFAudio", dependencies: ["AVFAudioHost", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AVCaptureHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AVFoundation", dependencies: ["AVFAudio", "AVCaptureHost", .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "UIKitWebCore", package: "UIKitWeb"),
                                                .product(name: "WebCoreImage", package: "WebGraphics"),
                                                .product(name: "WebImageIO", package: "WebGraphics", condition: .when(platforms: [.wasi])),
                                                .product(name: "WebImageDestination", package: "WebGraphics", condition: .when(platforms: [.wasi], traits: ["ImageWriting"]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AVKit", dependencies: ["SwiftUI", "AVFoundation", .product(name: "UIKit", package: "UIKitWeb")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "SwiftDataHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "SwiftData", dependencies: ["SwiftDataHost", "SwiftUIWebCore", "SwiftDataMacros", .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebCombine", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // The `@Model`, `#Predicate` and `@ModelActor` macros (host-compiled, as `#Preview`'s plugin).
        .macro(
            name: "SwiftDataMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Core Data over SwiftData's host storage: NSManagedObject, contexts, stores, NSPredicate,
        // NSSortDescriptor, `@FetchRequest`. Its own module, so nothing here reaches the bundles
        // of apps that do not import CoreData (the size gate, decision 0006).
        .target(
            name: "WebCoreData",
            dependencies: ["SwiftUIWebCore", "SwiftData", .product(name: "WebFoundation", package: "WebGraphics"),
                           .product(name: "WebFoundationFormats", package: "WebGraphics"), .product(name: "WebCombine", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The CoreDataModel plugin's tool: `.xcdatamodeld` to Swift (host only).
        .executableTarget(name: "CoreDataModelGen", swiftSettings: [.treatAllWarnings(as: .error)]),
        .plugin(name: "CoreDataModel", capability: .buildTool(), dependencies: ["CoreDataModelGen"]),
        // The AssetSymbols plugin's tool: `.xcassets` to `ImageResource` and `ColorResource` symbols (host only).
        .executableTarget(name: "AssetSymbolsGen", swiftSettings: [.treatAllWarnings(as: .error)]),
        .plugin(name: "AssetSymbols", capability: .buildTool(), dependencies: ["AssetSymbolsGen"]),
        // The IntentDefinitions plugin's tool: `.intentdefinition` to Swift (host only).
        .executableTarget(name: "IntentDefinitionsGen", swiftSettings: [.treatAllWarnings(as: .error)]),
        .plugin(name: "IntentDefinitions", capability: .buildTool(), dependencies: ["IntentDefinitionsGen"]),
        // UserNotifications and its host hook live in UIKitWeb, whose UIKit re-exports them as Apple's
        // does (Harbour's app delegate names UNUserNotificationCenter with only `import UIKit`).
        // Hashes, HMAC and symmetric keys; haptics on hardware without an engine; the app's calls
        // to its widgets (none on the web). Pure Swift values over WebFoundation.
        .target(name: "CryptoKit", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "CoreHaptics", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Its preview context conforms to SwiftUI's `PreviewContext`, as Apple's does.
        .target(name: "WidgetKit", dependencies: ["SwiftUI", "SwiftUIWebMacros", "Intents", "AppIntents", "ActivityKit", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Siri's shortcut, interaction and preference types, and the Add to Siri button and sheets.
        .target(name: "Intents", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "IntentsUI", dependencies: ["Intents", .product(name: "UIKit", package: "UIKitWeb")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Its event queries take an `NSPredicate`, which Apple's Foundation declares and WebCoreData holds here.
        .target(name: "EventKit", dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), "CoreLocation",
                                                 .product(name: "WebGraphics", package: "WebGraphics", condition: .when(platforms: [.wasi, .linux])),
                                                 .target(name: "WebCoreData", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // The system's event viewer, editor and calendar chooser as UIKit controllers.
        .target(name: "EventKitUI", dependencies: ["EventKit", .product(name: "UIKit", package: "UIKitWeb")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // The address book is out of a page's reach: access is declined, the contact types are values.
        .target(name: "Contacts", dependencies: [.product(name: "WebFoundation", package: "WebGraphics"),
                                                 .target(name: "WebCoreData", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // The system's contact picker and contact card as UIKit controllers.
        .target(name: "ContactsUI", dependencies: ["Contacts", .product(name: "UIKit", package: "UIKitWeb"),
                                                   .target(name: "WebCoreData", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Transferable and its representations, below SwiftUI as on Apple's platforms (SwiftUIWebCore
        // re-exports it), so a model file can import it on its own.
        .target(name: "CoreTransferable", dependencies: [.product(name: "WebFoundation", package: "WebGraphics"),
                                                         .product(name: "WebGraphics", package: "WebGraphics"),
                                                         .product(name: "WebCombine", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Live Activities: a page has no Lock Screen or Dynamic Island, so none starts.
        .target(name: "ActivityKit", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Background work, launched while the page is hidden. Its hook (the app's state, SwiftUI's
        // `backgroundTask` actions) is a module of its own, which the SwiftUI runtime links.
        .target(name: "BackgroundTasksHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "BackgroundTasks", dependencies: ["BackgroundTasksHost", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "TranslationHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "Translation",
                dependencies: ["SwiftUI", "TranslationHost", .product(name: "WebFoundation", package: "WebGraphics"),
                               .product(name: "WebFoundationFormats", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "_Translation_SwiftUI", dependencies: ["Translation"], swiftSettings: [.treatAllWarnings(as: .error)]),
        // JSContext and JSValue over the browser's own JavaScript engine, each context a realm of
        // its own (an app links JavaScriptKit anyway, for the canvas host).
        .target(name: "JavaScriptCore",
                dependencies: [.product(name: "WebFoundation", package: "WebGraphics"),
                               .product(name: "JavaScriptKit", package: "JavaScriptKit", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Tips (TipView, popoverTip) with their rules, parameters and events, kept in the page's
        // user defaults; `#Rule` and `@Parameter` are host-compiled macros.
        // iCloud containers, databases, records and operations: the browser has no iCloud account,
        // so the container says so and requests fail as on a signed-out device. Queries take
        // Core Data's NSPredicate on wasm (Foundation's elsewhere).
        .target(name: "CloudKit",
                dependencies: ["CoreLocation", .product(name: "WebFoundation", package: "WebGraphics"),
                               .target(name: "WebCoreData", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "TipKit", dependencies: ["SwiftUI", "TipKitMacros", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .macro(
            name: "TipKitMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The photo library (the app's own saves and picks this session) and the photo pickers
        // over the host's file panel.
        .target(
            name: "Photos",
            dependencies: ["SwiftUI", "CoreLocation", "AVFoundation", .product(name: "WebFoundation", package: "WebGraphics"),
                           .target(name: "WebCoreData", condition: .when(platforms: [.wasi])),
                           .product(name: "WebImageIO", package: "WebGraphics", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(name: "PhotosUI", dependencies: ["SwiftUI", "Photos", .product(name: "WebGraphics", package: "WebGraphics", condition: .when(platforms: [.wasi]))], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Web sign-in, passkeys, saved passwords and Sign in with Apple's button, over the hooks
        // SwiftUIWebCanvas installs (a sign-in window, `navigator.credentials`).
        .target(name: "AuthenticationServicesHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AuthenticationServices", dependencies: ["SwiftUI", "AuthenticationServicesHost", "CryptoKit", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // The motion manager over the browser's motion events.
        .target(name: "CoreMotionHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "CoreMotion", dependencies: ["CoreMotionHost", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "AudioToolbox", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // PDF documents and pages over a PDF's data; the files UIGraphicsPDFRenderer wrote draw as recorded.
        .target(name: "PDFKit", dependencies: [.product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // An app's searchable items, kept by an index a page has no system search to hand them to.
        .target(name: "CoreSpotlight", dependencies: [.product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebGraphics", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // The language of a text, told by its script and, for Latin text, by its common words.
        .target(name: "NaturalLanguage", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // The on-device language model's API (iOS 26): the model reports itself unavailable, as
        // a browser has none, and requests fail as on a device whose model isn't ready.
        // `@Generable` and `@Guide` are host-compiled macros.
        .target(name: "FoundationModels", dependencies: ["FoundationModelsMacros", .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .macro(
            name: "FoundationModelsMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Quick Look's SwiftUI preview: a sheet that shows the file at a URL.
        .target(name: "QuickLook", dependencies: ["SwiftUI"], swiftSettings: [.treatAllWarnings(as: .error)]),
        // Link metadata: the record share sheets take, and a page's title read from its markup.
        .target(name: "LinkPresentation", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Weather: the service's queries and values; requests fail, as a page can't reach Apple's service.
        .target(name: "WeatherKit", dependencies: ["CoreLocation", .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // The media library and music players: the library is empty, as a page has none.
        // The Media Session behind the Now Playing and remote command centres (NowPlayingHost.swift).
        .target(name: "MediaPlayerHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "MediaPlayer", dependencies: ["MediaPlayerHost", "AVFoundation", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Augmented reality: every configuration unsupported (no TrueDepth camera or tracked pose),
        // running one fails the session through its delegate.
        .target(name: "ARKit", dependencies: ["SceneKit", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Cellular services: none, as a page has no radio.
        .target(name: "CoreTelephony", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // A paired Apple Watch: none, as a page has no watch to talk to.
        .target(name: "WatchConnectivity", dependencies: [.product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Drawing with a finger, a mouse or a pen: a canvas of strokes (no pressure or tilt reaches the page).
        .target(name: "PencilKit", dependencies: [.product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Apple's SQLite3 module: SQLite's own C library, from the Swift project's SQLite package
        // (pinned above), which only an app that uses SQLite3 downloads (Sources/SQLite3/README.md).
        .target(name: "SQLite3", dependencies: [.product(name: "SwiftToolchainCSQLite", package: "swift-toolchain-sqlite")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Health data: none, as a page has no health store. Its queries take an `NSPredicate`.
        .target(name: "HealthKit", dependencies: [.product(name: "WebFoundation", package: "WebGraphics"),
                                                  .target(name: "WebCoreData", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        // Game Center: no one is signed in, as a page has no Game Center account.
        .target(name: "GameKit", dependencies: [.product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "SpeechRecognitionHost", swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "Speech", dependencies: ["SpeechRecognitionHost", "AVFAudio", "AVFoundation", .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        .target(name: "WebKit", dependencies: ["SwiftUI", .product(name: "UIKit", package: "UIKitWeb")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // In-app purchases with an empty store (no products load on the web) and its SwiftUI views.
        .target(
            name: "StoreKit",
            dependencies: ["SwiftUI", .product(name: "UIKit", package: "UIKitWeb"),
                           .product(name: "WebFoundation", package: "WebGraphics"),
                           .product(name: "WebFoundationFormats", package: "WebGraphics", condition: .when(platforms: [.wasi], traits: ["FoundationFormats"])),
                           .product(name: "WebDecimalFormats", package: "WebGraphics", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Intents, entities and App Shortcuts. Nothing runs them from Siri or Shortcuts on the web;
        // Button(intent:) and Toggle(isOn:intent:) run them.
        .target(name: "AppIntents", dependencies: ["SwiftUI", "SwiftUIWebMacros", "CoreSpotlight", .product(name: "UIKit", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")], swiftSettings: [.treatAllWarnings(as: .error)]),
        // The representables (decision 0014, Phase 2): UIKit views hosted as SwiftUI leaves.
        .target(
            name: "SwiftUIWebUIKit",
            dependencies: ["SwiftUIWebCore", .product(name: "UIKitWebCore", package: "UIKitWeb"), .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Compiler plugin: `#Preview` expands to nothing, so preview blocks in app sources compile.
        .macro(
            name: "SwiftUIWebMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SwiftUIWebCore",
            dependencies: ["BackgroundTasksHost", "CoreTransferable", .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebCombine", package: "WebGraphics"), .product(name: "WebGraphics", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SwiftUIWebHeadless",
            dependencies: ["SwiftUIWebCore", .product(name: "WebGraphicsHeadless", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SwiftUIWebTestSupport",
            dependencies: ["SwiftUIWebCore", "SwiftUIWebHeadless"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The native macOS host: the runtime in the substrate's AppKit host (decisions 0012, 0014).
        // Its sources are `#if canImport(AppKit)`, so the target is empty elsewhere.
        .target(
            name: "SwiftUIWebNative",
            dependencies: ["SwiftUIWebCore", .product(name: "WebGraphicsNative", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The browser host: the runtime in the substrate's canvas host (decisions 0007, 0014).
        .target(
            name: "SwiftUIWebCanvas",
            dependencies: [
                "SwiftUIWebCore",
                // The audio, speech, notification and data stand-ins' host hooks (decisions
                // 0021, 0022): Web Audio, the microphone, the on-device recogniser fed the app's
                // buffers, the Notification API, geolocation, localStorage for SwiftData's stores.
                // Each is a module of its own, so no framework is linked into every app (0006).
                "AVFAudioHost", "AVCaptureHost", "SpeechRecognitionHost", .product(name: "UserNotificationsHost", package: "UIKitWeb"), "CoreLocationHost", "CoreMotionHost", "SwiftDataHost", "AuthenticationServicesHost", "TranslationHost", "MediaPlayerHost",
                // The on-screen keyboard's frame from the visual viewport into UIKitScene (KeyboardHost.swift).
                .product(name: "UIKitWebCore", package: "UIKitWeb"),
                .product(name: "WebGraphicsCanvas", package: "WebGraphics"),
                .product(name: "JavaScriptEventLoop", package: "JavaScriptKit", condition: .when(platforms: [.wasi])),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // FixtureKit is the SwiftUIWeb twin of Harness/Sources/FixtureKit; SwiftUIWebFixtures compiles
        // the fixture sources shared with Harness/ (which builds them against Apple's SwiftUI).
        .target(
            name: "FixtureKit",
            dependencies: ["SwiftUI"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SwiftUIWebFixtures",
            dependencies: ["SwiftUI", "FixtureKit", "Charts", "MapKit", "AVKit", "WebKit"],
            path: "Fixtures/Sources",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The Linux and wasm Testing modules declare a `_Testing_UIKit` cross-import overlay that
        // does not exist on those platforms; with `import SwiftUI` re-exporting UIKitWeb's `UIKit`, the tests would try
        // to load it. Disable overlay lookup for those test builds.
        .testTarget(
            name: "CoreRuntimeTests",
            dependencies: ["SwiftUI", "Charts", "MapKit", "CoreLocation", "AVKit", "Speech", "SwiftData", .product(name: "UserNotifications", package: "UIKitWeb"), "WebKit", "StoreKit", "AppIntents", "Photos", "PhotosUI", "PDFKit", "CoreSpotlight", "AuthenticationServices", "AuthenticationServicesHost", "CryptoKit", "CoreMotion", "CoreMotionHost", "AVFoundation", "AVCaptureHost", "ActivityKit", "BackgroundTasks", "BackgroundTasksHost", "TipKit", "Translation", "TranslationHost", "QuickLook", "SceneKit", "SpriteKit", "ARKit", "EventKitUI", "ContactsUI", "IntentsUI", "WidgetKit", "MediaPlayer", "MediaPlayerHost", "CoreTelephony", "WatchConnectivity", "PencilKit", "GameKit", "HealthKit", "SwiftUIWebTestSupport", "FixtureKit", "SwiftUIWebFixtures", "LanguageMode5Fixtures", "MemberImportFixtures", .product(name: "WebFoundation", package: "WebGraphics"),
                           .product(name: "WebCoreImage", package: "WebGraphics")],
            // MemberImportVisibility: on macOS the tests' modules load AppKit, which loads Apple's
            // SwiftUICore, and under Swift 6.4's build system its extension members reached these
            // files unimported (`animatableData` and `AttributeScopes.SwiftUIAttributes` were ambiguous).
            swiftSettings: [.treatAllWarnings(as: .error), .enableUpcomingFeature("MemberImportVisibility"), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))],
            linkerSettings: wasmTestStack
        ),
        // A file built with MemberImportVisibility, as swiftui-introspect is, that names UIKit's
        // members with only `import SwiftUI`.
        .target(
            name: "MemberImportFixtures",
            dependencies: ["SwiftUI"],
            path: "Tests/MemberImportFixtures",
            swiftSettings: [.enableUpcomingFeature("MemberImportVisibility")]
        ),
        // A Swift 5 language mode type for the tests, as packages built in that mode (swift-perception)
        // see this SwiftUI.
        .target(
            name: "LanguageMode5Fixtures",
            dependencies: ["SwiftUI", "AVFoundation", "WebKit"],
            path: "Tests/LanguageMode5Fixtures",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // JavaScriptCore on its own: under Node (the wasm tests) against its real engine; natively,
        // where there is no engine, that no context is made.
        // SQLite3 on its own, on every platform (WASI under Node). From Swift 6.4 each test target
        // gets its own wasm runner, and PackageToJS's runtime needs JavaScriptKit's exports in it.
        .testTarget(
            name: "SQLite3Tests",
            dependencies: ["SQLite3", .product(name: "JavaScriptKit", package: "JavaScriptKit", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "JavaScriptCoreTests",
            dependencies: ["JavaScriptCore", .product(name: "WebFoundation", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // CloudKit on its own: the container, its databases and records (no other framework, so the
        // module is the only CloudKit the tests see on Apple's platforms).
        .testTarget(
            name: "CloudKitTests",
            dependencies: ["CloudKit", .product(name: "WebFoundation", package: "WebGraphics"),
                           .product(name: "JavaScriptKit", package: "JavaScriptKit", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Core Data against models the plugin generates (Tests/CoreDataTests/Library.xcdatamodeld,
        // Shelves.xcdatamodeld's two versions with the mapping model between them, and
        // Ledger.xcdatamodeld's two versions that differ only in version hash modifiers).
        .testTarget(
            name: "CoreDataTests",
            dependencies: ["SwiftUI", "WebCoreData", "SwiftData", "SwiftUIWebTestSupport", .product(name: "WebFoundation", package: "WebGraphics")],
            exclude: ["Library.xcdatamodeld", "Shelves.xcdatamodeld", "Shelves1toShelves2.xcmappingmodel", "Ledger.xcdatamodeld"],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))],
            plugins: ["CoreDataModel"]
        ),
        // The intents, types and enums the IntentDefinitions plugin writes for
        // Tests/IntentDefinitionsTests/Base.lproj/Widgets.intentdefinition, in a widget's configuration.
        .testTarget(
            name: "IntentDefinitionsTests",
            dependencies: ["SwiftUI", "Intents", "WidgetKit", .product(name: "WebFoundation", package: "WebGraphics")],
            exclude: ["Base.lproj"],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))],
            plugins: ["IntentDefinitions"]
        ),
        // The symbols the AssetSymbols plugin writes for Tests/AssetSymbolsTests/Media.xcassets, with
        // the framework extensions its `AssetSymbolExtensions` file asks for.
        .testTarget(
            name: "AssetSymbolsTests",
            dependencies: ["SwiftUI", .product(name: "WebFoundation", package: "WebGraphics")],
            exclude: ["Media.xcassets", "AssetSymbolExtensions"],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))],
            plugins: ["AssetSymbols"]
        ),
        // The small frameworks against known answers (FIPS 180, RFC 1321, RFC 4231 vectors).
        .testTarget(
            name: "FrameworkTests",
            dependencies: ["CryptoKit", "CoreTransferable", "NaturalLanguage", "FoundationModels", "LinkPresentation", "WeatherKit", "CoreHaptics", .product(name: "WebCoreImage", package: "WebGraphics"), "WidgetKit", "EventKit", "Contacts", "AudioToolbox", .product(name: "WebGraphics", package: "WebGraphics"), .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "WebFoundationFormats", package: "WebGraphics"), .product(name: "WebDecimalFormats", package: "WebGraphics")],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))],
            linkerSettings: wasmTestStack
        ),
        .testTarget(
            name: "LayoutFidelityTests",
            dependencies: ["SwiftUI", "SwiftUIWebHeadless", "SwiftUIWebTestSupport", "FixtureKit", "SwiftUIWebFixtures"],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))]
        ),
        // Tier C: the native painter against Apple's goldens (macOS only; empty elsewhere).
        .testTarget(
            name: "NativeFidelityTests",
            dependencies: ["SwiftUI", "SwiftUIWebNative", "SwiftUIWebHeadless", "FixtureKit", "SwiftUIWebFixtures"],
            // On macOS too: Testing's AppKit overlay imports Apple's CoreTransferable, and the
            // package's module of that name (built for SwiftUIWebCore) is found in its place.
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"])]
        ),
        .testTarget(
            name: "BrowserTests",
            dependencies: ["SwiftUI", "SwiftUIWebCanvas", "SwiftUIWebTestSupport"],
            swiftSettings: [.treatAllWarnings(as: .error), .unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi, .linux]))]
        ),
    ],
    swiftLanguageModes: [.v6]
)
