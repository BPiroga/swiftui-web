// Sharing: share metadata, participants, user identities, access requests and the operations that
// fetch and accept them. They are plain values an app can build and read; with no iCloud account
// in the browser, every request to look up, accept or join a share fails with
// `CKError.notAuthenticated`, as on a signed-out device.
@_exported import WebFoundation

/// The record type of shares.
public let CKRecordTypeShare = "cloudkit.share"
/// The record name of a share of a whole zone.
public let CKRecordNameZoneWideShare = "cloudkit.zoneshare"
/// The field of a record that names its share.
public let CKRecordShareKey = "share"
/// The field of a share that holds its title.
public let CKShareTitleKey = "cloudkit.title"
/// The field of a share that holds its thumbnail.
public let CKShareThumbnailImageDataKey = "cloudkit.thumbnailImageData"
/// The field of a share that holds the type of what it shares.
public let CKShareTypeKey = "cloudkit.type"

extension CKRecord {
    /// The record types the system defines.
    public enum SystemType {
        /// Shares.
        public static let share = CKRecordTypeShare
        /// Users' own records.
        public static let userRecord = "Users"
    }
}

// MARK: - User identities

/// A person CloudKit knows: how to look them up, their record and their name.
open class CKUserIdentity: @unchecked Sendable {
    /// What finds a person: an email address, a phone number or a user record.
    open class LookupInfo: Hashable, CustomStringConvertible, @unchecked Sendable {
        public let emailAddress: String?
        public let phoneNumber: String?
        public let userRecordID: CKRecord.ID?

        public init(emailAddress: String) {
            self.emailAddress = emailAddress
            phoneNumber = nil
            userRecordID = nil
        }
        public init(phoneNumber: String) {
            emailAddress = nil
            self.phoneNumber = phoneNumber
            userRecordID = nil
        }
        public init(userRecordID: CKRecord.ID) {
            emailAddress = nil
            phoneNumber = nil
            self.userRecordID = userRecordID
        }

        /// One lookup for each email address.
        open class func lookupInfos(withEmails emails: [String]) -> [LookupInfo] { emails.map { LookupInfo(emailAddress: $0) } }
        /// One lookup for each phone number.
        open class func lookupInfos(withPhoneNumbers phoneNumbers: [String]) -> [LookupInfo] { phoneNumbers.map { LookupInfo(phoneNumber: $0) } }
        /// One lookup for each user record.
        open class func lookupInfos(with recordIDs: [CKRecord.ID]) -> [LookupInfo] { recordIDs.map { LookupInfo(userRecordID: $0) } }

        public static func == (lhs: LookupInfo, rhs: LookupInfo) -> Bool {
            lhs.emailAddress == rhs.emailAddress && lhs.phoneNumber == rhs.phoneNumber && lhs.userRecordID == rhs.userRecordID
        }
        public func hash(into hasher: inout Hasher) {
            hasher.combine(emailAddress)
            hasher.combine(phoneNumber)
            hasher.combine(userRecordID)
        }
        open var description: String {
            if let emailAddress { return "<CKUserIdentityLookupInfo: email=\(emailAddress)>" }
            if let phoneNumber { return "<CKUserIdentityLookupInfo: phone=\(phoneNumber)>" }
            return "<CKUserIdentityLookupInfo: userRecordID=\(userRecordID?.recordName ?? "nil")>"
        }
    }

    /// The person's user record (nil until CloudKit finds it).
    open internal(set) var userRecordID: CKRecord.ID?
    /// How the person was looked up.
    open internal(set) var lookupInfo: LookupInfo?
    /// The person's name, when they let others find them.
    open internal(set) var nameComponents: PersonNameComponents?
    /// Whether the person has an iCloud account.
    open internal(set) var hasiCloudAccount = false
    /// The contacts on this device that match the person (none here).
    open internal(set) var contactIdentifiers: [String] = []

    init(lookupInfo: LookupInfo?, userRecordID: CKRecord.ID? = nil, nameComponents: PersonNameComponents? = nil) {
        self.lookupInfo = lookupInfo
        self.userRecordID = userRecordID ?? lookupInfo?.userRecordID
        self.nameComponents = nameComponents
    }
}

// MARK: - Share values

