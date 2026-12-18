import SwiftUI
import SwiftUIWebCanvas
import SwiftUIWebFixtures
import FixtureKit
import UIKitFixtureKit
import UIKitFixtures
#if os(WASI)
import JavaScriptKit
import JavaScriptEventLoop

/// The UIKit fixture instance a hosted fixture made, for its steps and probes.
@MainActor final class UIKitFixtureBox {
    var instance: UIKitFixtureInstance?
}

/// The UIKit fixture instance on show (its controller's view is the probes' root, or its window
/// for a fixture that captures the window: presented alerts live beside the root view).
var currentHostedInstance: UIKitFixtureInstance?
var currentHostedCapturesWindow = false
/// The fixture `currentHostedInstance` was made for: the probes are read only once the
/// instance on show is the mounted fixture's (a slow runner can still hold the previous one).
var currentHostedFixtureName: String?

/// A UIKit fixture's controller as a SwiftUI view (decision 0014: the gallery shows the UIKit
/// fixtures through a representable, at the fixture's size).
struct UIKitFixtureHost: UIViewControllerRepresentable {
    let fixture: UIKitFixture
    let box: UIKitFixtureBox

    func makeUIViewController(context: Context) -> UIViewController {
        UIKitProbes.reset()
        let instance = fixture.instantiate()
        box.instance = instance
        currentHostedInstance = instance
        currentHostedCapturesWindow = fixture.capturesWindow
        currentHostedFixtureName = fixture.name
        return instance.controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

/// A UIKit fixture as a gallery fixture: hosted, with its steps as steps.
@MainActor func hostedFixture(_ uikit: UIKitFixture) -> Fixture {
    let steps = uikit.stepNames.enumerated().map { index, name in
        FixtureStep<UIKitFixtureBox>(name) { box in box.instance?.steps[index].run() }
    }
    // The width class follows the fixture's width as the simulator harness's window does
    // (500 and up is regular: the iPad's split views, uikit/split/*).
    return Fixture(uikit.name, size: uikit.size, model: { UIKitFixtureBox() }, steps: steps) { box in
        UIKitFixtureHost(fixture: uikit, box: box)
            .environment(\.horizontalSizeClass, uikit.size.width >= 500 ? .regular : .compact)
    }.platform(.iOS).colorScheme(uikit.style == .dark ? .dark : .light)
}

/// The fixtures' `#Preview` blocks as gallery fixtures (`preview/<name>`): the generated index
/// registers them (the wasm build reads no conformance records), each shown at its fixed
/// layout or a card-sized default (sw-previews).
@MainActor func previewFixtures() -> [Fixture] {
    _PreviewRegistry.registered = GeneratedPreviews.all
    return _PreviewRegistry.all.map { preview in
        let slug = preview.displayName.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { result, c in
            if c != "-" || !result.hasSuffix("-") { result.append(c) }
        }
        return Fixture("preview/\(slug)", size: preview.fixedSize ?? CGSize(width: 360, height: 200)) { preview.makeView() }
    }
}

/// Every fixture the gallery shows: SwiftUI's, then UIKit's hosted, then the previews.
let allFixtures: [Fixture] = AllFixtures.all + AllUIKitFixtures.all.map(hostedFixture) + previewFixtures()
/// The names of the hosted UIKit fixtures, whose probes come from `UIKitProbes`.
let uikitFixtureNames = Set(AllUIKitFixtures.all.map(\.name))

/// Minimal percent-decoding (no Foundation on wasm).
func percentDecoded(_ s: String) -> String {
    var bytes: [UInt8] = []
    var iterator = Array(s.utf8).makeIterator()
    while let b = iterator.next() {
        if b == UInt8(ascii: "%"), let h = iterator.next(), let l = iterator.next(),
           let value = UInt8(String(decoding: [h, l], as: UTF8.self), radix: 16) {
            bytes.append(value)
        } else if b == UInt8(ascii: "+") {
            bytes.append(UInt8(ascii: " "))
        } else {
            bytes.append(b)
        }
    }
    return String(decoding: bytes, as: UTF8.self)
}

/// The value of `key` in a query string, if any.
func queryValue(_ key: String, in search: String) -> String? {
    let query = search.dropFirst().split(separator: "&").map { $0.split(separator: "=", maxSplits: 1).map(String.init) }
    return query.first { $0.first == key && $0.count == 2 }?.last.map(percentDecoded)
}

/// The fixture named by `?fixture=` in a query string, if any.
func requestedFixture(in search: String) -> String? { queryValue("fixture", in: search) }

/// Three panes: every fixture listed on the left (`#list`); the code that declares the selected
/// one in the middle (`#code`, from `FixtureSources` once the page has fetched them, highlighted by highlight.js
/// when the CDN is reachable); and its preview on the right (`#app`, sized to the fixture) with
/// its behaviour steps as buttons. Selecting a fixture updates the URL (`?fixture=<name>`) without
/// reloading, so links stay shareable and the Tier B job (`Playwright/tier-b.mjs`) can still open
/// one fixture per navigation.
@MainActor
final class Gallery {
    private let document = JSObject.global.document.object!
    private let list: JSObject
    private let filter: JSObject
    private let title: JSObject
    private let steps: JSObject
    private let app: JSObject
    private let code: JSObject
    private let gutter: JSObject
    private let band: JSObject
    private let codePane: JSObject
    private let codeFile: JSObject
    private let modes: JSObject
    private var host: CanvasHost?
    private var instance: FixtureInstance?
    private var source: FixtureSource?
    private var shownName: String?
    private var wholeFile = false
    private var closures: [JSClosure] = []
    private let lineHeight = 18.0   // matches `--line` in index.html

    init() {
        list = document.getElementById!("list").object!
        filter = document.getElementById!("filter").object!
        title = document.getElementById!("title").object!
        steps = document.getElementById!("steps").object!
        app = document.getElementById!("app").object!
        code = document.getElementById!("code").object!
        gutter = document.getElementById!("gutter").object!
        band = document.getElementById!("band").object!
        codePane = document.getElementById!("codepane").object!
        codeFile = document.getElementById!("codefile").object!
        modes = document.getElementById!("modes").object!
        renderList()
        // Clicks on list links select in place; the browser's back/forward buttons follow along.
        on(list, "click") { [weak self] event in
            guard let anchor = event.target.object?.closest?("a[data-fixture]").object,
                  let name = anchor.dataset.object?.fixture.string else { return }
            _ = event.preventDefault!()
            let encoded = JSObject.global.encodeURIComponent!(name).string ?? name
            _ = JSObject.global.history.object!.pushState!(JSValue.null, "", "?fixture=\(encoded)")
            self?.select(name)
        }
        on(JSObject.global, "popstate") { [weak self] _ in
            self?.select(requestedFixture(in: JSObject.global.location.object!.search.string ?? ""))
        }
        on(filter, "input") { [weak self] _ in self?.applyFilter() }
        on(steps, "click") { [weak self] event in
            guard let button = event.target.object?.closest?("button[data-step]").object,
                  let index = button.dataset.object?.step.string.flatMap(Int.init) else { return }
            self?.runStep(index)
        }
        on(modes, "click") { [weak self] event in
            guard let self, let button = event.target.object?.closest?("button[data-mode]").object else { return }
            self.wholeFile = button.dataset.object?.mode.string == "file"
            self.renderCode()
        }
        // Behaviour steps: `window.__galleryStep(i)` mutates the model; the host repaints on its own.
        let step = JSClosure { [weak self] args in
            if let index = args.first?.number { MainActor.assumeIsolated { self?.runStep(Int(index)) } }
            return .undefined
        }
        closures.append(step)
        JSObject.global.__galleryStep = .object(step)
        // The code arrives apart from the module (assets/fixture-sources.txt, fetched by
        // index.html): `window.__fixtureSourcesLoaded()` fires when it lands, and it may already
        // have landed.
        let sources = JSClosure { [weak self] _ in
            MainActor.assumeIsolated { self?.loadSources() }
            return .undefined
        }
        closures.append(sources)
        JSObject.global.__fixtureSourcesLoaded = .object(sources)
        loadSources()
    }

    /// Reads the fetched fixture code once, then shows the selected fixture's.
    private func loadSources() {
        guard FixtureSources.all.isEmpty, let text = JSObject.global.__fixtureSources.string, !text.isEmpty else { return }
        FixtureSources.load(text)
        if let shownName {
            source = FixtureSources.source(for: shownName)
            renderCode()
        }
    }

    private func on(_ target: JSObject, _ event: String, _ handler: @escaping @MainActor (JSObject) -> Void) {
        let closure = JSClosure { args in
            MainActor.assumeIsolated { if let e = args.first?.object { handler(e) } }
            return .undefined
        }
        closures.append(closure)
        _ = target.addEventListener!(event, closure)
    }

    /// Fixtures grouped by their directory prefix (`layout/spacer` lands under "layout").
    private func renderList() {
        var html = ""
        var group = ""
        for fixture in allFixtures {
            let parts = fixture.name.split(separator: "/", maxSplits: 1).map(String.init)
            let prefix = parts.count > 1 ? parts[0] : ""
            if prefix != group || html.isEmpty {
                if !html.isEmpty { html += "</ul>" }
                html += "<h2>\(prefix.isEmpty ? "other" : prefix)</h2><ul>"
                group = prefix
            }
            let label = parts.count > 1 ? parts[1] : fixture.name
            let badge = fixture.stepNames.isEmpty ? "" : "<span class=\"badge\">\(fixture.stepNames.count)</span>"
            html += "<li><a href=\"?fixture=\(fixture.name)\" data-fixture=\"\(fixture.name)\">\(label)\(badge)</a></li>"
        }
        html += "</ul>"
        list.innerHTML = .string(html)
    }

    /// Sets the filter field and applies it.
    func filter(_ text: String) {
        filter.value = .string(text)
        applyFilter()
    }

    private func applyFilter() {
        let needle = (filter.value.string ?? "").lowercased()
        let items = list.querySelectorAll!("li").object!
        let count = Int(items.length.number ?? 0)
        for i in 0..<count {
            guard let item = items[i].object, let anchor = item.querySelector!("a").object else { continue }
            let name = anchor.dataset.object?.fixture.string ?? ""
            item.hidden = .boolean(!needle.isEmpty && !name.lowercased().contains(needle))
        }
    }

    /// Mounts `name` in the right pane, or the placeholder when `nil`/unknown.
    func select(_ name: String?) {
        let fixture = name.flatMap { n in allFixtures.first { $0.name == n } }
        highlight(fixture?.name)
        guard let fixture else {
            title.textContent = .string(name.map { "No fixture named \($0)" } ?? "Select a fixture")
            steps.innerHTML = .string("")
            app.style.object!.width = .string("0px")
            app.style.object!.height = .string("0px")
            document.title = .string("SwiftUIWeb gallery")
            instance = nil
            shownName = nil
            source = nil
            renderCode()
            host?.mount(AnyView(EmptyView()))
            return
        }
        let size = fixture.size
        title.textContent = .string("\(fixture.name)  ·  \(Int(size.width))×\(Int(size.height))")
        document.title = .string("\(fixture.name) · SwiftUIWeb gallery")
        app.style.object!.width = .string("\(size.width)px")
        app.style.object!.height = .string("\(size.height)px")
        JSObject.global.__galleryFrames = .undefined

        let instance = fixture.instantiate()
        self.instance = instance
        var buttons = ""
        for (i, step) in instance.steps.enumerated() {
            buttons += "<button type=\"button\" data-step=\"\(i)\">\(i + 1). \(step.name)</button>"
        }
        steps.innerHTML = .string(buttons)
        shownName = fixture.name
        source = FixtureSources.source(for: fixture.name)
        renderCode()

        // The host is created once `#app` has its first fixture size; later fixtures resize it.
        if host == nil {
            host = CanvasHost()
            // Fixture pages compare against goldens whose toolbar lives in the window chrome,
            // outside the capture; `?chrome=1` shows the runtime's bar (Playwright/toolbar-probe.mjs).
            host!.runtime.paintsWindowChrome = JSObject.global.location.search.string?.split(separator: "?").last?.split(separator: "&").contains("chrome=1") == true
        }
        // A fresh tree for every fixture: two fixtures of the same view types would otherwise
        // update the previous one's nodes in place (ios/nav/push-inline then push-noback), keeping
        // its state and, with identical probe frames, never publishing them again.
        host!.mount(AnyView(EmptyView()))
        hostedFixtureName = uikitFixtureNames.contains(fixture.name) ? fixture.name : nil
        host!.mount(AnyView(
            instance.view
                .frame(width: size.width, height: size.height)
                // An iPhone draws a black window behind a dark fixture; the page stays light.
                .background(fixture.platform == .iOS && fixture.colorScheme == .dark ? Color.black : Color.clear)
                .environment(\.colorScheme, fixture.colorScheme)
                .environment(\.platformProfile, fixture.platform == .iOS ? .iOS : .macOS)
                .coordinateSpace(name: fixtureRootSpace)
                .onPreferenceChange(ProbeKey.self) { [weak self] frames in
                    // Same probe path as the Apple harness; published for Playwright/tier-b.mjs.
                    // A hosted UIKit fixture has no SwiftUI probes: its frames come from
                    // `publishUIKitProbes`, and an empty set published here would race it.
                    guard let self, self.hostedFixtureName == nil else { return }
                    let object = JSObject.global.Object.function!.new()
                    for (id, frame) in frames {
                        let rect = JSObject.global.Object.function!.new()
                        rect.x = .number(frame.minX); rect.y = .number(frame.minY)
                        rect.width = .number(frame.width); rect.height = .number(frame.height)
                        object[dynamicMember: id] = .object(rect)
                    }
                    JSObject.global.__galleryFrames = .object(object)
                }))
        JSObject.global.__galleryStepCount = .number(Double(instance.steps.count))
        publishUIKitProbes()
        _ = JSObject.global.console.object!.log!("[gallery] mounted \(fixture.name)")
    }

    /// The hosted UIKit fixture on show, whose probe frames (`UIKitProbes`) are read after the
    /// next frames rather than published by a preference.
    private var hostedFixtureName: String?

    /// How many frames the host has painted (what `__swiftuiwebDebug.frameCount()` reports;
    /// read natively: calling that JS closure from Swift re-enters wasm and traps).
    private func frameCount() -> Int { host?.host.frameCount ?? 0 }

    /// Publishes the UIKit probe frames of the hosted fixture once UIKit has laid it out, and
    /// again after a step ran.
    func publishUIKitProbes() {
        guard let name = hostedFixtureName else { return }
        var attempts = 0
        // The probes are read only after a frame painted since the mount: the representable
        // lays the UIKit tree out during that frame (before it, every probe is at zero).
        let mountedAt = frameCount()
        var closure: JSClosure!
        closure = JSClosure { [weak self] _ in
            attempts += 1
            guard let self, self.hostedFixtureName == name else { return .undefined }
            if frameCount() <= mountedAt, attempts <= 200 {
                _ = JSObject.global.setTimeout!(closure, 50)
                return .undefined
            }
            // The representable makes the fixture's instance on a later frame: until then the
            // instance on show is the previous fixture's, whose probes must not be published.
            let view = currentHostedFixtureName == name ? currentHostedInstance?.controller.view : nil
            let root = view.map { currentHostedCapturesWindow ? ($0.window ?? $0) : $0 }
            let frames = root.map { UIKitProbes.frames(in: $0) } ?? [:]
            // A table's cells (and their probes) appear on its first layout, which a slow CI
            // runner reaches late: wait up to ten seconds before publishing an empty set.
            if !frames.isEmpty || attempts > 200 {
                let object = JSObject.global.Object.function!.new()
                for (id, frame) in frames {
                    let rect = JSObject.global.Object.function!.new()
                    rect.x = .number(frame.minX); rect.y = .number(frame.minY)
                    rect.width = .number(frame.width); rect.height = .number(frame.height)
                    object[dynamicMember: id] = .object(rect)
                }
                JSObject.global.__galleryFrames = .object(object)
                self.closures.removeAll { $0 === closure }
            } else {
                _ = JSObject.global.setTimeout!(closure, 50)
            }
            return .undefined
        }
        closures.append(closure)
        _ = JSObject.global.setTimeout!(closure, 50)
    }


    /// Fills the code pane: the fixture's declaration, or its whole file with the declaration
    /// marked and scrolled into view. Line numbers are the file's.
    private func renderCode() {
        guard let source else {
            code.innerHTML = .string("")
            gutter.innerHTML = .string("")
            codeFile.textContent = .string("")
            band.hidden = .boolean(true)
            return
        }
        let text = wholeFile ? FixtureSources.files[source.file] ?? "" : source.declaration
        let firstLine = wholeFile ? 1 : source.firstLine
        let lineCount = text.split(separator: "\n", omittingEmptySubsequences: false).count
        code.innerHTML = .string(highlighted(text))
        var numbers = ""
        for line in firstLine..<(firstLine + lineCount) {
            let marked = wholeFile && line >= source.firstLine && line <= source.lastLine
            numbers += "<span class=\"\(marked ? "mark" : "")\">\(line)</span>"
        }
        gutter.innerHTML = .string(numbers)
        codeFile.textContent = .string("\(source.file):\(source.firstLine)")
        let buttons = modes.querySelectorAll!("button[data-mode]").object!
        for i in 0..<Int(buttons.length.number ?? 0) {
            guard let button = buttons[i].object else { continue }
            let mode = button.dataset.object?.mode.string
            button.className = .string((mode == "file") == wholeFile ? "selected" : "")
        }
        if wholeFile {
            band.hidden = .boolean(false)
            band.style.object!.top = .string("\(Double(source.firstLine - 1) * lineHeight)px")
            band.style.object!.height = .string("\(Double(source.lastLine - source.firstLine + 1) * lineHeight)px")
            codePane.scrollTop = .number(max(0, Double(source.firstLine - 1) * lineHeight - 2 * lineHeight))
        } else {
            band.hidden = .boolean(true)
            codePane.scrollTop = .number(0)
        }
    }

    /// highlight.js output when the library loaded (see index.html), escaped plain text otherwise.
    private func highlighted(_ text: String) -> String {
        if let hljs = JSObject.global.hljs.object, !hljs.getLanguage!("swift").isUndefined {
            let options = JSObject.global.Object.function!.new()
            options.language = .string("swift")
            if let value = hljs.highlight!(text, options).object?.value.string { return value }
        }
        var escaped = ""
        for character in text {
            switch character {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            default: escaped.append(character)
            }
        }
        return escaped
    }

    private func runStep(_ index: Int) {
        guard let instance, index >= 0, index < instance.steps.count else { return }
        instance.steps[index].run()
        // A hosted UIKit fixture's probes are read again once UIKit has laid the step out.
        if hostedFixtureName != nil {
            JSObject.global.__galleryFrames = .undefined
            publishUIKitProbes()
        }
    }

    private func highlight(_ name: String?) {
        let anchors = list.querySelectorAll!("a[data-fixture]").object!
        let count = Int(anchors.length.number ?? 0)
        for i in 0..<count {
            guard let anchor = anchors[i].object else { continue }
            let selected = anchor.dataset.object?.fixture.string == name
            anchor.className = .string(selected ? "selected" : "")
            if selected {
                let options = JSObject.global.Object.function!.new()
                options.block = .string("nearest")
                _ = anchor.scrollIntoView?(options)
            }
        }
    }
}

JavaScriptEventLoop.installGlobalExecutor()
let gallery = Gallery()
let search = JSObject.global.location.object!.search.string ?? ""
// `?filter=<prefix>` narrows the list (a support row links to the fixtures that prove it) and,
// without a `?fixture=`, shows the first match.
if let prefix = queryValue("filter", in: search), !prefix.isEmpty {
    gallery.filter(prefix)
    gallery.select(requestedFixture(in: search) ?? allFixtures.first { $0.name.lowercased().contains(prefix.lowercased()) }?.name)
} else {
    gallery.select(requestedFixture(in: search))
}
#endif
