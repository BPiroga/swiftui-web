// ContactsUI on the web (Docs/support.json, "ContactsUI"): the system's contact picker and contact
// card as UIKit controllers built from UIKitWeb's views, with the delegate calls Apple's make. A
// page's contact store reaches no contacts (Sources/Contacts), so the picker lists none and only
// cancels, and a new contact's Done asks the store to save, which refuses: the card says so and
// stays open, as one for an app without access does. A card shows the contact it is given, and a
// tap on a number, address or link asks the delegate before opening it. Apple's framework
// re-exports Contacts and UIKit, so a file importing only it names `CNContact` and
// `UIViewController`.
@_exported import Contacts
@_exported import UIKit
#if os(WASI)
import WebCoreData   // NSPredicate, which Apple's Foundation declares
#endif

// MARK: - Contact picker

@MainActor public protocol CNContactPickerDelegate: AnyObject {
    /// The person closed the picker without choosing.
    func contactPickerDidCancel(_ picker: CNContactPickerViewController)
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact)
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty)
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact])
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperties: [CNContactProperty])
}

extension CNContactPickerDelegate {
    public func contactPickerDidCancel(_ picker: CNContactPickerViewController) {}
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {}
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {}
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {}
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperties: [CNContactProperty]) {}
}

/// Lists the person's contacts, sorted by name, in a navigation bar with a Cancel button. A tap
/// on a contact the enabling predicate allows reports it to the delegate and closes the picker.
/// A page's store reaches no contacts, so the list is empty and says so, and the only way out is
/// Cancel, which closes the picker and reports `contactPickerDidCancel`.
open class CNContactPickerViewController: UIViewController {
    open weak var delegate: (any CNContactPickerDelegate)?
    /// The keys of the properties a contact's card shows when the picker selects properties.
    open var displayedPropertyKeys: [Any]?
    /// Which contacts can be chosen; the rest are dimmed. `nil` enables every contact.
    open var predicateForEnablingContact: NSPredicate?
    /// Which contacts are returned when tapped; the rest open their card. `nil` returns every one.
    open var predicateForSelectionOfContact: NSPredicate?
    /// Which properties are returned when tapped.
    open var predicateForSelectionOfProperty: NSPredicate?
    let list: _ContactList
    /// The navigation bar over the list (Apple's picker is a plain view controller too).
    let navigation: UINavigationController

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        let list = _ContactList(style: .plain)
        self.list = list
        navigation = UINavigationController(rootViewController: list)
        super.init(nibName: nibName, bundle: bundle)
        list.picker = self
    }

    public required init?(coder: NSCoder) {
        let list = _ContactList(style: .plain)
        self.list = list
        navigation = UINavigationController(rootViewController: list)
        super.init(coder: coder)
        list.picker = self
    }

    public convenience init() { self.init(nibName: nil, bundle: nil) }

    open override func viewDidLoad() {
        super.viewDidLoad()
        addChild(navigation)
        view.addSubview(navigation.view)
        navigation.didMove(toParent: self)
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        navigation.view.frame = view.bounds
    }

    /// The contacts the list shows: what the store gives, which on a page is nothing.
    var contacts: [CNContact] {
        let request = CNContactFetchRequest(keysToFetch: [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey])
        request.sortOrder = .userDefault
        var found: [CNContact] = []
        try? CNContactStore().enumerateContacts(with: request) { contact, _ in found.append(contact) }
        return found
    }

    func _isEnabled(_ contact: CNContact) -> Bool { predicateForEnablingContact?.evaluate(with: contact) ?? true }

    func _select(_ contact: CNContact) {
        guard _isEnabled(contact) else { return }
        _close()
        delegate?.contactPicker(self, didSelect: contact)
    }

    func _cancel() {
        _close()
        delegate?.contactPickerDidCancel(self)
    }

    /// The picker closes itself before it reports, as Apple's does.
    private func _close() {
        if presentingViewController != nil { dismiss(animated: true) }
    }
}

