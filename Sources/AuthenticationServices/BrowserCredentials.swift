// Two sides of AuthenticationServices a page only ever plays on paper: the web browser passkey
// interfaces (a browser app asking the system for the passkeys it may offer a site, and making
// requests from the site's client data) and an identity provider's single sign-on extension (the
// request it is handed and the ways it answers). A page is itself inside a browser, which keeps
// its passkeys to itself, so the manager lists none and is never authorized; and no single
// sign-on extension runs in a page, so its requests are only ever made by tests or hosts, which
// read back how the extension answered.
import WebFoundation
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps HTTPURLResponse here
#endif

// MARK: - Web browser passkeys

/// A passkey the system offers a browser for a site, as the browser shows it in its own list.
open class ASAuthorizationWebBrowserPlatformPublicKeyCredential: NSObject, @unchecked Sendable {
    public let name: String
    public let customTitle: String?
    public let relyingParty: String
    public let credentialID: Data
    public let userHandle: Data
    /// The credential manager that keeps the passkey.
    public let providerName: String

    package init(name: String, customTitle: String?, relyingParty: String, credentialID: Data, userHandle: Data, providerName: String) {
        self.name = name
        self.customTitle = customTitle
        self.relyingParty = relyingParty
        self.credentialID = credentialID
        self.userHandle = userHandle
        self.providerName = providerName
        super.init()
    }
}

/// Lets a browser app list the passkeys the system keeps for a site, once the person allows it.
/// A page has no such access, so it lists none and its request is denied.
open class ASAuthorizationWebBrowserPublicKeyCredentialManager: NSObject, @unchecked Sendable {
    /// Whether the person let the browser see their passkeys.
    public enum AuthorizationState: Int, Hashable, Sendable {
        case authorized = 0
        case denied = 1
        case notDetermined = 2
    }

    private let lock = NSLock()
    private var _state = AuthorizationState.notDetermined

    public override init() { super.init() }

    /// Whether the device has passkeys set up (a page can't tell, so false).
    public class var isDeviceConfiguredForPasskeys: Bool { false }

    open var authorizationStateForPlatformCredentials: AuthorizationState { lock.withLock { _state } }

    /// Asks the person to let the browser see their passkeys; denied on the web.
    open func requestAuthorizationForPublicKeyCredentials(_ completionHandler: @escaping (AuthorizationState) -> Void) {
        lock.withLock { _state = .denied }
        completionHandler(.denied)
    }
    open func requestAuthorizationForPublicKeyCredentials() async -> AuthorizationState {
        lock.withLock { _state = .denied }
        return .denied
    }

    /// The passkeys for a site; none, as a page may not list them.
    open func platformCredentials(forRelyingParty relyingParty: String,
                                  completionHandler: @escaping ([ASAuthorizationWebBrowserPlatformPublicKeyCredential]) -> Void) {
        completionHandler([])
    }
    open func platformCredentials(forRelyingParty relyingParty: String) async -> [ASAuthorizationWebBrowserPlatformPublicKeyCredential] { [] }
}

/// A passkey provider a browser makes requests from with its own client data.
public protocol ASAuthorizationWebBrowserPlatformPublicKeyCredentialProvider: NSObjectProtocol {
    func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data,
                                             requestStyle: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.RequestStyle) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest
}

/// A browser's passkey sign-in: whether it offers signing in with a phone nearby.
public protocol ASAuthorizationWebBrowserPlatformPublicKeyCredentialAssertionRequest: NSObjectProtocol {
    var shouldShowHybridTransport: Bool { get set }
}

/// A browser's passkey registration: the passkeys the site already has, and the phone option.
public protocol ASAuthorizationWebBrowserPlatformPublicKeyCredentialRegistrationRequest: NSObjectProtocol {
    var excludedCredentials: [ASAuthorizationPlatformPublicKeyCredentialDescriptor]? { get set }
    var shouldShowHybridTransport: Bool { get set }
}

/// A security-key provider a browser makes requests from with its own client data.
public protocol ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialProvider: NSObjectProtocol {
    func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, displayName: String, name: String,
                                             userID: Data) -> ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest
}

/// A browser's security-key sign-in, with the client data it signs.
public protocol ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialAssertionRequest: NSObjectProtocol {
    var clientData: ASPublicKeyCredentialClientData { get }
}

/// A browser's security-key registration, with the client data it signs.
public protocol ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialRegistrationRequest: NSObjectProtocol {
    var clientData: ASPublicKeyCredentialClientData { get }
}

extension ASAuthorizationPlatformPublicKeyCredentialProvider: ASAuthorizationWebBrowserPlatformPublicKeyCredentialProvider {}
extension ASAuthorizationPlatformPublicKeyCredentialAssertionRequest: ASAuthorizationWebBrowserPlatformPublicKeyCredentialAssertionRequest {}
extension ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest: ASAuthorizationWebBrowserPlatformPublicKeyCredentialRegistrationRequest {}
extension ASAuthorizationSecurityKeyPublicKeyCredentialProvider: ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialProvider {}

extension ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest: ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialAssertionRequest {
    /// The client data the request was made from, or the relying party's own for a request made from a challenge.
    public var clientData: ASPublicKeyCredentialClientData {
        _clientData ?? ASPublicKeyCredentialClientData(challenge: challenge, origin: "https://\(relyingPartyIdentifier)")
    }
}

extension ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest: ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialRegistrationRequest {
    /// The client data the request was made from, or the relying party's own for a request made from a challenge.
    public var clientData: ASPublicKeyCredentialClientData {
        _clientData ?? ASPublicKeyCredentialClientData(challenge: challenge, origin: "https://\(relyingPartyIdentifier)")
    }
}

