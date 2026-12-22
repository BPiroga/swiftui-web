// Contacts' vCard reading and writing, the person's contact preferences, a property a picker hands
// back, and the change-history request types. vCards are text an app shares or imports, so they
// work in full on the web: `data(with:)` writes vCard 3.0 as the Contacts app does, and
// `contacts(with:)` reads 2.1, 3.0 and 4.0 cards back into contacts.
@_exported import WebFoundation
#if os(WASI)
import WebCoreData   // NSPredicate, which Apple's Foundation declares
#endif

// MARK: - vCard

/// Turns contacts into vCard data and back.
public final class CNContactVCardSerialization: NSObject, @unchecked Sendable {
    /// The keys a contact needs fetched before it can be written as a vCard.
    public class func descriptorForRequiredKeys() -> any CNKeyDescriptor { CNContactVCardSerializationKey }

    /// vCard 3.0 text for the contacts, one card each, in UTF-8.
    public class func data(with contacts: [Any]) throws -> Data {
        var lines: [String] = []
        for case let contact as CNContact in contacts { lines += card(for: contact) }
        return Data((lines.map { $0 + "\r\n" }.joined()).utf8)
    }

    /// The contacts in vCard data. Throws `vCardMalformed` when the data holds no card or is not text.
    public class func contacts(with data: Data) throws -> [CNContact] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CNError(.vCardMalformed)
        }
        var contacts: [CNContact] = []
        var current: CNMutableContact?
        for line in unfold(text) {
            guard let property = _VCardLine(line) else { continue }
            switch property.name {
            case "BEGIN" where property.value.uppercased() == "VCARD": current = CNMutableContact()
            case "END" where property.value.uppercased() == "VCARD":
                if let contact = current { contacts.append(contact) }
                current = nil
            default:
                if let contact = current { apply(property, to: contact) }
            }
        }
        guard !contacts.isEmpty else { throw CNError(.vCardMalformed) }
        return contacts
    }

    // MARK: Writing

    static func card(for contact: CNContact) -> [String] {
        var lines = ["BEGIN:VCARD", "VERSION:3.0", "PRODID:-//SwiftUI Web//Contacts//EN"]
        let names = [contact.familyName, contact.givenName, contact.middleName, contact.namePrefix, contact.nameSuffix]
        lines.append("N:" + names.map(escape).joined(separator: ";"))
        let formatted = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        lines.append("FN:" + escape(formatted.isEmpty ? contact.organizationName : formatted))
        if !contact.nickname.isEmpty { lines.append("NICKNAME:" + escape(contact.nickname)) }
        if !contact.organizationName.isEmpty || !contact.departmentName.isEmpty {
            lines.append("ORG:" + escape(contact.organizationName) + ";" + escape(contact.departmentName))
        }
        if !contact.jobTitle.isEmpty { lines.append("TITLE:" + escape(contact.jobTitle)) }
        if contact.contactType == .organization { lines.append("X-ABShowAs:COMPANY") }
        for (field, value) in [("X-PHONETIC-FIRST-NAME", contact.phoneticGivenName),
                               ("X-PHONETIC-MIDDLE-NAME", contact.phoneticMiddleName),
                               ("X-PHONETIC-LAST-NAME", contact.phoneticFamilyName)] where !value.isEmpty {
            lines.append(field + ":" + escape(value))
        }
        for number in contact.phoneNumbers {
            lines.append("TEL" + types(phoneTypes[number.label ?? ""] ?? labelTypes(number.label)) + ":" + escape(number.value.stringValue))
        }
        for email in contact.emailAddresses {
            lines.append("EMAIL" + types(["INTERNET"] + labelTypes(email.label)) + ":" + escape(email.value as String))
        }
        for address in contact.postalAddresses {
            let value = address.value
            let parts = ["", "", value.street, value.city, value.state, value.postalCode, value.country]
            lines.append("ADR" + types(labelTypes(address.label)) + ":" + parts.map(escape).joined(separator: ";"))
        }
        for url in contact.urlAddresses {
            lines.append("URL" + types(labelTypes(url.label)) + ":" + escape(url.value as String))
        }
        if let birthday = contact.birthday, let month = birthday.month, let day = birthday.day {
            let year = birthday.year.map { pad($0, 4) } ?? "-"
            lines.append("BDAY:" + year + "-" + pad(month, 2) + "-" + pad(day, 2))
        }
        if !contact.note.isEmpty { lines.append("NOTE:" + escape(contact.note)) }
        if let image = contact.imageData { lines.append("PHOTO;ENCODING=b;TYPE=JPEG:" + image.base64EncodedString()) }
        lines.append("END:VCARD")
        return lines
    }

    static func pad(_ number: Int, _ width: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    static func types(_ types: [String]) -> String { types.isEmpty ? "" : ";type=" + types.joined(separator: ";type=") }

    /// The vCard types for a label: HOME, WORK and OTHER by name, a custom label as itself.
    static func labelTypes(_ label: String?) -> [String] {
        switch label {
        case nil: []
        case CNLabelHome?: ["HOME"]
        case CNLabelWork?: ["WORK"]
        case CNLabelOther?: ["OTHER"]
        case CNLabelSchool?: ["SCHOOL"]
        case CNLabelURLAddressHomePage?: ["HOMEPAGE"]
        case let custom?: [custom.uppercased()]
        }
    }

    static let phoneTypes: [String: [String]] = [
        CNLabelPhoneNumberMobile: ["CELL", "VOICE"], CNLabelPhoneNumberiPhone: ["IPHONE", "CELL", "VOICE"],
        CNLabelPhoneNumberMain: ["MAIN"], CNLabelPhoneNumberHomeFax: ["HOME", "FAX"],
        CNLabelPhoneNumberWorkFax: ["WORK", "FAX"], CNLabelPhoneNumberOtherFax: ["OTHER", "FAX"],
        CNLabelPhoneNumberPager: ["PAGER"], CNLabelHome: ["HOME", "VOICE"], CNLabelWork: ["WORK", "VOICE"],
        CNLabelOther: ["OTHER", "VOICE"],
    ]

    static func escape(_ text: String) -> String {
        var out = ""
        for character in text {
            switch character {
            case "\\": out += "\\\\"
            case ",": out += "\\,"
            case ";": out += "\\;"
            case "\n", "\r\n": out += "\\n"
            default: out.append(character)
            }
        }
        return out
    }

    // MARK: Reading

    /// The card's logical lines: a line that starts with a space or tab continues the one before.
    static func unfold(_ text: String) -> [String] {
        var lines: [String] = []
        for raw in text.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }) {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else if let last = lines.last, last.hasSuffix("="), isQuotedPrintable(last) {
                // A vCard 2.1 quoted-printable value ends a line with = where it carries on.
                lines[lines.count - 1] = String(last.dropLast()) + raw
            } else {
                lines.append(String(raw))
            }
        }
        return lines
    }

    /// Whether a line's parameters say its value is quoted-printable (ENCODING=QUOTED-PRINTABLE,
    /// or vCard 2.1's bare QUOTED-PRINTABLE).
    static func isQuotedPrintable(_ line: String) -> Bool {
        guard let colon = _VCardLine.firstUnquotedColon(line) else { return false }
        return line[..<colon].split(separator: ";").dropFirst().contains { piece in
            let parameter = piece.uppercased()
            return parameter == "QUOTED-PRINTABLE" || parameter == "ENCODING=QUOTED-PRINTABLE"
        }
    }

    /// Splits a structured value at unescaped semicolons and unescapes each part.
    static func components(_ value: String) -> [String] {
        var parts: [String] = [], current = "", escaped = false
        for character in value {
            if escaped {
                current.append(character == "n" || character == "N" ? "\n" : character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == ";" {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        parts.append(current)
        return parts
    }

    static func unescape(_ value: String) -> String { components(value).joined(separator: ";") }

    /// The label a set of vCard types reads as.
    static func label(phone types: Set<String>) -> String? {
        if types.contains("IPHONE") { return CNLabelPhoneNumberiPhone }
        if types.contains("FAX") {
            return types.contains("HOME") ? CNLabelPhoneNumberHomeFax : types.contains("WORK") ? CNLabelPhoneNumberWorkFax : CNLabelPhoneNumberOtherFax
        }
        if types.contains("CELL") { return CNLabelPhoneNumberMobile }
        if types.contains("MAIN") { return CNLabelPhoneNumberMain }
        if types.contains("PAGER") { return CNLabelPhoneNumberPager }
        return label(types)
    }

    static func label(_ types: Set<String>) -> String? {
        if types.contains("HOME") { return CNLabelHome }
        if types.contains("WORK") { return CNLabelWork }
        if types.contains("SCHOOL") { return CNLabelSchool }
        if types.contains("HOMEPAGE") { return CNLabelURLAddressHomePage }
        if types.contains("OTHER") { return CNLabelOther }
        return nil
    }

    static func apply(_ property: _VCardLine, to contact: CNMutableContact) {
        let value = property.value
        switch property.name {
        case "N":
            let parts = components(value) + Array(repeating: "", count: 5)
            contact.familyName = parts[0]
            contact.givenName = parts[1]
            contact.middleName = parts[2]
            contact.namePrefix = parts[3]
            contact.nameSuffix = parts[4]
        case "FN":
            if contact.givenName.isEmpty && contact.familyName.isEmpty && contact.organizationName.isEmpty {
                let words = unescape(value).split(separator: " ").map(String.init)
                contact.givenName = words.first ?? ""
                contact.familyName = words.dropFirst().joined(separator: " ")
            }
        case "NICKNAME": contact.nickname = unescape(value)
        case "ORG":
            let parts = components(value)
            contact.organizationName = parts.first ?? ""
            contact.departmentName = parts.dropFirst().first ?? ""
        case "TITLE": contact.jobTitle = unescape(value)
        case "NOTE": contact.note = unescape(value)
        case "X-ABSHOWAS" where value.uppercased() == "COMPANY": contact.contactType = .organization
        case "X-PHONETIC-FIRST-NAME": contact.phoneticGivenName = unescape(value)
        case "X-PHONETIC-MIDDLE-NAME": contact.phoneticMiddleName = unescape(value)
        case "X-PHONETIC-LAST-NAME": contact.phoneticFamilyName = unescape(value)
        case "TEL":
            let number = CNPhoneNumber(stringValue: unescape(value).replacingOccurrences(of: "tel:", with: ""))
            contact.phoneNumbers.append(CNLabeledValue(label: label(phone: property.types), value: number))
        case "EMAIL":
            contact.emailAddresses.append(CNLabeledValue(label: label(property.types), value: unescape(value) as NSString))
        case "URL":
            contact.urlAddresses.append(CNLabeledValue(label: label(property.types), value: unescape(value) as NSString))
        case "ADR":
            let parts = components(value) + Array(repeating: "", count: 7)
            let address = CNMutablePostalAddress()
            address.street = [parts[1], parts[2]].filter { !$0.isEmpty }.joined(separator: "\n")
            address.city = parts[3]
            address.state = parts[4]
            address.postalCode = parts[5]
            address.country = parts[6]
            contact.postalAddresses.append(CNLabeledValue(label: label(property.types), value: address))
        case "BDAY":
            contact.birthday = birthday(unescape(value))
        case "PHOTO":
            let encoded = value.hasPrefix("data:") ? String(value[value.index(after: value.firstIndex(of: ",") ?? value.startIndex)...]) : value
            if property.parameters["ENCODING"].map({ ["B", "BASE64"].contains($0.uppercased()) }) ?? value.hasPrefix("data:") {
                contact.imageData = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters)
            }
        default: break
        }
    }

    /// A birthday in a card: 1990-04-12, 19900412, --04-12 or --0412 (no year).
    static func birthday(_ text: String) -> DateComponents? {
        let date = text.split(separator: "T").first.map(String.init) ?? text
        let digits = date.filter(\.isNumber)
        var components = DateComponents()
        if date.hasPrefix("--") || digits.count == 4 {
            guard digits.count >= 4 else { return nil }
            components.month = Int(digits.prefix(2))
            components.day = Int(digits.dropFirst(2).prefix(2))
        } else {
            guard digits.count >= 8 else { return nil }
            components.year = Int(digits.prefix(4))
            components.month = Int(digits.dropFirst(4).prefix(2))
            components.day = Int(digits.dropFirst(6).prefix(2))
        }
        return components
    }
}

/// The key that asks a fetch for everything a vCard holds.
let CNContactVCardSerializationKey = "vCardSerialization"

/// One line of a card: its name (without any group prefix), its parameters and its value.
struct _VCardLine {
    let name: String
    let parameters: [String: String]
    let types: Set<String>
    var value: String

    init?(_ line: String) {
        guard let colon = Self.firstUnquotedColon(line) else { return nil }
        let head = line[..<colon]
        value = String(line[line.index(after: colon)...])
        var pieces = head.split(separator: ";").map(String.init)
        guard !pieces.isEmpty else { return nil }
        let full = pieces.removeFirst()
        name = (full.split(separator: ".").last.map(String.init) ?? full).uppercased()
        var parameters: [String: String] = [:], types: Set<String> = []
        for piece in pieces {
            let pair = piece.split(separator: "=", maxSplits: 1).map(String.init)
            let key = pair.count == 2 ? pair[0].uppercased() : "TYPE"
            let raw = (pair.count == 2 ? pair[1] : pair[0]).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if key == "TYPE" {
                for type in raw.split(separator: ",") { types.insert(type.uppercased()) }
            } else {
                parameters[key] = raw
            }
        }
        self.parameters = parameters
        self.types = types
        if parameters["ENCODING"]?.uppercased() == "QUOTED-PRINTABLE" || types.contains("QUOTED-PRINTABLE") {
            value = Self.quotedPrintable(value, charset: parameters["CHARSET"])
        }
    }

    /// A quoted-printable value's text: each =XX is a byte, read in the card's charset (UTF-8 when it
    /// names none, or when its bytes aren't valid in the one it names).
    static func quotedPrintable(_ text: String, charset: String?) -> String {
        var bytes: [UInt8] = []
        let utf8 = Array(text.utf8)
        var index = 0
        while index < utf8.count {
            if utf8[index] == UInt8(ascii: "="), index + 2 < utf8.count,
               let high = hexDigit(utf8[index + 1]), let low = hexDigit(utf8[index + 2]) {
                bytes.append(high << 4 | low)
                index += 3
            } else {
                bytes.append(utf8[index])
                index += 1
            }
        }
        let latin1 = ["ISO-8859-1", "LATIN1", "US-ASCII"]
        let windows1252 = ["WINDOWS-1252", "CP1252"]
        if let charset, windows1252.contains(charset.uppercased()) {
            return String(String.UnicodeScalarView(bytes.map(windows1252Scalar)))
        }
        if let charset, latin1.contains(charset.uppercased()) {
            return String(String.UnicodeScalarView(bytes.map { Unicode.Scalar($0) }))
        }
        let decoded = String(decoding: bytes, as: UTF8.self)
        if decoded.utf8.elementsEqual(bytes) { return decoded }
        return String(String.UnicodeScalarView(bytes.map { Unicode.Scalar($0) }))
    }

    /// Windows-1252 differs from Latin-1 only in 0x80...0x9F, where it has typographic marks and a
    /// few letters; its five unassigned bytes keep their Latin-1 control scalars, as browsers do.
    static func windows1252Scalar(_ byte: UInt8) -> Unicode.Scalar {
        guard byte >= 0x80, byte <= 0x9F else { return Unicode.Scalar(byte) }
        let table: [UInt32] = [
            0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
            0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F,
            0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
        ]
        return Unicode.Scalar(table[Int(byte - 0x80)]) ?? Unicode.Scalar(byte)
    }

    static func hexDigit(_ byte: UInt8) -> UInt8? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return byte - UInt8(ascii: "0")
        case UInt8(ascii: "A")...UInt8(ascii: "F"): return byte - UInt8(ascii: "A") + 10
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return byte - UInt8(ascii: "a") + 10
        default: return nil
        }
    }

    static func firstUnquotedColon(_ line: String) -> String.Index? {
        var quoted = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "\"" { quoted.toggle() } else if character == ":" && !quoted { return index }
            index = line.index(after: index)
        }
        return nil
    }
}