/// The picker's table: one row per contact, or a line saying there are none.
final class _ContactList: UITableViewController {
    weak var picker: CNContactPickerViewController?
    let emptyLabel = UILabel()
    private var contacts: [CNContact] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Contacts"
        contacts = picker?.contacts ?? []
        emptyLabel.text = "No Contacts"
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.font = .preferredFont(forTextStyle: .title2)
        emptyLabel.isHidden = !contacts.isEmpty
        tableView.addSubview(emptyLabel)
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?.picker?._cancel()
        })
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let area = tableView.bounds.inset(by: tableView.safeAreaInsets)
        emptyLabel.frame = CGRect(x: area.minX + 20, y: area.minY + area.height / 3, width: max(0, area.width - 40), height: 32)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { contacts.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        guard indexPath.row < contacts.count else { return cell }
        let contact = contacts[indexPath.row]
        cell.textLabel?.text = _ContactText.name(contact)
        if let picker, !picker._isEnabled(contact) { cell.textLabel?.textColor = .tertiaryLabel }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard indexPath.row < contacts.count else { return }
        picker?._select(contacts[indexPath.row])
    }
}

// MARK: - Contact card

@MainActor public protocol CNContactViewControllerDelegate: AnyObject {
    /// Whether a tapped property does what it does by default (call, mail, open the page).
    func contactViewController(_ viewController: CNContactViewController, shouldPerformDefaultActionFor property: CNContactProperty) -> Bool
    /// Editing ended: the saved contact, or `nil` when the person cancelled.
    func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?)
}

extension CNContactViewControllerDelegate {
    public func contactViewController(_ viewController: CNContactViewController, shouldPerformDefaultActionFor property: CNContactProperty) -> Bool { true }
    public func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {}
}

/// A contact's card: the name, company and message over one row per phone number, email
/// address, link, postal address, relation, birthday and note (only the displayed keys, when set).
/// A tap on a row asks the delegate, then calls, mails or opens it with the host. A new contact's
/// card is a form (first and last name, company, phone and email) with Cancel and Done: Done saves
/// to the contact store when there is one, which on a page refuses, so an alert says so and the
/// form stays; with no store it hands the contact to the delegate unsaved. A card for a stored
/// contact that allows editing has Edit, which turns it into the same form, saved the same way,
/// with Cancel back to the card.
open class CNContactViewController: UIViewController {
    public let contact: CNContact
    open weak var delegate: (any CNContactViewControllerDelegate)?
    open var contactStore: CNContactStore?
    open var displayedPropertyKeys: [Any]? { didSet { if isViewLoaded { _reload() } } }
    open var parentGroup: CNGroup?
    open var parentContainer: CNContainer?
    /// The name shown when the contact has none.
    open var alternateName: String? { didSet { if isViewLoaded { _reload() } } }
    /// A line shown under the name.
    open var message: String? { didSet { if isViewLoaded { _reload() } } }
    open var allowsEditing = true { didSet { if isViewLoaded { _installEditButton() } } }
    open var allowsActions = true
    open var shouldShowLinkedContacts = false
    let isNew: Bool
    let isUnknown: Bool
    private(set) var highlighted: (key: String, identifier: String?)?
    /// Whether a stored contact's card is showing its edit form.
    private(set) var isEditingCard = false
    /// The contact as last saved from the edit form, which the card shows from then on.
    private(set) var edited: CNContact?

    let nameLabel = UILabel(), organizationLabel = UILabel(), messageLabel = UILabel()
    let rows = _ContactRows(style: .insetGrouped)
    let form = _ContactForm()

    /// The keys a contact needs fetched before a card can show it.
    public class func descriptorForRequiredKeys() -> any CNKeyDescriptor { CNContactVCardSerialization.descriptorForRequiredKeys() }

    /// A card for a contact from the store.
    public convenience init(for contact: CNContact) {
        self.init(contact: contact, isNew: false, isUnknown: false)
    }

    /// A form for a new contact, filled from `contact` when one is given.
    public convenience init(forNewContact contact: CNContact?) {
        self.init(contact: contact ?? CNContact(), isNew: true, isUnknown: false)
    }

    /// A card for a contact the store does not hold, such as one read from a vCard.
    public convenience init(forUnknownContact contact: CNContact) {
        self.init(contact: contact, isNew: false, isUnknown: true)
        allowsEditing = false
    }