extension CKShare {
    /// Someone who asked to join a share.
    open class AccessRequester: @unchecked Sendable {
        /// Who asked.
        public let userIdentity: CKUserIdentity
        /// How to add them to the share as a participant.
        public let participantLookupInfo: CKUserIdentity.LookupInfo
        init(userIdentity: CKUserIdentity, participantLookupInfo: CKUserIdentity.LookupInfo) {
            self.userIdentity = userIdentity
            self.participantLookupInfo = participantLookupInfo
        }
    }

    /// Someone who may no longer ask to join a share.
    open class BlockedIdentity: @unchecked Sendable {
        public let userIdentity: CKUserIdentity
        init(userIdentity: CKUserIdentity) { self.userIdentity = userIdentity }
    }

    /// What an invitation to a share holds (Objective-C names it CKShareMetadata).
    public typealias Metadata = CKShareMetadata
}

/// What an invitation to a share holds: the share, its root record and the invitee's place.
/// A top-level class, so its archived class name stays the same on every platform.
open class CKShareMetadata: NSObject, NSSecureCoding, @unchecked Sendable {
    public let containerIdentifier: String
    public let share: CKShare
    /// The record (or zone-wide share) the invitation is for.
    public let hierarchicalRootRecordID: CKRecord.ID?
    public let participantRole: CKShare.ParticipantRole
    public let participantStatus: CKShare.ParticipantAcceptanceStatus
    public let participantPermission: CKShare.ParticipantPermission
    public let ownerIdentity: CKUserIdentity
    /// The root record, when the fetch asked for it.
    public let rootRecord: CKRecord?
    /// The root record's ID (the older name of `hierarchicalRootRecordID`).
    public var rootRecordID: CKRecord.ID { hierarchicalRootRecordID ?? share.recordID }

    init(containerIdentifier: String, share: CKShare, hierarchicalRootRecordID: CKRecord.ID?,
         participantRole: CKShare.ParticipantRole, participantStatus: CKShare.ParticipantAcceptanceStatus,
         participantPermission: CKShare.ParticipantPermission, ownerIdentity: CKUserIdentity, rootRecord: CKRecord?) {
        self.containerIdentifier = containerIdentifier
        self.share = share
        self.hierarchicalRootRecordID = hierarchicalRootRecordID
        self.participantRole = participantRole
        self.participantStatus = participantStatus
        self.participantPermission = participantPermission
        self.ownerIdentity = ownerIdentity
        self.rootRecord = rootRecord
        super.init()
    }

    public static var supportsSecureCoding: Bool { true }

    /// Archives the invitation: its container, the share's system fields, the root record's
    /// ID, the invitee's role, status and permission, and the owner's user record. The root
    /// record itself and the owner's name are not archived.
    open func encode(with coder: NSCoder) {
        share.encodeSystemFields(with: coder)
        coder.encode(containerIdentifier, forKey: _CKSystemFieldsKey.metadataContainer.rawValue)
        _CKSystemFieldsKey.encode(hierarchicalRootRecordID, coder, name: .metadataRootName,
                                  zone: .metadataRootZoneName, owner: .metadataRootOwnerName)
        coder.encode(participantRole.rawValue, forKey: _CKSystemFieldsKey.metadataRole.rawValue)
        coder.encode(participantStatus.rawValue, forKey: _CKSystemFieldsKey.metadataStatus.rawValue)
        coder.encode(participantPermission.rawValue, forKey: _CKSystemFieldsKey.metadataPermission.rawValue)
        _CKSystemFieldsKey.encode(ownerIdentity.userRecordID, coder, name: .metadataOwnerName,
                                  zone: .metadataOwnerZoneName, owner: .metadataOwnerOwnerName)
    }

