// uk-table / uk-collection (Containers/UITableView.swift, UICollectionView.swift): a finger down
// on a row or item highlights it, asking the delegate first and telling it after; lifting the
// finger (or moving it away) takes the highlight off before the selection; a row the delegate
// keeps from highlighting is not selected by touch. Also the pasteboard's change notification
// and a swipe action's image (Containers/SwipeActions.swift, App/UIPasteboard.swift).
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class Rows: UITableViewController {
    var log: [String] = []
    var blocked: Set<Int> = []

    init() { super.init(style: .plain) }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.classForCoder(), forCellReuseIdentifier: "row")
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        cell.textLabel?.text = "Row \(indexPath.row)"
        return cell
    }
    override func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
        log.append("should \(indexPath.row)")
        return !blocked.contains(indexPath.row)
    }
    override func tableView(_ tableView: UITableView, didHighlightRowAt indexPath: IndexPath) { log.append("highlight \(indexPath.row)") }
    override func tableView(_ tableView: UITableView, didUnhighlightRowAt indexPath: IndexPath) { log.append("unhighlight \(indexPath.row)") }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { log.append("select \(indexPath.row)") }
}

@Suite @MainActor struct HighlightTests {
    private func host(_ controller: UIViewController) -> UIKitScene {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 480))
        return scene
    }

    private func centre(_ view: UIView) -> CGPoint { view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil) }

    @Test func rowsHighlightWhileTheFingerIsDown() {
        let list = Rows()
        let scene = host(list)
        let cell = list.tableView.cellForRow(at: IndexPath(row: 1, section: 0))!
        let point = centre(cell)
        scene.pointerDown(at: point, type: .touch, time: 0)
        #expect(cell.isHighlighted)
        #expect(list.log == ["should 1", "highlight 1"])
        scene.pointerUp(at: point, time: 0.05)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!cell.isHighlighted)
        #expect(list.log.contains("unhighlight 1") && list.log.last == "select 1")
        #expect(list.tableView.indexPathForSelectedRow == IndexPath(row: 1, section: 0))

        // A row the delegate keeps from highlighting neither highlights nor selects by touch.
        list.blocked = [2]
        list.log = []
        let blocked = list.tableView.cellForRow(at: IndexPath(row: 2, section: 0))!
        scene.pointerDown(at: centre(blocked), type: .touch, time: 1)
        #expect(!blocked.isHighlighted)
        scene.pointerUp(at: centre(blocked), time: 1.05)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!list.log.contains("select 2") && !list.log.contains("highlight 2"))
        #expect(list.tableView.indexPathForSelectedRow == IndexPath(row: 1, section: 0))

        // Moving the finger away takes the highlight off.
        list.log = []
        let first = list.tableView.cellForRow(at: IndexPath(row: 0, section: 0))!
        let start = centre(first)
        scene.pointerDown(at: start, type: .touch, time: 2)
        #expect(first.isHighlighted)
        scene.pointerMoved(to: CGPoint(x: start.x, y: start.y + 40), time: 2.05)
        #expect(!first.isHighlighted && list.log.contains("unhighlight 0"))
        scene.pointerUp(at: CGPoint(x: start.x, y: start.y + 40), time: 2.1)
        _ = scene.advanceFrame(elapsed: 0.5)
    }

    final class Items: NSObject, UICollectionViewDataSource, UICollectionViewDelegate {
        var log: [String] = []
        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 4 }
        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
        }
        func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool { indexPath.item != 3 }
        func collectionView(_ collectionView: UICollectionView, didHighlightItemAt indexPath: IndexPath) { log.append("highlight \(indexPath.item)") }
        func collectionView(_ collectionView: UICollectionView, didUnhighlightItemAt indexPath: IndexPath) { log.append("unhighlight \(indexPath.item)") }
        func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { log.append("select \(indexPath.item)") }
    }

    @Test func itemsHighlightWhileTheFingerIsDown() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 60, height: 60)
        let collection = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), collectionViewLayout: layout)
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        let items = Items()
        collection.dataSource = items
        collection.delegate = items
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.addSubview(collection)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))

        let cell = try! #require(collection.cellForItem(at: IndexPath(item: 1, section: 0)))
        scene.pointerDown(at: centre(cell), type: .touch, time: 0)
        #expect(cell.isHighlighted && items.log == ["highlight 1"])
        scene.pointerUp(at: centre(cell), time: 0.05)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!cell.isHighlighted && items.log == ["highlight 1", "unhighlight 1", "select 1"])

        let kept = try! #require(collection.cellForItem(at: IndexPath(item: 3, section: 0)))
        scene.pointerDown(at: centre(kept), type: .touch, time: 1)
        #expect(!kept.isHighlighted)
        scene.pointerUp(at: centre(kept), time: 1.05)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!items.log.contains("select 3"))
    }

    @Test func pasteboardChangesPostANotification() {
        let board = UIPasteboard(name: UIPasteboard.Name("highlight-tests"), create: true)!
        let log = Changes()
        let observer = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: board, queue: nil) { note in
            let added = note.userInfo?[UIPasteboard.changedTypesAddedUserInfoKey] as? [String] ?? []
            let removed = note.userInfo?[UIPasteboard.changedTypesRemovedUserInfoKey] as? [String] ?? []
            MainActor.assumeIsolated { log.added.append(added); log.removed.append(removed) }
        }
        board.string = "Hello"
        board.url = URL(string: "https://example.com")!
        NotificationCenter.default.removeObserver(observer)
        #expect(log.added == [["public.utf8-plain-text"], ["public.url"]])
        #expect(log.removed == [[], ["public.utf8-plain-text"]])
    }

    @MainActor final class Changes {
        var added: [[String]] = []
        var removed: [[String]] = []
    }

    @Test func swipeActionsWidenForTheirImage() {
        let action = UIContextualAction(style: .normal, title: nil) { _, _, done in done(true) }
        action.image = UIImage(systemName: "star")
        let button = SwipeActionButton(action: action)
        #expect(button.preferredWidth == SwipeActionButton.minimumWidth)
        #expect(SwipeActionButton.imageSize(action.image!).width > 0)
    }
}