    init(contact: CNContact, isNew: Bool, isUnknown: Bool) {
        self.contact = contact
        self.isNew = isNew
        self.isUnknown = isUnknown
        super.init(nibName: nil, bundle: nil)
        rows.card = self
        form.card = self
    }

    public required init?(coder: NSCoder) {
        contact = CNContact()
        isNew = false
        isUnknown = false
        super.init(coder: coder)
        rows.card = self
        form.card = self
    }

    /// Marks one property, by its key and labeled value's identifier, as the one to look at.
    open func highlightProperty(withKey key: String, identifier: String?) {
        highlighted = (key, identifier)
        if isViewLoaded { rows.tableView.reloadData() }
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        if isNew {
            title = "New Contact"
            addChild(form)
            view.addSubview(form.view)
            form.didMove(toParent: self)
            form.load(contact)
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
                self?._cancel()
            })
            navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                self?._save()
            })
            return
        }
        nameLabel.font = .boldSystemFont(ofSize: 28)
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 0
        for label in [organizationLabel, messageLabel] {
            label.textAlignment = .center
            label.numberOfLines = 0
            label.textColor = .secondaryLabel
        }
        for subview in [nameLabel, organizationLabel, messageLabel] { view.addSubview(subview) }
        addChild(rows)
        view.addSubview(rows.view)
        rows.didMove(toParent: self)
        _installEditButton()
        _reload()
    }

    func _installEditButton() {
        guard !isNew, !isEditingCard else { return }
        navigationItem.rightBarButtonItem = allowsEditing
            ? UIBarButtonItem(systemItem: .edit, primaryAction: UIAction { [weak self] _ in self?._beginEditing() })
            : nil
    }

    /// Edit: the card becomes a form filled from the contact, with Cancel and Done.
    func _beginEditing() {
        guard !isNew, allowsEditing, !isEditingCard else { return }
        isEditingCard = true
        if form.parent == nil {
            addChild(form)
            view.addSubview(form.view)
            form.didMove(toParent: self)
        }
        form.view.isHidden = false
        form.load(edited ?? contact)
        let card: [UIView] = [nameLabel, organizationLabel, messageLabel, rows.view]
        for subview in card { subview.isHidden = true }
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?._endEditing(saved: nil)
        })
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?._save()
        })
        view.setNeedsLayout()
    }

    /// Back to the card, showing what was saved, if anything.
    func _endEditing(saved: CNContact?) {
        guard isEditingCard else { return }
        isEditingCard = false
        if let saved { edited = saved }
        form.view.isHidden = true
        nameLabel.isHidden = false
        rows.view.isHidden = false
        navigationItem.leftBarButtonItem = nil
        _installEditButton()
        _reload()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let area = view.bounds.inset(by: view.safeAreaInsets)
        if isNew || isEditingCard {
            form.view.frame = area
            return
        }
        var y = area.minY + 16
        for label in [nameLabel, organizationLabel, messageLabel] where !label.isHidden {
            let height = label.sizeThatFits(CGSize(width: area.width - 40, height: .greatestFiniteMagnitude)).height
            label.frame = CGRect(x: area.minX + 20, y: y, width: max(0, area.width - 40), height: height)
            y += height + 4
        }
        rows.view.frame = CGRect(x: area.minX, y: y + 8, width: area.width, height: max(0, area.maxY - y - 8))
    }

    func _reload() {
        let contact = edited ?? self.contact
        let name = _ContactText.name(contact)
        nameLabel.text = name.isEmpty ? (alternateName ?? "No Name") : name
        let company = [contact.jobTitle, contact.departmentName, contact.organizationName].filter { !$0.isEmpty }.joined(separator: ", ")
        organizationLabel.text = company
        organizationLabel.isHidden = company.isEmpty || contact.contactType == .organization && name == contact.organizationName
        messageLabel.text = message
        messageLabel.isHidden = message?.isEmpty ?? true
        rows.items = _ContactItem.items(of: contact, keys: displayedPropertyKeys?.compactMap { $0 as? String })
        if rows.isViewLoaded { rows.tableView.reloadData() }
        view.setNeedsLayout()
    }

    func _isHighlighted(_ item: _ContactItem) -> Bool {
        guard let highlighted, highlighted.key == item.key else { return false }
        return highlighted.identifier == nil || highlighted.identifier == item.identifier
    }

    /// A tap on a row: the delegate decides, then the host opens the row's link, if it has one.
    func _tap(_ item: _ContactItem) {
        let property = CNContactProperty(contact: edited ?? contact, key: item.key, value: item.value, identifier: item.identifier, label: item.label)
        let proceed = delegate?.contactViewController(self, shouldPerformDefaultActionFor: property) ?? true
        guard proceed, allowsActions, let url = item.url else { return }
        UIApplication.shared.open(url)
    }

    func _cancel() {
        delegate?.contactViewController(self, didCompleteWith: nil)
    }

    func _save() {
        let draft = ((edited ?? contact).mutableCopy() as? CNMutableContact) ?? CNMutableContact()
        form.write(into: draft)
        guard let store = contactStore else {
            delegate?.contactViewController(self, didCompleteWith: draft)
            _endEditing(saved: draft)
            return
        }
        let request = CNSaveRequest()
        if isNew { request.add(draft, toContainerWithIdentifier: parentContainer?.identifier) } else { request.update(draft) }
        do {
            try store.execute(request)
            delegate?.contactViewController(self, didCompleteWith: draft)
            _endEditing(saved: draft)
        } catch {
            let alert = UIAlertController(title: "Can't Save Contact", message: "This page can't reach your contacts.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel))
            present(alert, animated: true)
        }
    }
}

