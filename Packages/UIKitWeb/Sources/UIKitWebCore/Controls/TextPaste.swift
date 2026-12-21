// Paste delegation for text views (UITextPasteDelegate): before a paste lands, the view hands each
// pasteboard item to its `pasteDelegate`, which turns the item into text, takes it itself (an
// editor that attaches pasted images, as IceCubes' composer does) or lets the default stand. The
// items' strings are then combined, and pasted over the selection. Every delegate method is
// optional, as UIKit's are: a delegate implements the ones it needs and the rest do UIKit's own
// thing. An item may answer later (after loading its provider); the paste lands once every item
// has answered.
import WebFoundation   // Foundation everywhere, and the NSItemProvider stand-in where ObjectiveC is absent

/// A view that pastes text through a paste delegate.
@preconcurrency @MainActor
public protocol UITextPasteConfigurationSupporting: AnyObject {
    /// The delegate that shapes pasted items.
    var pasteDelegate: (any UITextPasteDelegate)? { get set }
}

/// One pasted item, handed to the paste delegate, which sets its result once.
@preconcurrency @MainActor
public protocol UITextPasteItem: AnyObject {
    /// The item, as copied.
    var itemProvider: NSItemProvider { get }
    /// The object the copying app attached in-process (nil here: the pasteboard holds values).
    var localObject: Any? { get }
    /// The attributes a string result takes (the view's typing attributes).
    var defaultAttributes: [NSAttributedString.Key: Any] { get }
    /// Pastes `string`, in the default attributes.
    func setStringResult(_ string: String)
    /// Pastes `string` as it is styled.
    func setAttributedStringResult(_ string: NSAttributedString)
    /// Pastes the attachment (its character).
    func setResult(attachment: NSTextAttachment)
    /// Pastes nothing for this item.
    func setNoResult()
    /// Pastes what the view would have: the item's text, or nothing.
    func setDefaultResult()
}

/// The methods a paste delegate implements, each optional.
@preconcurrency @MainActor
public protocol UITextPasteDelegate: AnyObject {
    /// Turns one item into its result; the default pastes the item's text.
    func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                          transform item: any UITextPasteItem)
    /// Joins the items' results into what is pasted; the default puts them one after another.
    func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                          combineItemAttributedStrings itemStrings: [NSAttributedString],
                                          for textRange: UITextRange) -> NSAttributedString
    /// Pastes `attributedString` over `textRange` and returns the range it took; the default
    /// replaces the range in the view.
    func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                          performPasteOf attributedString: NSAttributedString,
                                          to textRange: UITextRange) -> UITextRange
    /// Whether the paste animates (the browser shows it at once either way).
    func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                          shouldAnimatePasteOf attributedString: NSAttributedString,
                                          to textRange: UITextRange) -> Bool
}

extension UITextPasteDelegate {
    public func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                                 transform item: any UITextPasteItem) {
        item.setDefaultResult()
    }

    public func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                                 combineItemAttributedStrings itemStrings: [NSAttributedString],
                                                 for textRange: UITextRange) -> NSAttributedString {
        let combined = NSMutableAttributedString(string: "")
        for string in itemStrings { combined.append(string) }
        return combined
    }

    public func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                                 performPasteOf attributedString: NSAttributedString,
                                                 to textRange: UITextRange) -> UITextRange {
        (textPasteConfigurationSupporting as? any _UITextPasteTarget)?._pasteDefault(attributedString, over: textRange) ?? textRange
    }

    public func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                                 shouldAnimatePasteOf attributedString: NSAttributedString,
                                                 to textRange: UITextRange) -> Bool {
        true
    }
}

/// A view whose default paste the delegate's default `performPasteOf` runs.
@MainActor
protocol _UITextPasteTarget: UITextPasteConfigurationSupporting {
    /// Replaces `range` with `string`, returning the range the pasted text took.
    func _pasteDefault(_ string: NSAttributedString, over range: UITextRange) -> UITextRange
    /// A paste waiting on items that answer later.
    var _pendingPaste: _UITextPaste? { get set }
}

/// A pasteboard item on its way through the delegate.
@MainActor
final class _UITextPasteItem: UITextPasteItem {
    let itemProvider: NSItemProvider
    let localObject: Any? = nil
    let defaultAttributes: [NSAttributedString.Key: Any]
    /// The item's text, for the default result.
    private let text: String?
    /// The result, once set (nil inside: no result).
    private(set) var result: NSAttributedString??
    private let answered: () -> Void

    init(itemProvider: NSItemProvider, text: String?, defaultAttributes: [NSAttributedString.Key: Any], answered: @escaping () -> Void) {
        self.itemProvider = itemProvider
        self.text = text
        self.defaultAttributes = defaultAttributes
        self.answered = answered
    }

    func setStringResult(_ string: String) { finish(NSAttributedString(string: string, attributes: defaultAttributes)) }
    func setAttributedStringResult(_ string: NSAttributedString) { finish(string) }
    func setResult(attachment: NSTextAttachment) { finish(NSAttributedString(attachment: attachment)) }
    func setNoResult() { finish(nil) }
    func setDefaultResult() {
        if let text { setStringResult(text) } else { setNoResult() }
    }

    /// Takes the first result set; later ones are ignored, as UIKit's are.
    private func finish(_ value: NSAttributedString?) {
        guard result == nil else { return }
        result = .some(value)
        answered()
    }
}

