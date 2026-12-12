// X25519 against RFC 7748, and HPKE against OpenSSL's: messages OpenSSL sealed (base mode, info
// "app info") open here for every KEM, and messages sealed here open here in all four modes.
import Testing
import CryptoKit
import WebFoundation

private func bytes(_ hex: String) -> [UInt8] {
    var out: [UInt8] = []
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        out.append(UInt8(hex[index ..< next], radix: 16)!)
        index = next
    }
    return out
}

private func hex<S: Sequence>(_ data: S) -> String where S.Element == UInt8 {
    let digits = Array("0123456789abcdef")
    return String(data.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0xF)]] })
}

@Suite struct CryptoKitHPKETests {
    static let info = Array("app info".utf8)

    @Test func x25519MatchesRFC7748() throws {
        let key = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: bytes("a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4"))
        let other = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: bytes("e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c"))
        let secret = try key.sharedSecretFromKeyAgreement(with: other)
        #expect(secret.withUnsafeBytes { hex($0) } == "c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552")
        #expect(hex(key.publicKey.rawRepresentation) == "1c9fd88f45606d932a80c71824ae151d15d73e77de38e8e000852e614fae7019")
        let alice = Curve25519.KeyAgreement.PrivateKey(), bob = Curve25519.KeyAgreement.PrivateKey()
        #expect(try alice.sharedSecretFromKeyAgreement(with: bob.publicKey) == bob.sharedSecretFromKeyAgreement(with: alice.publicKey))
        let zero = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: [UInt8](repeating: 0, count: 32))
        #expect(throws: CryptoKitError.self) { try alice.sharedSecretFromKeyAgreement(with: zero) }
    }

    func open<SK: HPKEDiffieHellmanPrivateKey>(_ key: SK, _ suite: HPKE.Ciphersuite, _ blob: String, enc: Int) throws -> String {
        let all = bytes(blob)
        var recipient = try HPKE.Recipient(privateKey: key, ciphersuite: suite, info: Self.info, encapsulatedKey: all[..<enc])
        return String(decoding: try recipient.open(all[enc...]), as: UTF8.self)
    }

    @Test func opensWhatOpenSSLSealed() throws {
        let x1 = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: bytes("50dab5eefe4b1afbe553ecce0ddd67e654db1f2035f54efed043013e404f907a"))
        #expect(try open(x1, .Curve25519_SHA256_ChachaPoly, "d4e1474c677ac9057e489c255d08647f4b4beed180c14e47c5e03fd13b297950dc10727a5443c82aac7504cf60d80cbe1cc158f19bdb84852f", enc: 32) == "hello web")
        let x2 = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: bytes("f8cb64c71697b3d24041f7d807696e96c01bc4ef0d9caf6ae8c87ef98a623c49"))
        let x2Suite = HPKE.Ciphersuite(kem: .Curve25519_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .AES_GCM_128)
        #expect(try open(x2, x2Suite, "029168d41c0f5d8679741804bc49c928a4c9b987b63144b46a74369c7abac112184b1d4c77342bbef5a63067b111ca361ec705fd3e209c1356", enc: 32) == "hello web")
        let p256 = try P256.KeyAgreement.PrivateKey(rawRepresentation: bytes("7a861a219d0033cf3e89de608cfd92c3168e7375b07e82d30ee3a330aa9ad4b7"))
        #expect(try open(p256, .P256_SHA256_AES_GCM_256, "0403efbbacc6e6cf6899aadf08a96d73604b397963c78d49a36115eaa715f275ee103fae463ccbce46f15d2c3e05b3696d2dc1837082317d71c3c076c731d29f401a171fd910c215463cfeb8d30b99427d447f04da16665b9b6a", enc: 65) == "hello web")
        let p384 = try P384.KeyAgreement.PrivateKey(rawRepresentation: bytes("439101944542429552b705829a416f5e2bc032e8c15a5fb29b8d882e1b0f8145941ac088702e6078db27caf377edfbcc"))
        #expect(try open(p384, .P384_SHA384_AES_GCM_256, "04d5caf7543e2126f306ef673ec8e886179063cd0fdaf131339297dbc2340817faf7de31c2f8be74f87db3b7424b0cf38c8c1e18316d2c911dfe7647937bafab998b29156346141391987405b5bebb8de4c85ef10f70cb6a8e23ad980a75505a542d5a43981ff4085b581d1cdb9256d032c2ff49d127a2d4baae", enc: 97) == "hello web")
        let p521 = try P521.KeyAgreement.PrivateKey(rawRepresentation: bytes("0003983b71824b55855ed1f0bdba1b8ff2fba261ce8bf825ed82d512e34330fcb1db79cd9fbea0bcf66ce74081a8ed6a203efc1479279be5cd1f5cfdb81f19c5bca8"))
        #expect(try open(p521, .P521_SHA512_AES_GCM_256, "04006862f7ee1c7291bedbc6b220bc2dde5a08a81a4c3e35f8ba82fb86cba44da99bf43cc4b97a851be00f19bb3f7b31e74f0bf901a0ce136bac3b49a3c16652d7ce5700890c5e9e166649b4b384ec58b0ba2692b0a098cf0be8f2c031e7d4ede57498d7183b41483aa520bca2839a4c018a209e2882a23b7b28a5e4ccb69a7c9342dab8b3512a7c6f712c53785e9e89a19611f9ff52ac7b2e7fdb9424aa", enc: 133) == "hello web")
    }

    @Test func roundTripsInEveryMode() throws {
        let recipientKey = Curve25519.KeyAgreement.PrivateKey(), senderKey = Curve25519.KeyAgreement.PrivateKey()
        let suite = HPKE.Ciphersuite.Curve25519_SHA256_ChachaPoly
        let psk = SymmetricKey(size: .bits256), pskID = Array("id".utf8)

        var base = try HPKE.Sender(recipientKey: recipientKey.publicKey, ciphersuite: suite, info: Self.info)
        let first = try base.seal(Array("one".utf8)), second = try base.seal(Array("two".utf8), authenticating: Array("aad".utf8))
        var open = try HPKE.Recipient(privateKey: recipientKey, ciphersuite: suite, info: Self.info, encapsulatedKey: base.encapsulatedKey)
        let openedFirst = try open.open(first)
        let openedSecond = try open.open(second, authenticating: Array("aad".utf8))
        #expect(openedFirst == Data("one".utf8) && openedSecond == Data("two".utf8))
        #expect(try base.exportSecret(context: Array("ctx".utf8), outputByteCount: 42)
                == open.exportSecret(context: Array("ctx".utf8), outputByteCount: 42))

        var withPSK = try HPKE.Sender(recipientKey: recipientKey.publicKey, ciphersuite: suite, info: Self.info,
                                      presharedKey: psk, presharedKeyIdentifier: pskID)
        var openPSK = try HPKE.Recipient(privateKey: recipientKey, ciphersuite: suite, info: Self.info,
                                         encapsulatedKey: withPSK.encapsulatedKey, presharedKey: psk, presharedKeyIdentifier: pskID)
        let pskSealed = try withPSK.seal(Array("psk".utf8))
        let pskOpened = try openPSK.open(pskSealed)
        #expect(pskOpened == Data("psk".utf8))

        var auth = try HPKE.Sender(recipientKey: recipientKey.publicKey, ciphersuite: suite, info: Self.info, authenticatedBy: senderKey)
        var openAuth = try HPKE.Recipient(privateKey: recipientKey, ciphersuite: suite, info: Self.info,
                                          encapsulatedKey: auth.encapsulatedKey, authenticatedBy: senderKey.publicKey)
        let authSealed = try auth.seal(Array("auth".utf8))
        let authOpened = try openAuth.open(authSealed)
        #expect(authOpened == Data("auth".utf8))

        var both = try HPKE.Sender(recipientKey: recipientKey.publicKey, ciphersuite: suite, info: Self.info, authenticatedBy: senderKey,
                                   presharedKey: psk, presharedKeyIdentifier: pskID)
        var openBoth = try HPKE.Recipient(privateKey: recipientKey, ciphersuite: suite, info: Self.info, encapsulatedKey: both.encapsulatedKey,
                                          authenticatedBy: senderKey.publicKey, presharedKey: psk, presharedKeyIdentifier: pskID)
        let bothSealed = try both.seal(Array("both".utf8))
        let bothOpened = try openBoth.open(bothSealed)
        #expect(bothOpened == Data("both".utf8))

        // The wrong sender key, or a message opened out of order, fails.
        var wrongSender = try HPKE.Recipient(privateKey: recipientKey, ciphersuite: suite, info: Self.info, encapsulatedKey: auth.encapsulatedKey,
                                             authenticatedBy: Curve25519.KeyAgreement.PrivateKey().publicKey)
        let sealed = try auth.seal(Array("again".utf8))
        #expect(throws: (any Error).self) { _ = try wrongSender.open(sealed) }
    }

    @Test func nistSuitesRoundTrip() throws {
        let p256 = P256.KeyAgreement.PrivateKey(), p384 = P384.KeyAgreement.PrivateKey(), p521 = P521.KeyAgreement.PrivateKey()
        var s256 = try HPKE.Sender(recipientKey: p256.publicKey, ciphersuite: .P256_SHA256_AES_GCM_256, info: Self.info)
        var r256 = try HPKE.Recipient(privateKey: p256, ciphersuite: .P256_SHA256_AES_GCM_256, info: Self.info, encapsulatedKey: s256.encapsulatedKey)
        let sealed256 = try s256.seal(Array("p256".utf8))
        let opened256 = try r256.open(sealed256)
        #expect(opened256 == Data("p256".utf8))
        var s384 = try HPKE.Sender(recipientKey: p384.publicKey, ciphersuite: .P384_SHA384_AES_GCM_256, info: Self.info)
        var r384 = try HPKE.Recipient(privateKey: p384, ciphersuite: .P384_SHA384_AES_GCM_256, info: Self.info, encapsulatedKey: s384.encapsulatedKey)
        let sealed384 = try s384.seal(Array("p384".utf8))
        let opened384 = try r384.open(sealed384)
        #expect(opened384 == Data("p384".utf8))
        var s521 = try HPKE.Sender(recipientKey: p521.publicKey, ciphersuite: .P521_SHA512_AES_GCM_256, info: Self.info)
        var r521 = try HPKE.Recipient(privateKey: p521, ciphersuite: .P521_SHA512_AES_GCM_256, info: Self.info, encapsulatedKey: s521.encapsulatedKey)
        let sealed521 = try s521.seal(Array("p521".utf8))
        let opened521 = try r521.open(sealed521)
        #expect(opened521 == Data("p521".utf8))
        #expect(s521.encapsulatedKey.count == 133)
    }

    @Test func refusesInconsistentInputs() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        #expect(throws: HPKE.Errors.inconsistentCiphersuiteAndKey) {
            _ = try HPKE.Sender(recipientKey: key.publicKey, ciphersuite: .P256_SHA256_AES_GCM_256, info: Self.info)
        }
        #expect(throws: HPKE.Errors.inconsistentPSKInputs) {
            _ = try HPKE.Sender(recipientKey: key.publicKey, ciphersuite: .Curve25519_SHA256_ChachaPoly, info: Self.info,
                                presharedKey: SymmetricKey(size: .bits256), presharedKeyIdentifier: [UInt8]())
        }
        let exportOnly = HPKE.Ciphersuite(kem: .Curve25519_HKDF_SHA256, kdf: .HKDF_SHA512, aead: .exportOnly)
        var sender = try HPKE.Sender(recipientKey: key.publicKey, ciphersuite: exportOnly, info: Self.info)
        #expect(throws: HPKE.Errors.exportOnlyMode) { _ = try sender.seal(Array("x".utf8)) }
        let recipient = try HPKE.Recipient(privateKey: key, ciphersuite: exportOnly, info: Self.info, encapsulatedKey: sender.encapsulatedKey)
        #expect(try sender.exportSecret(context: [UInt8](), outputByteCount: 32) == recipient.exportSecret(context: [UInt8](), outputByteCount: 32))
        #expect(HPKE.KEM.allCases.count == 4 && HPKE.AEAD.allCases.count == 4)
    }
}