/// One row of a contact's card: a labeled value under the key it came from.
struct _ContactItem {
    let key: String
    let label: String?
    let identifier: String?
    let value: Any?
    let text: String
    let url: URL?

    var caption: String {
        if let label { return CNLabeledValue<NSString>.localizedString(forLabel: label) }
        return CNContact.localizedString(forKey: key)
    }

    /// The rows a card shows, in Apple's order, for the displayed keys or every key.
    static func items(of contact: CNContact, keys: [String]?) -> [_ContactItem] {
        func shown(_ key: String) -> Bool { keys.map { $0.contains(key) } ?? true }
        var items: [_ContactItem] = []
        if shown(CNContactPhoneNumbersKey) {
            for number in contact.phoneNumbers {
                let digits = number.value.stringValue.filter { $0.isNumber || $0 == "+" }
                items.append(_ContactItem(key: CNContactPhoneNumbersKey, label: number.label, identifier: number.identifier, value: number.value,
                                          text: number.value.stringValue, url: digits.isEmpty ? nil : URL(string: "tel:" + digits)))
            }
        }
        if shown(CNContactEmailAddressesKey) {
            for email in contact.emailAddresses {
                let address = email.value as String
                items.append(_ContactItem(key: CNContactEmailAddressesKey, label: email.label, identifier: email.identifier, value: email.value,
                                          text: address, url: URL(string: "mailto:" + address)))
            }
        }
        if shown(CNContactUrlAddressesKey) {
            for link in contact.urlAddresses {
                let address = link.value as String
                items.append(_ContactItem(key: CNContactUrlAddressesKey, label: link.label, identifier: link.identifier, value: link.value,
                                          text: address, url: URL(string: address)))
            }
        }
        if shown(CNContactPostalAddressesKey) {
            for address in contact.postalAddresses {
                items.append(_ContactItem(key: CNContactPostalAddressesKey, label: address.label, identifier: address.identifier, value: address.value,
                                          text: CNPostalAddressFormatter.string(from: address.value, style: .mailingAddress), url: nil))
            }
        }
        if shown(CNContactRelationsKey) {
            for relation in contact.contactRelations {
                items.append(_ContactItem(key: CNContactRelationsKey, label: relation.label, identifier: relation.identifier, value: relation.value,
                                          text: relation.value.name, url: nil))
            }
        }
        if shown(CNContactBirthdayKey), let birthday = contact.birthday {
            items.append(_ContactItem(key: CNContactBirthdayKey, label: nil, identifier: nil, value: birthday,
                                      text: _ContactText.day(birthday), url: nil))
        }
        if shown(CNContactNoteKey), !contact.note.isEmpty {
            items.append(_ContactItem(key: CNContactNoteKey, label: nil, identifier: nil, value: contact.note, text: contact.note, url: nil))
        }
        return items
    }
}

