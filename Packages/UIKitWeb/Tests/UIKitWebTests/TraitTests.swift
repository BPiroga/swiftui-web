// uk-traits (Values/UITraitCollection.swift, UIView.propagateTraitChange): a view's
// overrideUserInterfaceStyle reaches its subtree's traitCollectionDidChange, the owning view
// controller and registered observers; the window's override and the host's scheme too; the
// size classes follow the host's size and fire the observers that watch them.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class Watcher: UIView {
    var changes: [UIUserInterfaceStyle] = []
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        changes.append(traitCollection.userInterfaceStyle)
    }
}

/// A non-final view that observes its own traits with a handler typed `Self`, as CriticalMaps'
/// rider annotation view does.
@MainActor private class SelfObserver: UIView {
    var styles: [UIUserInterfaceStyle] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.styles.append(self.traitCollection.userInterfaceStyle)
        }
    }
    required init?(coder: NSCoder) { nil }
}

@MainActor private final class Screen: UIViewController {
    var previous: [UIUserInterfaceStyle?] = []
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        previous.append(previousTraitCollection?.userInterfaceStyle)
    }
}

@Suite @MainActor struct TraitTests {
    @Test func overridesPropagateAndObserversFire() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.hostColorScheme = .light
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        #expect(UIScreen.main.traitCollection.horizontalSizeClass == .compact && UIScreen.main.traitCollection.verticalSizeClass == .regular)
        let screen = Screen()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = screen
        window.makeKeyAndVisible()
        let island = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let leaf = Watcher(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        leaf.backgroundColor = .systemBackground
        island.addSubview(leaf)
        screen.view.addSubview(island)
        scene.layout(in: CGSize(width: 320, height: 480))

        var seen: [(UIUserInterfaceStyle, UIUserInterfaceStyle?)] = []
        let registration = leaf.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { view, previous in
            seen.append((view.traitCollection.userInterfaceStyle, previous.userInterfaceStyle))
        }
        var sizeChanges = 0
        screen.registerForTraitChanges([UITraitVerticalSizeClass.self, UITraitHorizontalSizeClass.self]) { _, _ in sizeChanges += 1 }

        island.overrideUserInterfaceStyle = .dark
        #expect(leaf.traitCollection.userInterfaceStyle == .dark && leaf.changes == [.dark])
        #expect(seen.count == 1 && seen[0].0 == .dark && seen[0].1 == .light)
        #expect(leaf.layer.backgroundColor.flatMap { RGBA(cgColor: $0) } == UIColor.systemBackground.rgba(for: .dark))
        #expect(screen.previous.isEmpty)   // the controller's own view did not change
        island.traitOverrides.layoutDirection = .rightToLeft   // not a style change: the style observer stays quiet
        #expect(seen.count == 1 && leaf.changes.count == 2)
        leaf.unregisterForTraitChanges(registration)
        island.overrideUserInterfaceStyle = .unspecified
        #expect(leaf.traitCollection.userInterfaceStyle == .light && seen.count == 1 && leaf.changes.last == .light)

        // The window's override and the host's scheme reach the same callbacks.
        window.overrideUserInterfaceStyle = .dark
        #expect(leaf.changes.last == .dark && screen.previous.last == .light)
        window.overrideUserInterfaceStyle = .unspecified
        scene.hostColorScheme = .dark
        #expect(leaf.traitCollection.userInterfaceStyle == .dark && leaf.changes.last == .dark)
        scene.hostColorScheme = .light

        // A shorter host turns the vertical size class compact; the controller's observer hears it.
        scene.layout(in: CGSize(width: 320, height: 380))
        #expect(sizeChanges == 1 && screen.traitCollection.verticalSizeClass == .compact)
        scene.layout(in: CGSize(width: 800, height: 400))
        #expect(sizeChanges == 2 && screen.traitCollection.horizontalSizeClass == .regular && UIScreen.main.traitCollection.userInterfaceIdiom == .pad)
        scene.layout(in: CGSize(width: 320, height: 480))
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
    }

