// ContactsUI (Sources/ContactsUI): the contact picker lists the page's contacts (none) and
// cancels, a contact card shows the contact's rows and asks its delegate before a tap opens one,
// and a new contact's form writes its fields and keeps the card open when the page's store
// refuses to save. The shapes OldOS and similar apps use compile.
import Testing
@testable import ContactsUI

@Suite @MainActor struct ContactsUITests {
    @MainActor final class Recorder: NSObject, CNContactPickerDelegate, CNContactViewControllerDelegate {
        var cancels = 0
        var picked: [CNContact] = []
        var completions: [CNContact?] = []
        var asked: [CNContactProperty] = []
        var allow = false
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { cancels += 1 }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { picked.append(contact) }
        func contactViewController(_ viewController: CNContactViewController, shouldPerformDefaultActionFor property: CNContactProperty) -> Bool {
            asked.append(property)
            return allow
        }
        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) { completions.append(contact) }
    }

    private func ada() -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = "Ada"
        contact.familyName = "Lovelace"
        contact.organizationName = "Analytical Engines"
        contact.jobTitle = "Programmer"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+44 20 7946 0000"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: "ada@example.com" as NSString)]
        contact.urlAddresses = [CNLabeledValue(label: CNLabelURLAddressHomePage, value: "https://example.com" as NSString)]
        let address = CNMutablePostalAddress()
        address.street = "12 St James's Square"
        address.city = "London"
        contact.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: address)]
        contact.birthday = DateComponents(month: 12, day: 10)
        contact.note = "Notes on the engine"
        return contact
    }

    @Test func thePickerListsNoContactsAndCancels() {
        let recorder = Recorder()
        let picker = CNContactPickerViewController()
        picker.delegate = recorder
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.loadViewIfNeeded()
        #expect(picker.navigation.viewControllers.first === picker.list && picker.navigation.parent === picker)
        picker.list.loadViewIfNeeded()
        #expect(picker.list.title == "Contacts" && picker.list.navigationItem.rightBarButtonItem != nil)
        #expect(picker.list.tableView.numberOfRows(inSection: 0) == 0 && !picker.list.emptyLabel.isHidden)
        picker._cancel()
        #expect(recorder.cancels == 1 && recorder.picked.isEmpty)

        // A contact the enabling predicate turns away is not reported; one it allows is.
        let contact = ada()
        // Contacts' name predicate matches nothing on a page.
        picker.predicateForEnablingContact = CNContact.predicateForContacts(matchingName: "Ada")
        picker._select(contact)
        #expect(recorder.picked.isEmpty)
        picker.predicateForEnablingContact = nil
        picker._select(contact)
        #expect(recorder.picked.count == 1 && recorder.picked.first === contact)
    }

    @Test func theCardShowsTheContactAndAsksBeforeATap() {
        let recorder = Recorder()
        let card = CNContactViewController(for: ada())
        card.delegate = recorder
        card.message = "Shared with you"
        card.loadViewIfNeeded()
        #expect(card.nameLabel.text == "Ada Lovelace")
        #expect(card.organizationLabel.text == "Programmer, Analytical Engines" && !card.organizationLabel.isHidden)
        #expect(card.messageLabel.text == "Shared with you" && !card.messageLabel.isHidden)
        #expect(card.rows.items.map(\.key) == [CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactUrlAddressesKey,
                                               CNContactPostalAddressesKey, CNContactBirthdayKey, CNContactNoteKey])
        let phone = card.rows.items[0]
        #expect(phone.text == "+44 20 7946 0000" && phone.url?.absoluteString == "tel:+442079460000")
        #expect(card.rows.items[1].url?.absoluteString == "mailto:ada@example.com")
        #expect(card.rows.items[3].url == nil && card.rows.items[3].text.contains("London"))
        #expect(!card.rows.items[4].text.isEmpty)

        // The delegate hears the tapped property and, saying no, keeps the host from opening it.
        card._tap(phone)
        #expect(recorder.asked.count == 1)
        #expect(recorder.asked.first?.key == CNContactPhoneNumbersKey && recorder.asked.first?.identifier == phone.identifier)
        #expect((recorder.asked.first?.value as? CNPhoneNumber)?.stringValue == "+44 20 7946 0000")

        // Displayed keys narrow the rows; a highlighted property is marked.
        card.displayedPropertyKeys = [CNContactEmailAddressesKey]
        #expect(card.rows.items.map(\.key) == [CNContactEmailAddressesKey])
        card.highlightProperty(withKey: CNContactEmailAddressesKey, identifier: nil)
        #expect(card._isHighlighted(card.rows.items[0]))
        #expect(!card._isHighlighted(phone))
    }

    @Test func aStoredContactsCardEditsWhenAllowed() {
        let recorder = Recorder()
        let card = CNContactViewController(for: ada())
        card.delegate = recorder
        let navigation = UINavigationController(rootViewController: card)
        navigation.loadViewIfNeeded()
        card.loadViewIfNeeded()
        #expect(card.navigationItem.rightBarButtonItem != nil && !card.isEditingCard)
        card.allowsEditing = false
        #expect(card.navigationItem.rightBarButtonItem == nil)
        card._beginEditing()
        #expect(!card.isEditingCard)
        card.allowsEditing = true
        #expect(card.navigationItem.rightBarButtonItem != nil)

        // Edit fills the form from the contact; Cancel goes back with nothing heard.
        card._beginEditing()
        #expect(card.isEditingCard && card.navigationItem.leftBarButtonItem != nil && card.rows.view.isHidden)
        #expect(card.form.givenField.text == "Ada")
        card._endEditing(saved: nil)
        #expect(!card.isEditingCard && !card.rows.view.isHidden && recorder.completions.isEmpty)

        // Done, with no store, hands back the change and the card shows it.
        card._beginEditing()
        card.form.givenField.text = "Augusta"
        card._save()
        #expect(recorder.completions.first.flatMap { $0 }?.givenName == "Augusta")
        #expect(!card.isEditingCard && card.nameLabel.text == "Augusta Lovelace")

        // A refusing store keeps the form open.
        card.contactStore = CNContactStore()
        card._beginEditing()
        card._save()
        #expect(card.isEditingCard && recorder.completions.count == 1)
    }

    @Test func aNamelessContactShowsTheAlternateName() {
        let unknown = CNContactViewController(forUnknownContact: CNContact())
        unknown.alternateName = "+1 555 0100"
        unknown.loadViewIfNeeded()
        #expect(unknown.nameLabel.text == "+1 555 0100" && !unknown.allowsEditing)
        #expect(unknown.rows.items.isEmpty)
        #expect(CNContactViewController.descriptorForRequiredKeys() is String)
    }

    @Test func aNewContactSavesOnlyWhenTheStoreTakesIt() {
        let recorder = Recorder()
        let card = CNContactViewController(forNewContact: nil)
        card.delegate = recorder
        card.contactStore = CNContactStore()
        card.loadViewIfNeeded()
        #expect(card.title == "New Contact")
        #expect(card.navigationItem.leftBarButtonItem != nil && card.navigationItem.rightBarButtonItem != nil)
        card.form.loadViewIfNeeded()
        card.form.givenField.text = "Grace"
        card.form.familyField.text = "Hopper"
        card.form.phoneField.text = "555 0199"
        card.form.emailField.text = "grace@example.com"

        // The page's store refuses: the delegate hears nothing and an alert says so.
        card._save()
        #expect(recorder.completions.isEmpty)
        #expect((card.presentedViewController as? UIAlertController)?.title == "Can't Save Contact")
        card.dismiss(animated: false)

        // With no store the form hands back the contact it made.
        card.contactStore = nil
        card._save()
        let saved = recorder.completions.first.flatMap { $0 }
        #expect(saved?.givenName == "Grace" && saved?.familyName == "Hopper")
        #expect(saved?.phoneNumbers.first?.label == CNLabelPhoneNumberMobile && saved?.phoneNumbers.first?.value.stringValue == "555 0199")
        let email = saved?.emailAddresses.first?.value
        #expect(email.map { $0 as String } == "grace@example.com")
        card._cancel()
        #expect(recorder.completions.count == 2 && recorder.completions[1] == nil)

        // A prefilled form starts from the given contact and keeps its labels.
        let prefilled = CNContactViewController(forNewContact: ada())
        prefilled.form.loadViewIfNeeded()
        prefilled.form.load(prefilled.contact)
        #expect(prefilled.form.givenField.text == "Ada" && prefilled.form.emailField.text == "ada@example.com")
        let draft = CNMutableContact()
        draft.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "old@example.com" as NSString)]
        prefilled.form.phoneField.text = ""
        prefilled.form.write(into: draft)
        #expect(draft.emailAddresses.first?.label == CNLabelWork && draft.phoneNumbers.isEmpty)
    }
}
