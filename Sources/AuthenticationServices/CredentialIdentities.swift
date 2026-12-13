// The credential-provider side of AuthenticationServices: the identities a password manager
// registers with the system's AutoFill (passwords, passkeys and verification codes, each for a
// website, an address or an app), the store that keeps them, the requests AutoFill hands back,
// and iOS 26's generated passwords and save-password requests. A browser has no AutoFill
// provider list for a page to join, so the store reports itself disabled, as on a device where
// the app's extension isn't turned on: saves fail with `.storeDisabled` and lookups find nothing.
import WebFoundation

// MARK: - Service identifiers

/// The website, address or app a credential is for.
open class ASCredentialServiceIdentifier: NSObject, NSCopying, @unchecked Sendable {
    /// What the identifier names.
    public enum IdentifierType: Int, Hashable, Sendable {
        /// A domain name, like `example.com`.
        case domain = 0
        /// A full address, like `https://example.com/login`.
        case URL = 1
        /// An app's bundle identifier.
        case app = 2
    }

    public let identifier: String
    public let type: IdentifierType
    /// The name to show for the service, when it has one.
    public let displayName: String?

    public init(identifier: String, type: IdentifierType) {
        self.identifier = identifier
        self.type = type
        displayName = nil
        super.init()
    }

    public init(identifier: String, type: IdentifierType, displayName: String?) {
        self.identifier = identifier
        self.type = type
        self.displayName = displayName
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? ASCredentialServiceIdentifier else { return false }
        return identifier == other.identifier && type == other.type
    }

    open override var hash: Int { identifier.hashValue ^ type.rawValue }
}

// MARK: - Credential identities

/// A credential a provider registers with AutoFill: who it is for and where it signs in.
public protocol ASCredentialIdentity: NSObjectProtocol {
    var serviceIdentifier: ASCredentialServiceIdentifier { get }
    var user: String { get }
    /// The provider's own identifier for the record, handed back when AutoFill asks for it.
    var recordIdentifier: String? { get }
    /// Where AutoFill lists it among the service's other identities; higher comes first.
    var rank: Int { get set }
}

/// A saved password's user name for a service.
open class ASPasswordCredentialIdentity: NSObject, ASCredentialIdentity, NSCopying, @unchecked Sendable {
    public let serviceIdentifier: ASCredentialServiceIdentifier
    public let user: String
    public let recordIdentifier: String?
    open var rank = 0

