// AuthenticationServices' web browser passkey interfaces and single sign-on extension requests
// (Sources/AuthenticationServices/BrowserCredentials.swift): a page lists no passkeys and is
// never authorized, browser requests keep the client data they were made from, and a single
// sign-on request records how its extension answered.
import WebFoundation
import Testing
import AuthenticationServices
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps HTTPURLResponse here
#endif

/// A single sign-on extension that adds a bearer header to every request.
private final class BearerExtension: NSObject, ASAuthorizationProviderExtensionAuthorizationRequestHandler {
    func beginAuthorization(with request: ASAuthorizationProviderExtensionAuthorizationRequest) {
        request.complete(httpAuthorizationHeaders: ["Authorization": "Bearer t0ken"])
    }
}

@Suite struct AuthenticationServicesBrowserTests {
    @Test func aPageListsNoPasskeysAndIsDenied() async {
        let manager = ASAuthorizationWebBrowserPublicKeyCredentialManager()
        #expect(manager.authorizationStateForPlatformCredentials == .notDetermined)
        #expect(!ASAuthorizationWebBrowserPublicKeyCredentialManager.isDeviceConfiguredForPasskeys)
        #expect(await manager.requestAuthorizationForPublicKeyCredentials() == .denied)
        #expect(manager.authorizationStateForPlatformCredentials == .denied)
        #expect(await manager.platformCredentials(forRelyingParty: "example.com").isEmpty)
        #expect(ASAuthorizationWebBrowserPublicKeyCredentialManager.AuthorizationState(rawValue: 2) == .notDetermined)
    }

    @Test func browserRequestsKeepTheirClientData() {
        let clientData = ASPublicKeyCredentialClientData(challenge: Data([7]), origin: "https://example.com")
        let passkeys: any ASAuthorizationWebBrowserPlatformPublicKeyCredentialProvider =
            ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
        let assertion = passkeys.createCredentialAssertionRequest(clientData: clientData)
        #expect(assertion.challenge == Data([7]) && assertion.shouldShowHybridTransport)
        let registration = passkeys.createCredentialRegistrationRequest(clientData: clientData, name: "corey", userID: Data([1]))
        registration.shouldShowHybridTransport = false
        let browserRegistration: any ASAuthorizationWebBrowserPlatformPublicKeyCredentialRegistrationRequest = registration
        #expect(browserRegistration.excludedCredentials == nil && !browserRegistration.shouldShowHybridTransport)

        let keys: any ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialProvider =
            ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
        #expect(keys.createCredentialAssertionRequest(clientData: clientData).clientData === clientData)
        let keyRegistration = keys.createCredentialRegistrationRequest(clientData: clientData, displayName: "Corey", name: "corey", userID: Data([1]))
        #expect(keyRegistration.clientData === clientData)

        let plain = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
            .createCredentialAssertionRequest(challenge: Data([8]))
        #expect(plain.clientData.challenge == Data([8]) && plain.clientData.origin == "https://example.com")
    }

    @Test func singleSignOnRequestsRecordTheExtensionsAnswer() async throws {
        let url = try #require(URL(string: "https://login.example.com/authorize"))
        let request = ASAuthorizationProviderExtensionAuthorizationRequest(url: url, realm: "EXAMPLE.COM", callerBundleIdentifier: "com.example.app")
        #expect(request.requestedOperation == .directRequest && request.realm == "EXAMPLE.COM" && request.isUserInterfaceEnabled)
        #expect(request.loginManager == nil)   // no Platform SSO registration in a browser
        let hasPlatformSSO: (ASAuthorizationProviderExtensionAuthorizationRequest) -> Bool = { $0.loginManager?.isDeviceRegistered ?? false }
        #expect(!hasPlatformSSO(request))

        BearerExtension().beginAuthorization(with: request)
        guard case let .headers(headers)? = request.answer else { Issue.record("no headers"); return }
        #expect(headers["Authorization"] == "Bearer t0ken")

        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let result = ASAuthorizationProviderExtensionAuthorizationResult(httpResponse: response, httpBody: Data([1]))
        request.complete(authorizationResult: result)
        guard case let .result(answered)? = request.answer else { Issue.record("no result"); return }
        #expect(answered.httpResponse?.statusCode == 200 && answered.httpAuthorizationHeaders == nil)

        BearerExtension().cancelAuthorization(with: request)
        request.doNotHandle()
        guard case .notHandled? = request.answer else { Issue.record("still handled"); return }
        await #expect(throws: ASAuthorizationError.self) { _ = try await request.presentAuthorizationViewController() }
    }
}