// MARK: - Preferences and properties

/// How the person likes contacts sorted and which country their numbers default to.
public final class CNContactsUserDefaults: NSObject, @unchecked Sendable {
    private static let _shared = CNContactsUserDefaults()
    public class func shared() -> CNContactsUserDefaults { _shared }
    /// The order the person sorts contacts in: by family name, as the system default is.
    public var sortOrder: CNContactSortOrder { .familyName }
    /// The person's region, from the browser's locale.
    public var countryCode: String { Locale.current.region?.identifier.lowercased() ?? "us" }
}

/// One property of a contact a person picked: a number, an address, a name.
public final class CNContactProperty: NSObject, @unchecked Sendable {
    public let contact: CNContact
    public let key: String
    public let value: Any?
    public let identifier: String?
    public let label: String?
    package init(contact: CNContact, key: String, value: Any?, identifier: String?, label: String?) {
        self.contact = contact
        self.key = key
        self.value = value
        self.identifier = identifier
        self.label = label
        super.init()
    }
}

extension CNContact {
    /// A comparator that orders contacts by name, in the order given.
    public class func comparator(forNameSortOrder sortOrder: CNContactSortOrder) -> (Any, Any) -> ComparisonResult {
        { lhs, rhs in
            guard let a = lhs as? CNContact, let b = rhs as? CNContact else { return .orderedSame }
            let keyA = sortKey(a, sortOrder), keyB = sortKey(b, sortOrder)
            return keyA.localizedCaseInsensitiveCompare(keyB)
        }
    }