    public init(serviceIdentifier: ASCredentialServiceIdentifier, user: String, recordIdentifier: String?) {
        self.serviceIdentifier = serviceIdentifier
        self.user = user
        self.recordIdentifier = recordIdentifier
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// A passkey's account for a relying party.
open class ASPasskeyCredentialIdentity: NSObject, ASCredentialIdentity, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let relyingPartyIdentifier: String
    public let userName: String
    public let credentialID: Data
    public let userHandle: Data
    public let recordIdentifier: String?
    open var rank = 0

    public init(relyingPartyIdentifier: String, userName: String, credentialID: Data, userHandle: Data, recordIdentifier: String?) {
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.userName = userName
        self.credentialID = credentialID
        self.userHandle = userHandle
        self.recordIdentifier = recordIdentifier
        super.init()
    }

    /// The relying party as a domain.
    public var serviceIdentifier: ASCredentialServiceIdentifier {
        ASCredentialServiceIdentifier(identifier: relyingPartyIdentifier, type: .domain)
    }

    /// The account's user name.
    public var user: String { userName }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    public static var supportsSecureCoding: Bool { true }

    /// Archives the passkey's account: its relying party, user name, credential and user handle,
    /// record identifier and rank.
    open func encode(with coder: NSCoder) {
        _ASArchive.encode(relyingPartyIdentifier, coder, "relyingPartyIdentifier")
        _ASArchive.encode(userName, coder, "userName")
        _ASArchive.encode(credentialID, coder, "credentialID")
        _ASArchive.encode(userHandle, coder, "userHandle")
        if let recordIdentifier { _ASArchive.encode(recordIdentifier, coder, "recordIdentifier") }
        coder.encode(rank, forKey: "rank")
    }

    /// A passkey's account rebuilt from its archive (nil when the archive holds none).
    public required init?(coder: NSCoder) {
        guard let relyingPartyIdentifier = _ASArchive.string(coder, "relyingPartyIdentifier"),
              let userName = _ASArchive.string(coder, "userName"),
              let credentialID = _ASArchive.data(coder, "credentialID"),
              let userHandle = _ASArchive.data(coder, "userHandle") else { return nil }
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.userName = userName
        self.credentialID = credentialID
        self.userHandle = userHandle
        recordIdentifier = _ASArchive.string(coder, "recordIdentifier")
        rank = coder.decodeInteger(forKey: "rank")
        super.init()
    }
}

/// How the AutoFill models archive their fields: text as strings, bytes as base64 text, so an
/// archive needs no class but NSString to read back.
enum _ASArchive {
    static func encode(_ string: String, _ coder: NSCoder, _ key: String) {
        coder.encode(string, forKey: key)
    }
    static func encode(_ data: Data, _ coder: NSCoder, _ key: String) {
        encode(data.base64EncodedString(), coder, key)
    }
    static func string(_ coder: NSCoder, _ key: String) -> String? {
        guard coder.containsValue(forKey: key) else { return nil }
        let value = coder.decodeObject(of: [NSString.self], forKey: key)
        if let string = value as? String { return string }
        if let string = value as? NSString { return String(describing: string) }
        return nil
    }
    static func data(_ coder: NSCoder, _ key: String) -> Data? {
        string(coder, key).flatMap { Data(base64Encoded: $0) }
    }
}

/// A verification-code generator's account for a service.
open class ASOneTimeCodeCredentialIdentity: NSObject, ASCredentialIdentity, NSCopying, @unchecked Sendable {
    public let serviceIdentifier: ASCredentialServiceIdentifier
    /// The name the provider gives the code, like the account it signs in.
    public let label: String
    public let recordIdentifier: String?
    open var rank = 0

    public init(serviceIdentifier: ASCredentialServiceIdentifier, label: String, recordIdentifier: String?) {
        self.serviceIdentifier = serviceIdentifier
        self.label = label
        self.recordIdentifier = recordIdentifier
        super.init()
    }

    public var user: String { label }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// A verification code a provider fills in.
open class ASOneTimeCodeCredential: NSObject, ASAuthorizationCredential, NSCopying, @unchecked Sendable {
    public let code: String

