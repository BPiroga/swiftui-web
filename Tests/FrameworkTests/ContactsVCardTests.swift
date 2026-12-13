// Contacts' vCards: an app writes a contact out to share it and reads a card someone sent back
// into a contact; both work in full on the web.
import Testing
import Contacts
import WebFoundation

@Suite struct ContactsVCardTests {
    func ada() -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = "Ada"
        contact.familyName = "Lovelace"
        contact.organizationName = "Analytical; Engines"
        contact.jobTitle = "Programmer"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+44 20 7946 0000")),
                                CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: "555-0100"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: "ada@example.com" as NSString)]
        let address = CNMutablePostalAddress()
        address.street = "12 St James's Square"
        address.city = "London"
        address.postalCode = "SW1Y 4JH"
        address.country = "United Kingdom"
        contact.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: address)]
        contact.birthday = DateComponents(year: 1815, month: 12, day: 10)
        contact.note = "First line\nSecond, with a comma"
        contact.imageData = Data([0xFF, 0xD8, 0xFF, 0x00])
        return contact
    }

    @Test func writesACardAndReadsItBack() throws {
        let data = try CNContactVCardSerialization.data(with: [ada()])
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.hasPrefix("BEGIN:VCARD\r\nVERSION:3.0\r\n"))
        #expect(text.contains("N:Lovelace;Ada;;;\r\n") && text.contains("FN:Ada Lovelace\r\n"))
        #expect(text.contains("ORG:Analytical\\; Engines;\r\n"))
        #expect(text.contains("TEL;type=CELL;type=VOICE:+44 20 7946 0000\r\n"))
        #expect(text.contains("BDAY:1815-12-10\r\n") && text.contains("NOTE:First line\\nSecond\\, with a comma\r\n"))

        let back = try #require(CNContactVCardSerialization.contacts(with: data).first)
        #expect(back.givenName == "Ada" && back.familyName == "Lovelace")
        #expect(back.organizationName == "Analytical; Engines" && back.jobTitle == "Programmer")
        #expect(back.phoneNumbers.map(\.label) == [CNLabelPhoneNumberMobile, CNLabelWork])
        #expect(back.phoneNumbers.map(\.value.stringValue) == ["+44 20 7946 0000", "555-0100"])
        #expect(back.emailAddresses.first.map { $0.value as String } == "ada@example.com" && back.emailAddresses.first?.label == CNLabelHome)
        let address = try #require(back.postalAddresses.first?.value)
        #expect(address.street == "12 St James's Square" && address.city == "London" && address.postalCode == "SW1Y 4JH")
        #expect(back.birthday?.year == 1815 && back.birthday?.month == 12 && back.birthday?.day == 10)
        #expect(back.note == "First line\nSecond, with a comma")
        #expect(back.imageData == Data([0xFF, 0xD8, 0xFF, 0x00]))
    }

    @Test func readsCardsFromOtherApps() throws {
        let card = """
        BEGIN:VCARD\r
        VERSION:2.1\r
        N:Hopper;Grace;Brewster;Rear Admiral;\r
        item1.TEL;CELL:+1 202 555 0199\r
        TEL;TYPE=WORK,FAX:+1 202 555 0100\r
        EMAIL;TYPE=INTERNET;TYPE=WORK:grace@exam\r
         ple.com\r
        BDAY:--1209\r
        END:VCARD\r
        BEGIN:VCARD\r
        VERSION:4.0\r
        FN:Navy Labs\r
        X-ABShowAs:COMPANY\r
        END:VCARD\r
        """
        let contacts = try CNContactVCardSerialization.contacts(with: Data(card.utf8))
        #expect(contacts.count == 2)
        let grace = contacts[0]
        #expect(grace.namePrefix == "Rear Admiral" && grace.middleName == "Brewster")
        #expect(grace.phoneNumbers.map(\.label) == [CNLabelPhoneNumberMobile, CNLabelPhoneNumberWorkFax])
        #expect(grace.emailAddresses.first.map { $0.value as String } == "grace@example.com")
        #expect(grace.birthday?.year == nil && grace.birthday?.month == 12 && grace.birthday?.day == 9)
        #expect(contacts[1].givenName == "Navy" && contacts[1].familyName == "Labs" && contacts[1].contactType == .organization)
    }

    @Test func readsQuotedPrintableNamesFromOldCards() throws {
        let card = """
        BEGIN:VCARD\r
        VERSION:2.1\r
        N;CHARSET=ISO-8859-1;ENCODING=QUOTED-PRINTABLE:Garc=EDa;Ana;;;\r
        FN;CHARSET=ISO-8859-1;ENCODING=QUOTED-PRINTABLE:Ana Garc=EDa\r
        NOTE;CHARSET=UTF-8;QUOTED-PRINTABLE:Caf=C3=A9 on the =\r
        corner=3D2\r
        END:VCARD\r
        """
        let contacts = try CNContactVCardSerialization.contacts(with: Data(card.utf8))
        #expect(contacts.first?.familyName == "Garc\u{ED}a" && contacts.first?.givenName == "Ana")
        #expect(contacts.first?.note == "Caf\u{E9} on the corner=2")
    }

    @Test func readsWindows1252QuotedPrintableNames() throws {
        for label in ["WINDOWS-1252", "cp1252"] {
            let card = """
            BEGIN:VCARD\r
            VERSION:2.1\r
            N;CHARSET=\(label);ENCODING=QUOTED-PRINTABLE:=8Aimek;Ana;;;\r
            FN;CHARSET=\(label);ENCODING=QUOTED-PRINTABLE:Ana =8Aimek\r
            NOTE;CHARSET=\(label);ENCODING=QUOTED-PRINTABLE:=93Ani=94 paid =80=E9 =8D\r
            END:VCARD\r
            """
            let contacts = try CNContactVCardSerialization.contacts(with: Data(card.utf8))
            #expect(contacts.first?.familyName == "\u{160}imek")
            #expect(contacts.first?.givenName == "Ana")
            #expect(contacts.first?.note == "\u{201C}Ani\u{201D} paid \u{20AC}\u{E9} \u{8D}")
        }
    }

    @Test func malformedDataThrows() {
        #expect(throws: CNError.self) { try CNContactVCardSerialization.contacts(with: Data("hello".utf8)) }
        #expect(CNError(.vCardMalformed).code.rawValue == 700)
    }

    @Test func comparatorAndPreferences() {
        let zed = CNMutableContact(), amy = CNMutableContact()
        zed.givenName = "Amy"; zed.familyName = "Zed"
        amy.givenName = "Zoe"; amy.familyName = "Abbot"
        #expect(CNContact.comparator(forNameSortOrder: .familyName)(zed, amy) == .orderedDescending)
        #expect(CNContact.comparator(forNameSortOrder: .givenName)(zed, amy) == .orderedAscending)
        #expect(CNContactsUserDefaults.shared().sortOrder == .familyName && !CNContactsUserDefaults.shared().countryCode.isEmpty)
    }

    final class Visitor: NSObject, CNChangeHistoryEventVisitor {
        var seen: [String] = []
        func visit(_ event: CNChangeHistoryDropEverythingEvent) { seen.append("drop") }
        func visit(_ event: CNChangeHistoryAddContactEvent) { seen.append("add") }
        func visit(_ event: CNChangeHistoryUpdateContactEvent) { seen.append("update") }
        func visit(_ event: CNChangeHistoryDeleteContactEvent) { seen.append("delete:" + event.contactIdentifier) }
    }

    @Test func changeHistoryEventsVisit() {
        let visitor = Visitor()
        let event: CNChangeHistoryEvent = CNChangeHistoryDropEverythingEvent()
        event.accept(visitor)
        #expect(visitor.seen == ["drop"])
        let request = CNChangeHistoryFetchRequest()
        #expect(request.startingToken == nil && request.shouldUnifyResults)
    }
}