    /// An invitation rebuilt from what `encode(with:)` archived (nil when the archive holds
    /// no share or container).
    public required init?(coder: NSCoder) {
        guard let containerIdentifier = _CKSystemFieldsKey.string(coder, .metadataContainer),
              let share = CKShare(coder: coder) else { return nil }
        func value<T: RawRepresentable<Int>>(_ key: _CKSystemFieldsKey, _ fallback: T) -> T {
            coder.containsValue(forKey: key.rawValue) ? T(rawValue: coder.decodeInteger(forKey: key.rawValue)) ?? fallback : fallback
        }
        self.containerIdentifier = containerIdentifier
        self.share = share
        hierarchicalRootRecordID = _CKSystemFieldsKey.recordID(coder, name: .metadataRootName,
                                                               zone: .metadataRootZoneName, owner: .metadataRootOwnerName)
        participantRole = value(.metadataRole, .unknown)
        participantStatus = value(.metadataStatus, .unknown)
        participantPermission = value(.metadataPermission, .unknown)
        let owner = _CKSystemFieldsKey.recordID(coder, name: .metadataOwnerName,
                                                zone: .metadataOwnerZoneName, owner: .metadataOwnerOwnerName)
        ownerIdentity = CKUserIdentity(lookupInfo: owner.map { CKUserIdentity.LookupInfo(userRecordID: $0) }, userRecordID: owner)
        rootRecord = nil
        super.init()
    }
}

// MARK: - Sharing options

/// The permissions the sharing sheet offers.
public struct CKSharingParticipantPermissionOption: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let readOnly = CKSharingParticipantPermissionOption(rawValue: 1 << 0)
    public static let readWrite = CKSharingParticipantPermissionOption(rawValue: 1 << 1)
    public static let any: CKSharingParticipantPermissionOption = [.readOnly, .readWrite]
}

/// Who the sharing sheet lets a share reach.
public struct CKSharingParticipantAccessOption: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let anyoneWithLink = CKSharingParticipantAccessOption(rawValue: 1 << 0)
    public static let specifiedRecipientsOnly = CKSharingParticipantAccessOption(rawValue: 1 << 1)
    public static let any: CKSharingParticipantAccessOption = [.anyoneWithLink, .specifiedRecipientsOnly]
}

/// The choices the sharing sheet offers for a share.
open class CKAllowedSharingOptions: @unchecked Sendable {
    /// Every permission and every audience.
    public static var standard: CKAllowedSharingOptions {
        CKAllowedSharingOptions(allowedParticipantPermissionOptions: .any, allowedParticipantAccessOptions: .any)
    }

    open var allowedParticipantPermissionOptions: CKSharingParticipantPermissionOption
    open var allowedParticipantAccessOptions: CKSharingParticipantAccessOption
    open var allowsParticipantsToInviteOthers = false
    open var allowsAccessRequests = false

    public init(allowedParticipantPermissionOptions: CKSharingParticipantPermissionOption,
                allowedParticipantAccessOptions: CKSharingParticipantAccessOption) {
        self.allowedParticipantPermissionOptions = allowedParticipantPermissionOptions
        self.allowedParticipantAccessOptions = allowedParticipantAccessOptions
    }
}

/// Hears when the system's sharing sheet saves or stops a share. The sheet can't share from the
/// browser, so neither block runs.
open class CKSystemSharingUIObserver: @unchecked Sendable {
    public let container: CKContainer
    open var systemSharingUIDidSaveShareBlock: (@Sendable (CKRecord.ID, Result<CKShare, any Error>) -> Void)?
    open var systemSharingUIDidStopSharingBlock: (@Sendable (CKRecord.ID, Result<Void, any Error>) -> Void)?
    public init(container: CKContainer) { self.container = container }
}

// MARK: - Operations

/// Fetches the metadata of shares from their links.
open class CKFetchShareMetadataOperation: CKOperation, @unchecked Sendable {
    open var shareURLs: [URL]?
    open var shouldFetchRootRecord = false
    open var rootRecordDesiredKeys: [CKRecord.FieldKey]?
    open var perShareMetadataResultBlock: (@Sendable (URL, Result<CKShare.Metadata, any Error>) -> Void)?
    open var fetchShareMetadataResultBlock: (@Sendable (Result<Void, any Error>) -> Void)?
    open var perShareMetadataBlock: (@Sendable (URL, CKShare.Metadata?, (any Error)?) -> Void)?
    open var fetchShareMetadataCompletionBlock: (@Sendable ((any Error)?) -> Void)?

    public required init() { super.init() }
    public convenience init(shareURLs: [URL]) {
        self.init()
        self.shareURLs = shareURLs
    }

    override func _finish(with error: CKError) {
        fetchShareMetadataResultBlock?(.failure(error))
        fetchShareMetadataCompletionBlock?(error)
    }
}