    public init(code: String) {
        self.code = code
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

// MARK: - The identity store

/// Whether AutoFill takes the app's identities.
open class ASCredentialIdentityStoreState: NSObject, @unchecked Sendable {
    /// Whether the app's provider is turned on: never in a browser.
    public let isEnabled: Bool
    /// Whether the store takes changes one at a time rather than whole replacements.
    public let supportsIncrementalUpdates: Bool

    init(isEnabled: Bool, supportsIncrementalUpdates: Bool) {
        self.isEnabled = isEnabled
        self.supportsIncrementalUpdates = supportsIncrementalUpdates
        super.init()
    }
}

/// The identities a provider registers with AutoFill. A page can't be a provider, so the store
/// is disabled: every change fails with `.storeDisabled`, and it holds no identities.
open class ASCredentialIdentityStore: NSObject, @unchecked Sendable {
    /// Kinds of identity, for a lookup.
    public struct IdentityTypes: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let password = IdentityTypes(rawValue: 1 << 0)
        public static let oneTimeCode = IdentityTypes(rawValue: 1 << 1)
        public static let passkey = IdentityTypes(rawValue: 1 << 2)
    }

    /// The app's store.
    public static let shared = ASCredentialIdentityStore()

    override init() { super.init() }

    private var disabledState: ASCredentialIdentityStoreState {
        ASCredentialIdentityStoreState(isEnabled: false, supportsIncrementalUpdates: false)
    }

    private var disabled: ASCredentialIdentityStoreError { ASCredentialIdentityStoreError(.storeDisabled) }

    open func getState(_ completion: @escaping (ASCredentialIdentityStoreState) -> Void) {
        completion(disabledState)
    }

    open func state() async -> ASCredentialIdentityStoreState { disabledState }

    open func saveCredentialIdentities(_ credentialIdentities: [any ASCredentialIdentity],
                                       completion: ((Bool, (any Error)?) -> Void)?) {
        completion?(false, disabled)
    }

    open func saveCredentialIdentities(_ credentialIdentities: [any ASCredentialIdentity]) async throws {
        throw disabled
    }

    open func removeCredentialIdentities(_ credentialIdentities: [any ASCredentialIdentity],
                                         completion: ((Bool, (any Error)?) -> Void)?) {
        completion?(false, disabled)
    }

    open func removeCredentialIdentities(_ credentialIdentities: [any ASCredentialIdentity]) async throws {
        throw disabled
    }

    open func replaceCredentialIdentities(_ newCredentialIdentities: [any ASCredentialIdentity],
                                          completion: ((Bool, (any Error)?) -> Void)?) {
        completion?(false, disabled)
    }

    open func replaceCredentialIdentities(_ newCredentialIdentities: [any ASCredentialIdentity]) async throws {
        throw disabled
    }

    open func removeAllCredentialIdentities(_ completion: ((Bool, (any Error)?) -> Void)?) {
        completion?(false, disabled)
    }

    open func removeAllCredentialIdentities() async throws {
        throw disabled
    }

    /// The identities registered for `service` (or every service): none on the web.
    open func credentialIdentities(forService service: ASCredentialServiceIdentifier?,
                                   credentialIdentityTypes: IdentityTypes) async -> [any ASCredentialIdentity] {
        []
    }
}

// MARK: - Requests AutoFill hands a provider

/// What AutoFill asks a provider for.
public protocol ASCredentialRequest: NSObjectProtocol {
    var type: ASCredentialRequestType { get }
    var credentialIdentity: any ASCredentialIdentity { get }
}

/// A request for a saved password.
open class ASPasswordCredentialRequest: NSObject, ASCredentialRequest, NSCopying, @unchecked Sendable {
    public let credentialIdentity: any ASCredentialIdentity
    public var type: ASCredentialRequestType { .password }

