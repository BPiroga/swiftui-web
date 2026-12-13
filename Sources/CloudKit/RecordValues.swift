// A record's fields as Apple's CloudKit names them for any key-value holder: the plain values,
// the encrypted ones, archived system fields, and the container's long-lived operations. The
// encrypted values are kept in memory beside the plain ones (nothing reaches a server to encrypt
// them), and with no iCloud account a long-lived operation is never saved to run on.
@_exported import WebFoundation

/// Something that holds a record's fields by key: a record itself, or its encrypted values.
public protocol CKRecordKeyValueSetting: AnyObject {
    /// A field's value.
    subscript(key: String) -> (any CKRecordValueProtocol)? { get set }
    func object(forKey key: String) -> (any CKRecordValueProtocol)?
    func setObject(_ object: (any CKRecordValueProtocol)?, forKey key: String)
    /// The names of the fields that hold a value.
    func allKeys() -> [String]
    /// The fields set since the record was made or fetched.
    func changedKeys() -> [String]
}

extension CKRecordKeyValueSetting {
    /// A field's value as a type (`let pin: String? = record.encryptedValues["pin"]`).
    public subscript<T: CKRecordValueProtocol>(key: String) -> T? { object(forKey: key) as? T }
}

extension CKRecord: CKRecordKeyValueSetting {}

/// The encrypted fields of a record, kept apart from its plain ones.
final class _CKEncryptedValues: CKRecordKeyValueSetting, @unchecked Sendable {
    private var fields: [String: any CKRecordValueProtocol] = [:]
    private var order: [String] = []
    private var changed: [String] = []

    subscript(key: String) -> (any CKRecordValueProtocol)? {
        get { fields[key] }
        set { setObject(newValue, forKey: key) }
    }
    func object(forKey key: String) -> (any CKRecordValueProtocol)? { fields[key] }
    func setObject(_ object: (any CKRecordValueProtocol)?, forKey key: String) {
        if let object {
            if fields[key] == nil { order.append(key) }
            fields[key] = object
        } else if fields[key] != nil {
            fields[key] = nil
            order.removeAll { $0 == key }
        }
        if !changed.contains(key) { changed.append(key) }
    }
    func allKeys() -> [String] { order }
    func changedKeys() -> [String] { changed }

    /// Takes another record's encrypted fields, for a copy.
    func take(from other: _CKEncryptedValues?) {
        guard let other else { return }
        fields = other.fields
        order = other.order
        changed = other.changed
    }
}

// MARK: - System fields

/// The keys a record's archived system fields go under.
enum _CKSystemFieldsKey: String {
    case recordType = "CKRecordType"
    case recordName = "CKRecordName"
    case zoneName = "CKRecordZoneName"
    case ownerName = "CKRecordZoneOwnerName"
    case changeTag = "CKRecordChangeTag"
    case creationDate = "CKRecordCreationDate"
    case modificationDate = "CKRecordModificationDate"
    case creatorName = "CKRecordCreatorRecordName"
    case creatorZoneName = "CKRecordCreatorZoneName"
    case creatorOwnerName = "CKRecordCreatorZoneOwnerName"
    case modifierName = "CKRecordLastModifierRecordName"
    case modifierZoneName = "CKRecordLastModifierZoneName"
    case modifierOwnerName = "CKRecordLastModifierZoneOwnerName"
    // A share invitation's metadata, archived beside its share's system fields.
    case metadataContainer = "CKShareMetadataContainerIdentifier"
    case metadataRootName = "CKShareMetadataRootRecordName"
    case metadataRootZoneName = "CKShareMetadataRootZoneName"
    case metadataRootOwnerName = "CKShareMetadataRootZoneOwnerName"
    case metadataRole = "CKShareMetadataParticipantRole"
    case metadataStatus = "CKShareMetadataParticipantStatus"
    case metadataPermission = "CKShareMetadataParticipantPermission"
    case metadataOwnerName = "CKShareMetadataOwnerRecordName"
    case metadataOwnerZoneName = "CKShareMetadataOwnerZoneName"
    case metadataOwnerOwnerName = "CKShareMetadataOwnerZoneOwnerName"