/// Accepts invitations to shares.
open class CKAcceptSharesOperation: CKOperation, @unchecked Sendable {
    open var shareMetadatas: [CKShare.Metadata]?
    open var perShareResultBlock: (@Sendable (CKShare.Metadata, Result<CKShare, any Error>) -> Void)?
    open var acceptSharesResultBlock: (@Sendable (Result<Void, any Error>) -> Void)?
    open var perShareCompletionBlock: (@Sendable (CKShare.Metadata, CKShare?, (any Error)?) -> Void)?
    open var acceptSharesCompletionBlock: (@Sendable ((any Error)?) -> Void)?

    public required init() { super.init() }
    public convenience init(shareMetadatas: [CKShare.Metadata]) {
        self.init()
        self.shareMetadatas = shareMetadatas
    }

    override func _finish(with error: CKError) {
        acceptSharesResultBlock?(.failure(error))
        acceptSharesCompletionBlock?(error)
    }
}

/// Looks up people to add to a share.
open class CKFetchShareParticipantsOperation: CKOperation, @unchecked Sendable {
    open var userIdentityLookupInfos: [CKUserIdentity.LookupInfo]?
    open var perShareParticipantResultBlock: (@Sendable (CKUserIdentity.LookupInfo, Result<CKShare.Participant, any Error>) -> Void)?
    open var fetchShareParticipantsResultBlock: (@Sendable (Result<Void, any Error>) -> Void)?
    open var shareParticipantFetchedBlock: (@Sendable (CKShare.Participant) -> Void)?
    open var fetchShareParticipantsCompletionBlock: (@Sendable ((any Error)?) -> Void)?

    public required init() { super.init() }
    public convenience init(userIdentityLookupInfos: [CKUserIdentity.LookupInfo]) {
        self.init()
        self.userIdentityLookupInfos = userIdentityLookupInfos
    }

    override func _finish(with error: CKError) {
        fetchShareParticipantsResultBlock?(.failure(error))
        fetchShareParticipantsCompletionBlock?(error)
    }
}

/// Asks the owners of shares to let the current user join.
open class CKShareRequestAccessOperation: CKOperation, @unchecked Sendable {
    open var shareURLs: [URL]?
    open var perShareAccessRequestResultBlock: (@Sendable (URL, Result<Void, any Error>) -> Void)?
    open var shareAccessRequestResultBlock: (@Sendable (Result<Void, any Error>) -> Void)?

    public required init() { super.init() }
    public convenience init(shareURLs: [URL]) {
        self.init()
        self.shareURLs = shareURLs
    }

    override func _finish(with error: CKError) {
        shareAccessRequestResultBlock?(.failure(error))
    }
}

// MARK: - Container