    public init(credentialIdentity: ASPasswordCredentialIdentity) {
        self.credentialIdentity = credentialIdentity
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// A request for a verification code.
open class ASOneTimeCodeCredentialRequest: NSObject, ASCredentialRequest, NSCopying, @unchecked Sendable {
    public let credentialIdentity: any ASCredentialIdentity
    public var type: ASCredentialRequestType { .oneTimeCode }

    public init(credentialIdentity: ASOneTimeCodeCredentialIdentity) {
        self.credentialIdentity = credentialIdentity
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

// MARK: - Generated passwords and saving

/// A password a provider made up for a new account.
open class ASGeneratedPassword: NSObject, @unchecked Sendable {
    /// How the password was made.
    public struct Kind: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        /// Letters and digits only.
        public static let alphanumeric = Kind("alphanumeric")
        /// Words joined together.
        public static let passphrase = Kind("passphrase")
        /// Letters, digits and symbols.
        public static let strong = Kind("strong")
    }

    public let kind: Kind
    public let value: String

    public init(kind: Kind, value: String) {
        self.kind = kind
        self.value = value
        super.init()
    }

    /// The kind's name for showing.
    public var localizedName: String {
        switch kind {
        case .alphanumeric: "Letters and Numbers"
        case .passphrase: "Passphrase"
        case .strong: "Strong Password"
        default: kind.rawValue
        }
    }
}

/// A password the system asks a provider to save.
open class ASSavePasswordRequest: NSObject, NSSecureCoding, @unchecked Sendable {
    /// What made the system ask.
    public enum Event: Int, Hashable, Sendable {
        /// The person chose to save it.
        case userInitiated = 0
        /// The sign-in form went away after it was filled.
        case formDidDisappear = 1
        /// A generated password was filled in.
        case generatedPasswordFilled = 2
    }

    public let serviceIdentifier: ASCredentialServiceIdentifier
    public let credential: ASPasswordCredential
    /// The name to save the password under.
    public let title: String?
    /// Ties the requests of one sign-in together.
    public let sessionID: String
    public let event: Event
    /// How the password was generated, when it was.
    public let passwordKind: ASGeneratedPassword.Kind?

    public init(serviceIdentifier: ASCredentialServiceIdentifier, credential: ASPasswordCredential, title: String?,
                sessionID: String, event: Event, passwordKind: ASGeneratedPassword.Kind?) {
        self.serviceIdentifier = serviceIdentifier
        self.credential = credential
        self.title = title
        self.sessionID = sessionID
        self.event = event
        self.passwordKind = passwordKind
        super.init()
    }

    public convenience init(serviceIdentifier: ASCredentialServiceIdentifier, credential: ASPasswordCredential, title: String?,
                            sessionID: String, event: Event) {
        self.init(serviceIdentifier: serviceIdentifier, credential: credential, title: title, sessionID: sessionID,
                  event: event, passwordKind: nil)
    }

    public convenience init(serviceIdentifier: ASCredentialServiceIdentifier, credential: ASPasswordCredential,
                            sessionID: String, event: Event, passwordKind: ASGeneratedPassword.Kind?) {
        self.init(serviceIdentifier: serviceIdentifier, credential: credential, title: nil, sessionID: sessionID,
                  event: event, passwordKind: passwordKind)
    }

    public convenience init(serviceIdentifier: ASCredentialServiceIdentifier, credential: ASPasswordCredential,
                            sessionID: String, event: Event) {
        self.init(serviceIdentifier: serviceIdentifier, credential: credential, title: nil, sessionID: sessionID,
                  event: event, passwordKind: nil)
    }

    public static var supportsSecureCoding: Bool { true }

    /// Archives the request: the service, the account and password, the title, session, event
    /// and the kind of generated password.
    open func encode(with coder: NSCoder) {
        _ASArchive.encode(serviceIdentifier.identifier, coder, "serviceIdentifier")
        coder.encode(serviceIdentifier.type.rawValue, forKey: "serviceIdentifierType")
        if let displayName = serviceIdentifier.displayName { _ASArchive.encode(displayName, coder, "serviceDisplayName") }
        _ASArchive.encode(credential.user, coder, "user")
        _ASArchive.encode(credential.password, coder, "password")
        if let title { _ASArchive.encode(title, coder, "title") }
        _ASArchive.encode(sessionID, coder, "sessionID")
        coder.encode(event.rawValue, forKey: "event")
        if let passwordKind { _ASArchive.encode(passwordKind.rawValue, coder, "passwordKind") }
    }

    /// A request rebuilt from its archive (nil when the archive holds none).
    public required init?(coder: NSCoder) {
        guard let identifier = _ASArchive.string(coder, "serviceIdentifier"),
              let user = _ASArchive.string(coder, "user"),
              let password = _ASArchive.string(coder, "password"),
              let sessionID = _ASArchive.string(coder, "sessionID") else { return nil }
        serviceIdentifier = ASCredentialServiceIdentifier(
            identifier: identifier,
            type: ASCredentialServiceIdentifier.IdentifierType(rawValue: coder.decodeInteger(forKey: "serviceIdentifierType")) ?? .domain,
            displayName: _ASArchive.string(coder, "serviceDisplayName"))
        credential = ASPasswordCredential(user: user, password: password)
        title = _ASArchive.string(coder, "title")
        self.sessionID = sessionID
        event = Event(rawValue: coder.decodeInteger(forKey: "event")) ?? .userInitiated
        passwordKind = _ASArchive.string(coder, "passwordKind").map(ASGeneratedPassword.Kind.init(rawValue:))
        super.init()
    }
}