    static func sortKey(_ contact: CNContact, _ order: CNContactSortOrder) -> String {
        let fallback = contact.organizationName
        let parts = order == .givenName ? [contact.givenName, contact.familyName] : [contact.familyName, contact.givenName]
        let key = parts.filter { !$0.isEmpty }.joined(separator: " ")
        return key.isEmpty ? fallback : key
    }
}

// MARK: - Change history

/// A result and the history token it was read at.
public final class CNFetchResult<ValueType>: NSObject, @unchecked Sendable {
    public let value: ValueType
    public let currentHistoryToken: Data
    init(value: ValueType, currentHistoryToken: Data) {
        self.value = value
        self.currentHistoryToken = currentHistoryToken
        super.init()
    }
}

/// A request for the changes made to the store since a token.
open class CNChangeHistoryFetchRequest: CNFetchRequest, @unchecked Sendable {
    open var startingToken: Data?
    open var additionalContactKeyDescriptors: [any CNKeyDescriptor]?
    open var shouldUnifyResults = true
    open var mutableObjects = false
    open var includeGroupChanges = false
    open var excludedTransactionAuthors: [String]?
    public override init() { super.init() }
}

/// Something that handles each kind of change-history event. The group events are optional, as in
/// Objective-C: a visitor that handles only contacts ignores them.
public protocol CNChangeHistoryEventVisitor: NSObjectProtocol {
    func visit(_ event: CNChangeHistoryDropEverythingEvent)
    func visit(_ event: CNChangeHistoryAddContactEvent)
    func visit(_ event: CNChangeHistoryUpdateContactEvent)
    func visit(_ event: CNChangeHistoryDeleteContactEvent)
    func visit(_ event: CNChangeHistoryAddGroupEvent)
    func visit(_ event: CNChangeHistoryUpdateGroupEvent)
    func visit(_ event: CNChangeHistoryDeleteGroupEvent)
    func visitAddSubgroup(_ event: CNChangeHistoryAddSubgroupToGroupEvent)
    func visitRemoveSubgroup(_ event: CNChangeHistoryRemoveSubgroupFromGroupEvent)
    func visitAddMember(_ event: CNChangeHistoryAddMemberToGroupEvent)
    func visitRemoveMember(_ event: CNChangeHistoryRemoveMemberFromGroupEvent)
}