extension CKContainer {
    /// Permissions an app asks the user for.
    public struct ApplicationPermissions: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        /// Letting people who know the user's email address or phone number find them.
        public static let userDiscoverability = ApplicationPermissions(rawValue: 1 << 0)
    }
    /// Where the user stands on a permission.
    public enum ApplicationPermissionStatus: Int, Sendable, Hashable {
        case initialState = 0
        case couldNotComplete = 1
        case denied = 2
        case granted = 3
    }

    /// Where the user stands on a permission: with no account, the request can't complete.
    public func status(forApplicationPermission applicationPermission: ApplicationPermissions,
                       completionHandler: @escaping @Sendable (ApplicationPermissionStatus, (any Error)?) -> Void) {
        completionHandler(.couldNotComplete, CKError._signedOut)
    }
    /// Asks the user for a permission: with no account, the request can't complete.
    public func requestApplicationPermission(_ applicationPermission: ApplicationPermissions,
                                             completionHandler: @escaping @Sendable (ApplicationPermissionStatus, (any Error)?) -> Void) {
        completionHandler(.couldNotComplete, CKError._signedOut)
    }

    // MARK: Share metadata

    public func fetchShareMetadata(with url: URL, completionHandler: @escaping @Sendable (CKShare.Metadata?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    public func fetchShareMetadatas(for urls: [URL], shouldFetchRootRecord: Bool = false, rootRecordDesiredKeys: [CKRecord.FieldKey]? = nil,
                                    completionHandler: @escaping @Sendable (Result<[URL: Result<CKShare.Metadata, any Error>], any Error>) -> Void) {
        completionHandler(.failure(CKError._signedOut))
    }
    public func shareMetadata(for url: URL, shouldFetchRootRecord: Bool = false, rootRecordDesiredKeys: [CKRecord.FieldKey]? = nil) async throws -> CKShare.Metadata {
        throw CKError._signedOut
    }
    public func shareMetadatas(for urls: [URL], shouldFetchRootRecord: Bool = false,
                               rootRecordDesiredKeys: [CKRecord.FieldKey]? = nil) async throws -> [URL: Result<CKShare.Metadata, any Error>] {
        throw CKError._signedOut
    }

    // MARK: Accepting shares

    public func accept(_ metadata: CKShare.Metadata, completionHandler: @escaping @Sendable (CKShare?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    public func accept(_ metadatas: [CKShare.Metadata],
                       completionHandler: @escaping @Sendable (Result<[CKShare.Metadata: Result<CKShare, any Error>], any Error>) -> Void) {
        completionHandler(.failure(CKError._signedOut))
    }
    public func accept(_ metadata: CKShare.Metadata) async throws -> CKShare { throw CKError._signedOut }
    public func accept(_ metadatas: [CKShare.Metadata]) async throws -> [CKShare.Metadata: Result<CKShare, any Error>] {
        throw CKError._signedOut
    }

    /// Asks the owners of shares to let the current user join.
    public func requestShareAccess(for urls: [URL]) async throws -> [URL: Result<Void, any Error>] { throw CKError._signedOut }

    // MARK: Share participants

    public func fetchShareParticipant(withEmailAddress emailAddress: String,
                                      completionHandler: @escaping @Sendable (CKShare.Participant?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    public func fetchShareParticipant(withPhoneNumber phoneNumber: String,
                                      completionHandler: @escaping @Sendable (CKShare.Participant?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    public func fetchShareParticipant(withUserRecordID userRecordID: CKRecord.ID,
                                      completionHandler: @escaping @Sendable (CKShare.Participant?, (any Error)?) -> Void) {
        completionHandler(nil, CKError._signedOut)
    }
    public func fetchShareParticipants(forEmailAddresses emailAddresses: [String],
                                       completionHandler: @escaping @Sendable (Result<[String: Result<CKShare.Participant, any Error>], any Error>) -> Void) {
        completionHandler(.failure(CKError._signedOut))
    }
    public func fetchShareParticipants(forPhoneNumbers phoneNumbers: [String],
                                       completionHandler: @escaping @Sendable (Result<[String: Result<CKShare.Participant, any Error>], any Error>) -> Void) {
        completionHandler(.failure(CKError._signedOut))
    }
    public func fetchShareParticipants(forUserRecordIDs userRecordIDs: [CKRecord.ID],
                                       completionHandler: @escaping @Sendable (Result<[CKRecord.ID: Result<CKShare.Participant, any Error>], any Error>) -> Void) {
        completionHandler(.failure(CKError._signedOut))
    }

    public func shareParticipant(forEmailAddress emailAddress: String) async throws -> CKShare.Participant { throw CKError._signedOut }
    public func shareParticipant(forPhoneNumber phoneNumber: String) async throws -> CKShare.Participant { throw CKError._signedOut }
    public func shareParticipant(forUserRecordID userRecordID: CKRecord.ID) async throws -> CKShare.Participant { throw CKError._signedOut }
    public func shareParticipants(forEmailAddresses emailAddresses: [String]) async throws -> [String: Result<CKShare.Participant, any Error>] {
        throw CKError._signedOut
    }
    public func shareParticipants(forPhoneNumbers phoneNumbers: [String]) async throws -> [String: Result<CKShare.Participant, any Error>] {
        throw CKError._signedOut
    }
    public func shareParticipants(forUserRecordIDs userRecordIDs: [CKRecord.ID]) async throws -> [CKRecord.ID: Result<CKShare.Participant, any Error>] {
        throw CKError._signedOut
    }
    public func shareParticipants(for lookupInfos: [CKUserIdentity.LookupInfo]) async throws -> [CKUserIdentity.LookupInfo: Result<CKShare.Participant, any Error>] {
        throw CKError._signedOut
    }
}