    static func string(_ coder: NSCoder, _ key: Self) -> String? {
        guard coder.containsValue(forKey: key.rawValue) else { return nil }
        let value = coder.decodeObject(of: [NSString.self], forKey: key.rawValue)
        if let string = value as? String { return string }
        if let string = value as? NSString { return String(describing: string) }
        return nil
    }
    /// A user record ID archived as its record name, zone name and zone owner.
    static func encode(_ id: CKRecord.ID?, _ coder: NSCoder, name: Self, zone: Self, owner: Self) {
        guard let id else { return }
        coder.encode(id.recordName, forKey: name.rawValue)
        coder.encode(id.zoneID.zoneName, forKey: zone.rawValue)
        coder.encode(id.zoneID.ownerName, forKey: owner.rawValue)
    }
    static func recordID(_ coder: NSCoder, name: Self, zone: Self, owner: Self) -> CKRecord.ID? {
        guard let recordName = string(coder, name) else { return nil }
        return CKRecord.ID(recordName: recordName,
                           zoneID: CKRecordZone.ID(zoneName: string(coder, zone) ?? CKRecordZone.ID.defaultZoneName,
                                                   ownerName: string(coder, owner) ?? CKCurrentUserDefaultName))
    }
    static func date(_ coder: NSCoder, _ key: Self) -> Date? {
        guard coder.containsValue(forKey: key.rawValue) else { return nil }
        return Date(timeIntervalSinceReferenceDate: coder.decodeDouble(forKey: key.rawValue))
    }
}

extension CKRecord {
    /// Archives the record's system fields (its type, identity, change tag, dates and the users who
    /// created and last changed it) and none of its values, so an app can keep a record's server
    /// state and rebuild it with `init?(coder:)`.
    public func encodeSystemFields(with coder: NSCoder) {
        coder.encode(recordType, forKey: _CKSystemFieldsKey.recordType.rawValue)
        coder.encode(recordID.recordName, forKey: _CKSystemFieldsKey.recordName.rawValue)
        coder.encode(recordID.zoneID.zoneName, forKey: _CKSystemFieldsKey.zoneName.rawValue)
        coder.encode(recordID.zoneID.ownerName, forKey: _CKSystemFieldsKey.ownerName.rawValue)
        if let recordChangeTag { coder.encode(recordChangeTag, forKey: _CKSystemFieldsKey.changeTag.rawValue) }
        if let creationDate {
            coder.encode(creationDate.timeIntervalSinceReferenceDate, forKey: _CKSystemFieldsKey.creationDate.rawValue)
        }
        if let modificationDate {
            coder.encode(modificationDate.timeIntervalSinceReferenceDate, forKey: _CKSystemFieldsKey.modificationDate.rawValue)
        }
        _CKSystemFieldsKey.encode(creatorUserRecordID, coder, name: .creatorName, zone: .creatorZoneName, owner: .creatorOwnerName)
        _CKSystemFieldsKey.encode(lastModifiedUserRecordID, coder, name: .modifierName, zone: .modifierZoneName, owner: .modifierOwnerName)
    }
}

// MARK: - Long-lived operations

extension CKContainer {
    /// The identifiers of the long-lived operations still running: with no account, the request
    /// fails.
    public func fetchAllLongLivedOperationIDs(completionHandler: @escaping @Sendable ([CKOperation.ID]?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    /// A long-lived operation still running: with no account, the request fails.
    public func fetchLongLivedOperation(withID operationID: CKOperation.ID,
                                        completionHandler: @escaping @Sendable (CKOperation?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    /// The identifiers of the long-lived operations still running: with no account, this throws.
    public func allLongLivedOperationIDs() async throws -> [CKOperation.ID] { throw CKError._signedOut }
    /// A long-lived operation still running: with no account, this throws.
    public func longLivedOperation(for operationID: CKOperation.ID) async throws -> CKOperation? { throw CKError._signedOut }
}

// MARK: - Walking a record's fields

extension CKRecord {
    /// What happens to a record holding a reference when the target is deleted.
    public typealias ReferenceAction = Reference.Action
}

/// Walks a record's fields in the order they were first set.
public struct CKRecordKeyValueIterator: IteratorProtocol {
    public typealias Element = (String, any CKRecordValueProtocol)
    private let record: CKRecord
    private let keys: [String]
    private var index = 0

    init(_ record: CKRecord) {
        self.record = record
        keys = record.allKeys()
    }

    public mutating func next() -> Element? {
        while index < keys.count {
            let key = keys[index]
            index += 1
            if let value = record.object(forKey: key) { return (key, value) }
        }
        return nil
    }
}

extension CKRecord: Sequence {
    public typealias Iterator = CKRecordKeyValueIterator
    /// The record's fields and their values.
    public func makeIterator() -> CKRecordKeyValueIterator { CKRecordKeyValueIterator(self) }

    /// The words of the record's text fields, lowercased, each once: what CloudKit matches a
    /// `self CONTAINS` token search against.
    public func allTokens() -> [String] {
        var seen = Set<String>(), tokens: [String] = []
        for key in allKeys() {
            let texts: [String]
            switch object(forKey: key) {
            case let text as String: texts = [text]
            case let list as [String]: texts = list
            default: texts = []
            }
            for text in texts {
                for word in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                    let token = String(word)
                    if seen.insert(token).inserted { tokens.append(token) }
                }
            }
        }
        return tokens
    }
}