// MARK: - Single sign-on extensions

/// What a single sign-on extension hands back for a request it answers with a result.
open class ASAuthorizationProviderExtensionAuthorizationResult: NSObject, @unchecked Sendable {
    /// Headers for the original request to carry.
    open var httpAuthorizationHeaders: [String: String]?
    /// A response to return in place of the original request's.
    open var httpResponse: HTTPURLResponse?
    open var httpBody: Data?

    public init(httpAuthorizationHeaders: [String: String]) {
        self.httpAuthorizationHeaders = httpAuthorizationHeaders
        super.init()
    }

    public init(httpResponse: HTTPURLResponse, httpBody: Data?) {
        self.httpResponse = httpResponse
        self.httpBody = httpBody
        super.init()
    }
}

/// A request handed to an identity provider's single sign-on extension.
open class ASAuthorizationProviderExtensionAuthorizationRequest: NSObject, @unchecked Sendable {
    /// How the extension ended the request.
    package enum Answer {
        case notHandled
        case canceled
        case completed
        case headers([String: String])
        case response(HTTPURLResponse, Data?)
        case result(ASAuthorizationProviderExtensionAuthorizationResult)
        case failed(any Error)
    }

    public let url: URL
    public let requestedOperation: ASAuthorizationProviderAuthorizationOperation
    public let httpHeaders: [String: String]
    public let httpBody: Data
    public let realm: String
    public let extensionData: [AnyHashable: Any]
    public let callerBundleIdentifier: String
    public let callerTeamIdentifier: String
    public let localizedCallerDisplayName: String
    public let authorizationOptions: [AnyHashable: Any]
    public let isCallerManaged: Bool
    public let isUserInterfaceEnabled: Bool

    private let lock = NSLock()
    private var _answer: Answer?

    package init(url: URL, requestedOperation: ASAuthorizationProviderAuthorizationOperation = .directRequest,
                 httpHeaders: [String: String] = [:], httpBody: Data = Data(), realm: String = "",
                 extensionData: [AnyHashable: Any] = [:], callerBundleIdentifier: String = "", callerTeamIdentifier: String = "",
                 localizedCallerDisplayName: String = "", authorizationOptions: [AnyHashable: Any] = [:],
                 isCallerManaged: Bool = false, isUserInterfaceEnabled: Bool = true) {
        self.url = url
        self.requestedOperation = requestedOperation
        self.httpHeaders = httpHeaders
        self.httpBody = httpBody
        self.realm = realm
        self.extensionData = extensionData
        self.callerBundleIdentifier = callerBundleIdentifier
        self.callerTeamIdentifier = callerTeamIdentifier
        self.localizedCallerDisplayName = localizedCallerDisplayName
        self.authorizationOptions = authorizationOptions
        self.isCallerManaged = isCallerManaged
        self.isUserInterfaceEnabled = isUserInterfaceEnabled
        super.init()
    }

    /// The Platform SSO login manager for this request. The browser has no device or user
    /// registration with an identity provider, so there is none and callers take their
    /// unsupported branch.
    public var loginManager: ASAuthorizationProviderExtensionLoginManager? { nil }

    /// How the extension answered, if it has.
    package var answer: Answer? { lock.withLock { _answer } }

    private func record(_ answer: Answer) { lock.withLock { _answer = answer } }

    /// The extension leaves the request to go on as it was.
    open func doNotHandle() { record(.notHandled) }
    /// The extension ends the request.
    open func cancel() { record(.canceled) }
    /// The extension handled the request with nothing to add.
    open func complete() { record(.completed) }
    /// The original request goes on with these headers added.
    open func complete(httpAuthorizationHeaders: [String: String]) { record(.headers(httpAuthorizationHeaders)) }
    /// The caller gets this response in place of the original request's.
    open func complete(httpResponse: HTTPURLResponse, httpBody: Data?) { record(.response(httpResponse, httpBody)) }
    /// The extension answers with a result.
    open func complete(authorizationResult: ASAuthorizationProviderExtensionAuthorizationResult) { record(.result(authorizationResult)) }
    /// The request failed.
    open func complete(error: any Error) { record(.failed(error)) }

    /// Shows the extension's interface; fails on the web, where the extension has no window.
    open func presentAuthorizationViewController(completion: @escaping (Bool, (any Error)?) -> Void) {
        completion(false, ASAuthorizationError(.notHandled))
    }
    open func presentAuthorizationViewController() async throws -> Bool {
        throw ASAuthorizationError(.notHandled)
    }
}

/// Platform SSO's view of the device's and user's registration with an identity provider. The
/// system hands one out only where Platform SSO is set up, which a browser never is.
open class ASAuthorizationProviderExtensionLoginManager: NSObject, @unchecked Sendable {
    /// Whether the device has registered with the identity provider.
    open var isDeviceRegistered: Bool { false }
    /// Whether the current user has registered with the identity provider.
    open var isUserRegistered: Bool { false }
    /// The token the identity provider issued for registration, if any.
    open var registrationToken: String? { nil }
    /// The extension's own data, set by its configuration profile.
    open var extensionData: [AnyHashable: Any] { [:] }
}

/// What a single sign-on extension's principal class does with the requests it is handed.
public protocol ASAuthorizationProviderExtensionAuthorizationRequestHandler: NSObjectProtocol {
    func beginAuthorization(with request: ASAuthorizationProviderExtensionAuthorizationRequest)
    func cancelAuthorization(with request: ASAuthorizationProviderExtensionAuthorizationRequest)
}

extension ASAuthorizationProviderExtensionAuthorizationRequestHandler {
    public func cancelAuthorization(with request: ASAuthorizationProviderExtensionAuthorizationRequest) {}
}