/// The card's table: one row per property, the label over its value.
final class _ContactRows: UITableViewController {
    weak var card: CNContactViewController?
    var items: [_ContactItem] = []

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        guard indexPath.row < items.count else { return cell }
        let item = items[indexPath.row]
        cell.textLabel?.text = item.caption
        cell.textLabel?.font = .preferredFont(forTextStyle: .footnote)
        cell.detailTextLabel?.text = item.text
        cell.detailTextLabel?.numberOfLines = 0
        cell.detailTextLabel?.font = .preferredFont(forTextStyle: .body)
        if item.url != nil { cell.detailTextLabel?.textColor = .tintColor }
        if card?._isHighlighted(item) ?? false { cell.detailTextLabel?.font = .boldSystemFont(ofSize: 17) }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard indexPath.row < items.count else { return }
        card?._tap(items[indexPath.row])
    }
}

/// A new contact's form: first name, last name, company, phone and email.
final class _ContactForm: UIViewController {
    weak var card: CNContactViewController?
    let givenField = UITextField(), familyField = UITextField(), companyField = UITextField()
    let phoneField = UITextField(), emailField = UITextField()

    override func viewDidLoad() {
        super.viewDidLoad()
        givenField.placeholder = "First name"
        familyField.placeholder = "Last name"
        companyField.placeholder = "Company"
        phoneField.placeholder = "Phone"
        phoneField.keyboardType = .phonePad
        emailField.placeholder = "Email"
        emailField.keyboardType = .emailAddress
        let stack = UIStackView(arrangedSubviews: [givenField, familyField, companyField, phoneField, emailField])
        stack.axis = .vertical
        stack.spacing = 12
        stack.tag = 1
        view.addSubview(stack)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let stack = view.viewWithTag(1) else { return }
        let area = view.bounds.insetBy(dx: 16, dy: 16)
        let fitted = stack.systemLayoutSizeFitting(CGSize(width: area.width, height: 0),
                                                   withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        stack.frame = CGRect(x: area.minX, y: area.minY, width: area.width, height: min(fitted.height, area.height))
    }

    func load(_ contact: CNContact) {
        givenField.text = contact.givenName
        familyField.text = contact.familyName
        companyField.text = contact.organizationName
        phoneField.text = contact.phoneNumbers.first?.value.stringValue
        emailField.text = contact.emailAddresses.first.map { $0.value as String }
    }

    /// Writes the fields into the contact: the names and company as they are, and the phone and
    /// email over the first of each, keeping its label, or as a new mobile number or home address.
    func write(into contact: CNMutableContact) {
        contact.givenName = givenField.text ?? ""
        contact.familyName = familyField.text ?? ""
        contact.organizationName = companyField.text ?? ""
        let phone = phoneField.text ?? ""
        var numbers = contact.phoneNumbers
        if phone.isEmpty {
            if !numbers.isEmpty { numbers.removeFirst() }
        } else if let first = numbers.first {
            numbers[0] = first.settingValue(CNPhoneNumber(stringValue: phone))
        } else {
            numbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: phone))]
        }
        contact.phoneNumbers = numbers
        let email = emailField.text ?? ""
        var emails = contact.emailAddresses
        if email.isEmpty {
            if !emails.isEmpty { emails.removeFirst() }
        } else if let first = emails.first {
            emails[0] = first.settingValue(email as NSString)
        } else {
            emails = [CNLabeledValue(label: CNLabelHome, value: email as NSString)]
        }
        contact.emailAddresses = emails
    }
}

/// How the controllers write a contact's name and a birthday.
enum _ContactText {
    static func name(_ contact: CNContact) -> String {
        if let full = CNContactFormatter.string(from: contact, style: .fullName), !full.isEmpty { return full }
        return contact.organizationName
    }

    static func day(_ components: DateComponents) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        var parts = components
        if parts.year == nil {
            // A birthday without a year: month and day only.
            formatter.setLocalizedDateFormatFromTemplate("MMMMd")
            parts.year = 2000
        }
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: parts) else { return "" }
        return formatter.string(from: date)
    }
}