extension CNChangeHistoryEventVisitor {
    public func visit(_ event: CNChangeHistoryAddGroupEvent) {}
    public func visit(_ event: CNChangeHistoryUpdateGroupEvent) {}
    public func visit(_ event: CNChangeHistoryDeleteGroupEvent) {}
    public func visitAddSubgroup(_ event: CNChangeHistoryAddSubgroupToGroupEvent) {}
    public func visitRemoveSubgroup(_ event: CNChangeHistoryRemoveSubgroupFromGroupEvent) {}
    public func visitAddMember(_ event: CNChangeHistoryAddMemberToGroupEvent) {}
    public func visitRemoveMember(_ event: CNChangeHistoryRemoveMemberFromGroupEvent) {}
}

/// A change made to the store.
open class CNChangeHistoryEvent: NSObject, @unchecked Sendable {
    open func accept(_ visitor: any CNChangeHistoryEventVisitor) {}
}

/// Drop every contact read before: the history no longer reaches the token.
public final class CNChangeHistoryDropEverythingEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A contact was added.
public final class CNChangeHistoryAddContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let contact: CNContact
    public let containerIdentifier: String?
    init(contact: CNContact, containerIdentifier: String?) {
        self.contact = contact
        self.containerIdentifier = containerIdentifier
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A contact was changed.
public final class CNChangeHistoryUpdateContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let contact: CNContact
    init(contact: CNContact) {
        self.contact = contact
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A contact was deleted.
public final class CNChangeHistoryDeleteContactEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let contactIdentifier: String
    init(contactIdentifier: String) {
        self.contactIdentifier = contactIdentifier
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A group was added, in a container.
public final class CNChangeHistoryAddGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let group: CNGroup
    public let containerIdentifier: String
    init(group: CNGroup, containerIdentifier: String) {
        self.group = group
        self.containerIdentifier = containerIdentifier
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A group was changed.
public final class CNChangeHistoryUpdateGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let group: CNGroup
    init(group: CNGroup) {
        self.group = group
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A group was deleted.
public final class CNChangeHistoryDeleteGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let groupIdentifier: String
    init(groupIdentifier: String) {
        self.groupIdentifier = groupIdentifier
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visit(self) }
}

/// A contact was added to a group.
public final class CNChangeHistoryAddMemberToGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let member: CNContact
    public let group: CNGroup
    init(member: CNContact, group: CNGroup) {
        self.member = member
        self.group = group
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitAddMember(self) }
}

/// A contact was removed from a group.
public final class CNChangeHistoryRemoveMemberFromGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let member: CNContact
    public let group: CNGroup
    init(member: CNContact, group: CNGroup) {
        self.member = member
        self.group = group
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitRemoveMember(self) }
}

/// A group was added to another group.
public final class CNChangeHistoryAddSubgroupToGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let subgroup: CNGroup
    public let group: CNGroup
    init(subgroup: CNGroup, group: CNGroup) {
        self.subgroup = subgroup
        self.group = group
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitAddSubgroup(self) }
}

/// A group was removed from another group.
public final class CNChangeHistoryRemoveSubgroupFromGroupEvent: CNChangeHistoryEvent, @unchecked Sendable {
    public let subgroup: CNGroup
    public let group: CNGroup
    init(subgroup: CNGroup, group: CNGroup) {
        self.subgroup = subgroup
        self.group = group
        super.init()
    }
    public override func accept(_ visitor: any CNChangeHistoryEventVisitor) { visitor.visitRemoveSubgroup(self) }
}
