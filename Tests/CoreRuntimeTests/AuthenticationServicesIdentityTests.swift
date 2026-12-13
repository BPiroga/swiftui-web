// AuthenticationServices' credential-provider types (Sources/AuthenticationServices/
// CredentialIdentities.swift): service identifiers, password, passkey and verification-code
// identities, the requests AutoFill hands back, generated passwords and save requests, and the
// identity store, which a page can't join and so reports disabled.
import WebFoundation
import Testing
import AuthenticationServices

@Suite struct AuthenticationServicesIdentityTests {
    @Test func identitiesNameTheirServiceAndUser() {
        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain)
        #expect(site.isEqual(ASCredentialServiceIdentifier(identifier: "example.com", type: .domain, displayName: "Example")))
        #expect(!site.isEqual(ASCredentialServiceIdentifier(identifier: "example.com", type: .URL)))
        #expect(ASCredentialServiceIdentifier.IdentifierType(rawValue: 2) == .app)

        let password = ASPasswordCredentialIdentity(serviceIdentifier: site, user: "corey", recordIdentifier: "r1")
        password.rank = 3
        #expect(password.user == "corey" && password.recordIdentifier == "r1" && password.rank == 3)

        let passkey = ASPasskeyCredentialIdentity(relyingPartyIdentifier: "example.com", userName: "corey",
                                                  credentialID: Data([1, 2]), userHandle: Data([3]), recordIdentifier: nil)
        #expect(passkey.serviceIdentifier.identifier == "example.com" && passkey.user == "corey")
        #expect(passkey.credentialID == Data([1, 2]))

        let code = ASOneTimeCodeCredentialIdentity(serviceIdentifier: site, label: "Work", recordIdentifier: nil)
        let identities: [any ASCredentialIdentity] = [password, passkey, code]
        #expect(identities.map(\.user) == ["corey", "corey", "Work"])
        #expect(ASOneTimeCodeCredential(code: "123456").code == "123456")
    }

    @Test func requestsCarryTheirIdentityAndKind() {
        let site = ASCredentialServiceIdentifier(identifier: "https://example.com/login", type: .URL)
        let password = ASPasswordCredentialRequest(credentialIdentity: ASPasswordCredentialIdentity(serviceIdentifier: site, user: "a", recordIdentifier: nil))
        let code = ASOneTimeCodeCredentialRequest(credentialIdentity: ASOneTimeCodeCredentialIdentity(serviceIdentifier: site, label: "b", recordIdentifier: nil))
        #expect(password.type == .password && password.credentialIdentity.user == "a")
        #expect(code.type == .oneTimeCode && code.credentialIdentity.user == "b")
    }

    @Test func generatedPasswordsAndSaveRequests() {
        let generated = ASGeneratedPassword(kind: .passphrase, value: "maple-river-cloud")
        #expect(generated.kind == ASGeneratedPassword.Kind("passphrase"))
        #expect(generated.localizedName == "Passphrase")
        #expect(ASGeneratedPassword.Kind(rawValue: "strong") == .strong)

        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain)
        let credential = ASPasswordCredential(user: "corey", password: generated.value)
        let save = ASSavePasswordRequest(serviceIdentifier: site, credential: credential, sessionID: "s1",
                                         event: .generatedPasswordFilled, passwordKind: generated.kind)
        #expect(save.title == nil && save.passwordKind == .passphrase && save.event == .generatedPasswordFilled)
        let titled = ASSavePasswordRequest(serviceIdentifier: site, credential: credential, title: "Example", sessionID: "s1", event: .userInitiated)
        #expect(titled.title == "Example" && titled.passwordKind == nil)
        #expect(ASSavePasswordRequest.Event(rawValue: 1) == .formDidDisappear)
    }

    @Test func passkeysAndSaveRequestsArchiveSecurely() throws {
        #if os(WASI)
        func acceptsSecureCoding<T: WebFoundation.NSSecureCoding>(_ value: T) -> Bool { T.supportsSecureCoding }
        #else
        func acceptsSecureCoding<T: NSSecureCoding>(_ value: T) -> Bool { T.supportsSecureCoding }
        #endif
        let passkey = ASPasskeyCredentialIdentity(relyingPartyIdentifier: "example.com", userName: "corey",
                                                  credentialID: Data([1, 2, 250]), userHandle: Data([3]), recordIdentifier: "r9")
        passkey.rank = 2
        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain, displayName: "Example")
        let save = ASSavePasswordRequest(serviceIdentifier: site, credential: ASPasswordCredential(user: "corey", password: "maple-river"),
                                         title: "Example", sessionID: "s1", event: .generatedPasswordFilled, passwordKind: .passphrase)
        #expect(acceptsSecureCoding(passkey) && acceptsSecureCoding(save))
        #if os(WASI)
        #expect(ASPasskeyCredentialIdentity(coder: WebFoundation.NSCoder()) == nil)
        #expect(ASSavePasswordRequest(coder: WebFoundation.NSCoder()) == nil)
        #else
        func roundTrip<T: NSSecureCoding>(_ value: T) throws -> T? {
            let archiver = NSKeyedArchiver(requiringSecureCoding: true)
            value.encode(with: archiver)
            archiver.finishEncoding()
            return T(coder: try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData))
        }
        let passkeyCopy = try #require(try roundTrip(passkey))
        #expect(passkeyCopy.relyingPartyIdentifier == "example.com" && passkeyCopy.userName == "corey")
        #expect(passkeyCopy.credentialID == Data([1, 2, 250]) && passkeyCopy.userHandle == Data([3]))
        #expect(passkeyCopy.recordIdentifier == "r9" && passkeyCopy.rank == 2)

        let saveCopy = try #require(try roundTrip(save))
        #expect(saveCopy.serviceIdentifier.identifier == "example.com" && saveCopy.serviceIdentifier.type == .domain)
        #expect(saveCopy.serviceIdentifier.displayName == "Example")
        #expect(saveCopy.credential.user == "corey" && saveCopy.credential.password == "maple-river")
        #expect(saveCopy.title == "Example" && saveCopy.sessionID == "s1")
        #expect(saveCopy.event == .generatedPasswordFilled && saveCopy.passwordKind == .passphrase)
        #endif
    }

    @Test func theStoreIsDisabledOnTheWeb() async throws {
        let store = ASCredentialIdentityStore.shared
        let state = await store.state()
        #expect(!state.isEnabled && !state.supportsIncrementalUpdates)

        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain)
        await #expect(throws: ASCredentialIdentityStoreError.self) {
            try await store.saveCredentialIdentities([ASPasswordCredentialIdentity(serviceIdentifier: site, user: "a", recordIdentifier: nil)])
        }
        await #expect(throws: ASCredentialIdentityStoreError.self) { try await store.removeAllCredentialIdentities() }

        var saved: Bool?
        var failure: (any Error)?
        store.replaceCredentialIdentities([]) { ok, error in saved = ok; failure = error }
        #expect(saved == false)
        #expect((failure as? ASCredentialIdentityStoreError)?.code == .storeDisabled)

        let found = await store.credentialIdentities(forService: nil, credentialIdentityTypes: [.password, .passkey, .oneTimeCode])
        #expect(found.isEmpty)
    }
}