    @Test func aHandlerTypedSelfHearsTheChange() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        // The host's scheme is shared: a dark pixel fixture that ran before leaves it dark, and a
        // dark override would then change nothing for the handler to hear (issue #683).
        scene.hostColorScheme = .light
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let view = SelfObserver(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        root.view.addSubview(view)
        scene.layout(in: CGSize(width: 320, height: 480))
        view.overrideUserInterfaceStyle = .dark
        #expect(view.styles.last == .dark)
        view.overrideUserInterfaceStyle = .unspecified
        #expect(view.styles.last == .light)
    }

    @Test func theHostsContrastReachesViewsAndTheirObservers() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.hostIncreasesContrast = false
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        root.view.addSubview(view)
        scene.layout(in: CGSize(width: 320, height: 480))
        #expect(view.traitCollection.accessibilityContrast == .normal)
        var heard: [UIAccessibilityContrast] = []
        view.registerForTraitChanges([UITraitAccessibilityContrast.self]) { view, _ in
            heard.append(view.traitCollection.accessibilityContrast)
        }
        scene.hostIncreasesContrast = true
        #expect(UIAccessibility.isDarkerSystemColorsEnabled)
        #expect(view.traitCollection.accessibilityContrast == .high)
        #expect(view.traitCollection[UITraitAccessibilityContrast.self] == .high)
        #expect(heard == [.high])
        scene.hostIncreasesContrast = false
        #expect(heard == [.high, .normal])
        #expect(!UIAccessibility.isDarkerSystemColorsEnabled)
    }

    @Test func contrastAndLegibilityOverrideAndMerge() {
        var overrides = UITraitOverrides()
        overrides[UITraitLegibilityWeight.self] = .bold
        overrides.accessibilityContrast = .high
        #expect(overrides.contains(UITraitLegibilityWeight.self))
        var traits = UITraitCollection()
        #expect(traits.legibilityWeight == .regular && traits.accessibilityContrast == .normal)
        overrides.apply(to: &traits)
        #expect(traits.legibilityWeight == .bold && traits.accessibilityContrast == .high)
        let merged = UITraitCollection(traitsFrom: [UITraitCollection(legibilityWeight: .bold), UITraitCollection(accessibilityContrast: .high)])
        #expect(merged.legibilityWeight == .bold && merged.accessibilityContrast == .high)
        #expect(UITraitCollection(accessibilityContrast: .high).hasDifferentColorAppearance(comparedTo: UITraitCollection()))
        #expect(!UITraitCollection(legibilityWeight: .bold).hasDifferentColorAppearance(comparedTo: UITraitCollection(legibilityWeight: .regular)))
    }

    /// iOS 17's `UITraitCollection(mutations:)` holds only the traits it sets, so merging it
    /// changes those alone; `modifyingTraits` changes a copy, UIKit's traits by name and an
    /// app's own by type.
    @Test func mutationsSetOnlyTheirTraits() {
        let dark = UITraitCollection { traits in
            traits.userInterfaceStyle = .dark
            traits[MutationLevelTrait.self] = 3
        }
        #expect(dark.userInterfaceStyle == .dark && dark[MutationLevelTrait.self] == 3)
        #expect(dark.horizontalSizeClass == .unspecified && dark.preferredContentSizeCategory == .unspecified)

        var base = UITraitCollection()
        base.horizontalSizeClass = .compact
        let merged = UITraitCollection(traitsFrom: [base, dark])
        #expect(merged.horizontalSizeClass == .compact && merged.userInterfaceStyle == .dark && merged[MutationLevelTrait.self] == 3)

        let modified = base.modifyingTraits { traits in
            traits.verticalSizeClass = .compact
            traits.preferredContentSizeCategory = .accessibilityLarge
            traits[MutationLevelTrait.self] += 1
        }
        #expect(modified.verticalSizeClass == .compact && modified.preferredContentSizeCategory == .accessibilityLarge)
        #expect(modified.horizontalSizeClass == .compact && modified[MutationLevelTrait.self] == 1)
        #expect(base.verticalSizeClass == .regular && base[MutationLevelTrait.self] == 0)
        // Reading through the mutable traits gives the collection's values.
        _ = base.modifyingTraits { traits in
            #expect(traits.horizontalSizeClass == .compact && traits.layoutDirection == .leftToRight)
        }
    }

    /// A single-trait collection holds that trait alone, so merging it keeps the others; the
    /// display scale and idiom merge like the rest, and a trait no collection specifies stays
    /// unspecified.
    @Test func mergingKeepsWhatTheLaterCollectionsLeaveUnspecified() {
        var base = UITraitCollection()
        base.userInterfaceStyle = .dark
        base.horizontalSizeClass = .compact
        base.displayScale = 3
        let regular = UITraitCollection(verticalSizeClass: .regular)
        #expect(regular.userInterfaceStyle == .unspecified && regular.horizontalSizeClass == .unspecified && regular.displayScale == 0)
        let merged = UITraitCollection(traitsFrom: [base, regular])
        #expect(merged.userInterfaceStyle == .dark && merged.horizontalSizeClass == .compact)
        #expect(merged.displayScale == 3 && merged.verticalSizeClass == .regular)
        let mutated = UITraitCollection { $0.verticalSizeClass = .compact }
        let mergedMutation = UITraitCollection(traitsFrom: [base, mutated])
        #expect(mergedMutation.userInterfaceStyle == .dark && mergedMutation.displayScale == 3 && mergedMutation.verticalSizeClass == .compact)
        // A later specified value wins.
        #expect(UITraitCollection(traitsFrom: [base, UITraitCollection(displayScale: 2)]).displayScale == 2)
        // Nothing specified stays unspecified.
        let style = UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: .dark)])
        #expect(style.horizontalSizeClass == .unspecified && style.displayScale == 0)
    }

    /// An app's trait that declares `affectsColorAppearance` changes the colour appearance when
    /// its value changes; one that doesn't, doesn't.
    @Test func customTraitsThatAffectColorChangeTheAppearance() {
        let seven = UITraitCollection { $0[ColorLevelTrait.self] = 7 }
        let nine = UITraitCollection { $0[ColorLevelTrait.self] = 9 }
        #expect(seven.hasDifferentColorAppearance(comparedTo: nine))
        #expect(!seven.hasDifferentColorAppearance(comparedTo: UITraitCollection { $0[ColorLevelTrait.self] = 7 }))
        let plainOne = UITraitCollection { $0[MutationLevelTrait.self] = 1 }
        let plainTwo = UITraitCollection { $0[MutationLevelTrait.self] = 2 }
        #expect(!plainOne.hasDifferentColorAppearance(comparedTo: plainTwo))
        // Through overrides too.
        let view = UIView()
        let before = view.traitCollection
        view.traitOverrides[ColorLevelTrait.self] = 4
        #expect(view.traitCollection.hasDifferentColorAppearance(comparedTo: before))
    }

    /// The overrides take UIKit's traits by name through `UIMutableTraits` as well.
    @Test func overridesTakeTraitsByName() {
        let view = UIView()
        view.traitOverrides.layoutDirection = .rightToLeft
        view.traitOverrides.legibilityWeight = .bold
        #expect(view.traitOverrides.contains(UITraitLayoutDirection.self) && view.traitOverrides.contains(UITraitLegibilityWeight.self))
        #expect(view.traitCollection.layoutDirection == .rightToLeft && view.traitCollection.legibilityWeight == .bold)
        view.traitOverrides.remove(UITraitLayoutDirection.self)
        #expect(!view.traitOverrides.contains(UITraitLayoutDirection.self))
    }
}

private enum MutationLevelTrait: UITraitDefinition {
    static let defaultValue = 0
}

private enum ColorLevelTrait: UITraitDefinition {
    static let defaultValue = 0
    static let affectsColorAppearance = true
}