/// One paste through a delegate: the items, until each has its result.
@MainActor
final class _UITextPaste {
    private(set) var items: [_UITextPasteItem] = []
    private var landed = false

    /// Hands each of the pasteboard's items to `delegate`, then pastes over `range` once all
    /// have answered.
    static func run(on view: any _UITextPasteTarget, delegate: any UITextPasteDelegate, range: UITextRange,
                    attributes: [NSAttributedString.Key: Any]) {
        let paste = _UITextPaste()
        let entries = UIPasteboard.general._pasteEntries
        paste.items = entries.map { entry in
            _UITextPasteItem(itemProvider: entry.provider, text: entry.text, defaultAttributes: attributes) { [weak paste, weak view] in
                guard let view else { return }
                paste?.land(on: view, delegate: delegate, range: range)
            }
        }
        for item in paste.items { delegate.textPasteConfigurationSupporting(view, transform: item) }
        paste.land(on: view, delegate: delegate, range: range)
        // Items answering later keep the paste alive through their callbacks' owner, the view.
        if !paste.landed { view._pendingPaste = paste }
    }

    private func land(on view: any _UITextPasteTarget, delegate: any UITextPasteDelegate, range: UITextRange) {
        guard !landed, items.allSatisfy({ $0.result != nil }) else { return }
        landed = true
        if view._pendingPaste === self { view._pendingPaste = nil }
        let strings = items.compactMap { $0.result ?? nil }
        guard !strings.isEmpty else { return }
        let combined = delegate.textPasteConfigurationSupporting(view, combineItemAttributedStrings: strings, for: range)
        guard combined.length > 0 else { return }
        _ = delegate.textPasteConfigurationSupporting(view, shouldAnimatePasteOf: combined, to: range)
        _ = delegate.textPasteConfigurationSupporting(view, performPasteOf: combined, to: range)
    }
}

extension UIPasteboard {
    /// The items as providers, each with its text (the strings a plain paste would insert).
    var _pasteEntries: [(provider: NSItemProvider, text: String?)] {
        #if !canImport(Darwin)
        let providers = itemProviders
        return items.enumerated().map { index, item in
            let text = Self.typeListString.lazy.compactMap { item[$0] as? String }.first
            return (index < providers.count ? providers[index] : NSItemProvider(), text)
        }
        #else
        return items.map { item in
            let text = Self.typeListString.lazy.compactMap { item[$0] as? String }.first
            let provider = NSItemProvider()
            if let text { provider.registerObject(text as NSString, visibility: .all) }
            for (type, value) in item {
                guard let data = value as? Data else { continue }
                provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { completion in
                    completion(data, nil)
                    return nil
                }
            }
            return (provider, text)
        }
        #endif
    }
}

// MARK: The browser's paste

extension UIView {
    /// Whether the browser's paste into this view goes through UIKit: an editable text view with
    /// a paste delegate, which sees every item (a copied image too) before anything is inserted.
    /// Other fields keep the editor's own insertion.
    var _takesHostPaste: Bool {
        guard let view = self as? UITextView else { return false }
        return view.isEditable && view.pasteDelegate != nil
    }

    /// Puts the browser clipboard's items on the general pasteboard and pastes them through the
    /// view's delegate.
    func _hostPaste(_ items: [ExternalDragItem]) {
        guard _takesHostPaste else { return }
        let pasted = UIPasteboard._items(fromHost: items)
        guard !pasted.isEmpty else { return }
        UIPasteboard.general.setItems(pasted)
        paste(nil)
    }
}

extension UIPasteboard {
    /// The browser clipboard's items as pasteboard items: its text representations (and the
    /// first file, as a copied image comes with its markup) are one item, each further file
    /// another. MIME types become the type identifiers UIKit apps ask for.
    static func _items(fromHost items: [ExternalDragItem]) -> [[String: Any]] {
        var first: [String: Any] = [:]
        var more: [[String: Any]] = []
        var tookFile = false
        for item in items {
            let type = _typeIdentifier(forMIMEType: item.type)
            if let data = item.data {
                if tookFile { more.append([type: data]) } else { first[type] = data; tookFile = true }
            } else if let text = item.text {
                if type == "public.url" {
                    if let url = URL(string: text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text) { first[type] = url }
                } else {
                    first[type] = text
                }
            }
        }
        return (first.isEmpty ? [] : [first]) + more
    }

    /// The uniform type identifier for a MIME type the browser's clipboard carries (the MIME type
    /// itself when none is known).
    static func _typeIdentifier(forMIMEType mime: String) -> String {
        switch mime.lowercased() {
        case "text/plain": return "public.utf8-plain-text"
        case "text/html": return "public.html"
        case "text/uri-list": return "public.url"
        case "image/png": return "public.png"
        case "image/jpeg", "image/jpg": return "public.jpeg"
        case "image/gif": return "com.compuserve.gif"
        case "image/heic": return "public.heic"
        case "image/webp": return "org.webmproject.webp"
        case "image/tiff": return "public.tiff"
        case "video/mp4": return "public.mpeg-4"
        case "video/quicktime": return "com.apple.quicktime-movie"
        case "application/pdf": return "com.adobe.pdf"
        default: return mime
        }
    }
}
