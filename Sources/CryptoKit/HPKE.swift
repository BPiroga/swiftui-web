// Hybrid Public Key Encryption (RFC 9180), as Apple's `HPKE`: a sender encapsulates a key to a
// recipient's public key and seals messages with it; the recipient opens them with the private key.
// The base, PSK, auth and auth-PSK modes; DHKEM over P-256, P-384, P-521 and X25519; HKDF-SHA256,
// -SHA384 and -SHA512; AES-128-GCM, AES-256-GCM, ChaCha20-Poly1305 and export-only. Messages a
// sender here seals open in OpenSSL's HPKE and the reverse.

/// A public key a sender can encapsulate to.
public protocol HPKEDiffieHellmanPublicKey: Sendable {
    /// The private key type of the sender's one-time key.
    associatedtype EphemeralPrivateKey: HPKEDiffieHellmanPrivateKeyGeneration where EphemeralPrivateKey.PublicKey == Self
    /// A key from its encoding for a KEM: X9.63 for the NIST curves, raw for X25519.
    init<D: Sequence>(_ serialization: D, kem: HPKE.KEM) throws where D.Element == UInt8
    /// The key's encoding for a KEM; throws when the key's curve is not the KEM's.
    func hpkeRepresentation(kem: HPKE.KEM) throws -> Data
}

/// A private key a recipient opens with, or a sender authenticates with.
public protocol HPKEDiffieHellmanPrivateKey: Sendable {
    associatedtype PublicKey: HPKEDiffieHellmanPublicKey
    var publicKey: PublicKey { get }
    func sharedSecretFromKeyAgreement(with publicKeyShare: PublicKey) throws -> SharedSecret
}

/// A private key HPKE can make at random for a sender's one-time key.
public protocol HPKEDiffieHellmanPrivateKeyGeneration: HPKEDiffieHellmanPrivateKey {
    init()
}

/// Hybrid Public Key Encryption.
public enum HPKE {
    /// The errors HPKE throws.
    public enum Errors: Error, Equatable, Sendable {
        case inconsistentParameters
        case inconsistentCiphersuiteAndKey
        case exportOnlyMode
        case inconsistentPSKInputs
        case expectedPSK
        case unexpectedPSK
        case outOfRangeSequenceNumber
        case ciphertextTooShort
    }

    /// The key encapsulation mechanisms.
    public enum KEM: CaseIterable, Hashable, Sendable {
        case P256_HKDF_SHA256
        case P384_HKDF_SHA384
        case P521_HKDF_SHA512
        case Curve25519_HKDF_SHA256

        var identifier: UInt16 {
            switch self {
            case .P256_HKDF_SHA256: 0x0010
            case .P384_HKDF_SHA384: 0x0011
            case .P521_HKDF_SHA512: 0x0012
            case .Curve25519_HKDF_SHA256: 0x0020
            }
        }
        /// The length of the KEM's shared secret.
        var secretByteCount: Int {
            switch self {
            case .P256_HKDF_SHA256, .Curve25519_HKDF_SHA256: 32
            case .P384_HKDF_SHA384: 48
            case .P521_HKDF_SHA512: 64
            }
        }
        /// The length of an encapsulated key.
        var encapsulatedKeyByteCount: Int {
            switch self {
            case .P256_HKDF_SHA256: 65
            case .P384_HKDF_SHA384: 97
            case .P521_HKDF_SHA512: 133
            case .Curve25519_HKDF_SHA256: 32
            }
        }
        var kdf: KDF {
            switch self {
            case .P256_HKDF_SHA256, .Curve25519_HKDF_SHA256: .HKDF_SHA256
            case .P384_HKDF_SHA384: .HKDF_SHA384
            case .P521_HKDF_SHA512: .HKDF_SHA512
            }
        }
    }

    /// The key derivation functions.
    public enum KDF: CaseIterable, Hashable, Sendable {
        case HKDF_SHA256
        case HKDF_SHA384
        case HKDF_SHA512

        var identifier: UInt16 {
            switch self {
            case .HKDF_SHA256: 0x0001
            case .HKDF_SHA384: 0x0002
            case .HKDF_SHA512: 0x0003
            }
        }
        var hashByteCount: Int {
            switch self {
            case .HKDF_SHA256: 32
            case .HKDF_SHA384: 48
            case .HKDF_SHA512: 64
            }
        }

        func extract(salt: [UInt8], inputKeyMaterial: [UInt8]) -> [UInt8] {
            let key = SymmetricKey(data: salt.isEmpty ? [UInt8](repeating: 0, count: hashByteCount) : salt)
            switch self {
            case .HKDF_SHA256: return Array(HMAC<SHA256>.authenticationCode(for: inputKeyMaterial, using: key))
            case .HKDF_SHA384: return Array(HMAC<SHA384>.authenticationCode(for: inputKeyMaterial, using: key))
            case .HKDF_SHA512: return Array(HMAC<SHA512>.authenticationCode(for: inputKeyMaterial, using: key))
            }
        }

        func expand(pseudoRandomKey: [UInt8], info: [UInt8], outputByteCount: Int) -> [UInt8] {
            let key: SymmetricKey
            switch self {
            case .HKDF_SHA256: key = HKDF<SHA256>.expand(pseudoRandomKey: pseudoRandomKey, info: info, outputByteCount: outputByteCount)
            case .HKDF_SHA384: key = HKDF<SHA384>.expand(pseudoRandomKey: pseudoRandomKey, info: info, outputByteCount: outputByteCount)
            case .HKDF_SHA512: key = HKDF<SHA512>.expand(pseudoRandomKey: pseudoRandomKey, info: info, outputByteCount: outputByteCount)
            }
            return key.withUnsafeBytes { Array($0) }
        }

        /// RFC 9180's LabeledExtract.
        func labeledExtract(suite: [UInt8], salt: [UInt8], label: String, inputKeyMaterial: [UInt8]) -> [UInt8] {
            extract(salt: salt, inputKeyMaterial: Array("HPKE-v1".utf8) + suite + Array(label.utf8) + inputKeyMaterial)
        }

        /// RFC 9180's LabeledExpand.
        func labeledExpand(suite: [UInt8], pseudoRandomKey: [UInt8], label: String, info: [UInt8], outputByteCount: Int) -> [UInt8] {
            let labeled = HPKE.bigEndian(UInt16(outputByteCount)) + Array("HPKE-v1".utf8) + suite + Array(label.utf8) + info
            return expand(pseudoRandomKey: pseudoRandomKey, info: labeled, outputByteCount: outputByteCount)
        }
    }

    /// The authenticated encryption algorithms; `exportOnly` derives secrets and seals nothing.
    public enum AEAD: CaseIterable, Hashable, Sendable {
        case AES_GCM_128
        case AES_GCM_256
        case chaChaPoly
        case exportOnly

        var identifier: UInt16 {
            switch self {
            case .AES_GCM_128: 0x0001
            case .AES_GCM_256: 0x0002
            case .chaChaPoly: 0x0003
            case .exportOnly: 0xFFFF
            }
        }
        var keyByteCount: Int {
            switch self {
            case .AES_GCM_128: 16
            case .AES_GCM_256, .chaChaPoly: 32
            case .exportOnly: 0
            }
        }
        var nonceByteCount: Int { self == .exportOnly ? 0 : 12 }
        var tagByteCount: Int { 16 }

        func seal(_ message: [UInt8], key: [UInt8], nonce: [UInt8], authenticating aad: [UInt8]) throws -> Data {
            let key = SymmetricKey(data: key)
            switch self {
            case .AES_GCM_128, .AES_GCM_256:
                let box = try AES.GCM.seal(message, using: key, nonce: AES.GCM.Nonce(data: nonce), authenticating: aad)
                return box.ciphertext + box.tag
            case .chaChaPoly:
                let box = try ChaChaPoly.seal(message, using: key, nonce: ChaChaPoly.Nonce(data: nonce), authenticating: aad)
                return box.ciphertext + box.tag
            case .exportOnly:
                throw Errors.exportOnlyMode
            }
        }

        func open(_ ciphertext: [UInt8], key: [UInt8], nonce: [UInt8], authenticating aad: [UInt8]) throws -> Data {
            guard self != .exportOnly else { throw Errors.exportOnlyMode }
            guard ciphertext.count >= tagByteCount else { throw Errors.ciphertextTooShort }
            let split = ciphertext.count - tagByteCount
            let body = ciphertext[..<split], tag = ciphertext[split...]
            let key = SymmetricKey(data: key)
            switch self {
            case .AES_GCM_128, .AES_GCM_256:
                let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: body, tag: tag)
                return try AES.GCM.open(box, using: key, authenticating: aad)
            default:
                let box = try ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: nonce), ciphertext: body, tag: tag)
                return try ChaChaPoly.open(box, using: key, authenticating: aad)
            }
        }
    }

    /// A KEM, a KDF and an AEAD that sender and recipient agree on.
    public struct Ciphersuite: Hashable, Sendable {
        public let kem: KEM
        public let kdf: KDF
        public let aead: AEAD

        public init(kem: KEM, kdf: KDF, aead: AEAD) {
            self.kem = kem
            self.kdf = kdf
            self.aead = aead
        }

        public static let P256_SHA256_AES_GCM_256 = Ciphersuite(kem: .P256_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .AES_GCM_256)
        public static let P384_SHA384_AES_GCM_256 = Ciphersuite(kem: .P384_HKDF_SHA384, kdf: .HKDF_SHA384, aead: .AES_GCM_256)
        public static let P521_SHA512_AES_GCM_256 = Ciphersuite(kem: .P521_HKDF_SHA512, kdf: .HKDF_SHA512, aead: .AES_GCM_256)
        public static let Curve25519_SHA256_ChachaPoly = Ciphersuite(kem: .Curve25519_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .chaChaPoly)

        var identifier: [UInt8] {
            Array("HPKE".utf8) + HPKE.bigEndian(kem.identifier) + HPKE.bigEndian(kdf.identifier) + HPKE.bigEndian(aead.identifier)
        }
    }

    /// The four ways a sender's key is bound to the recipient's.
    public enum Mode: UInt8, Hashable, Sendable {
        case base = 0x00
        case psk = 0x01
        case auth = 0x02
        case auth_psk = 0x03
    }

    static func bigEndian(_ value: UInt16) -> [UInt8] { [UInt8(value >> 8), UInt8(value & 0xFF)] }

    // MARK: DHKEM

    /// RFC 9180's ExtractAndExpand over the KEM's own hash.
    static func kemSharedSecret(kem: KEM, dh: [UInt8], context: [UInt8]) -> [UInt8] {
        let suite = Array("KEM".utf8) + bigEndian(kem.identifier)
        let prk = kem.kdf.labeledExtract(suite: suite, salt: [], label: "eae_prk", inputKeyMaterial: dh)
        return kem.kdf.labeledExpand(suite: suite, pseudoRandomKey: prk, label: "shared_secret", info: context,
                                     outputByteCount: kem.secretByteCount)
    }

    static func secretBytes(_ secret: SharedSecret) -> [UInt8] { secret.withUnsafeBytes { Array($0) } }

    // MARK: Key schedule

    /// The keys a context seals or opens with, and where it is in its sequence.
    struct Context: Sendable {
        let suite: Ciphersuite
        let key: [UInt8]
        let baseNonce: [UInt8]
        let exporterSecret: [UInt8]
        var sequenceNumber: UInt64 = 0

        init(suite: Ciphersuite, mode: Mode, sharedSecret: [UInt8], info: [UInt8], psk: [UInt8], pskID: [UInt8]) throws {
            guard psk.isEmpty == pskID.isEmpty else { throw Errors.inconsistentPSKInputs }
            switch mode {
            case .base, .auth: guard psk.isEmpty else { throw Errors.unexpectedPSK }
            case .psk, .auth_psk: guard !psk.isEmpty else { throw Errors.expectedPSK }
            }
            self.suite = suite
            let id = suite.identifier, kdf = suite.kdf
            let pskIDHash = kdf.labeledExtract(suite: id, salt: [], label: "psk_id_hash", inputKeyMaterial: pskID)
            let infoHash = kdf.labeledExtract(suite: id, salt: [], label: "info_hash", inputKeyMaterial: info)
            let context = [mode.rawValue] + pskIDHash + infoHash
            let secret = kdf.labeledExtract(suite: id, salt: sharedSecret, label: "secret", inputKeyMaterial: psk)
            // An export-only suite has no key or nonce.
            let sealing = suite.aead != .exportOnly
            key = sealing ? kdf.labeledExpand(suite: id, pseudoRandomKey: secret, label: "key", info: context,
                                              outputByteCount: suite.aead.keyByteCount) : []
            baseNonce = sealing ? kdf.labeledExpand(suite: id, pseudoRandomKey: secret, label: "base_nonce", info: context,
                                                    outputByteCount: suite.aead.nonceByteCount) : []
            exporterSecret = kdf.labeledExpand(suite: id, pseudoRandomKey: secret, label: "exp", info: context,
                                               outputByteCount: kdf.hashByteCount)
        }

        func nonce() -> [UInt8] {
            var nonce = baseNonce
            for index in 0 ..< 8 {
                nonce[nonce.count - 1 - index] ^= UInt8(truncatingIfNeeded: sequenceNumber >> (8 * UInt64(index)))
            }
            return nonce
        }

        mutating func advance() throws {
            guard sequenceNumber < UInt64.max else { throw Errors.outOfRangeSequenceNumber }
            sequenceNumber += 1
        }

        mutating func seal(_ message: [UInt8], authenticating aad: [UInt8]) throws -> Data {
            guard suite.aead != .exportOnly else { throw Errors.exportOnlyMode }
            guard sequenceNumber < UInt64.max else { throw Errors.outOfRangeSequenceNumber }
            let sealed = try suite.aead.seal(message, key: key, nonce: nonce(), authenticating: aad)
            try advance()
            return sealed
        }

        mutating func open(_ ciphertext: [UInt8], authenticating aad: [UInt8]) throws -> Data {
            guard suite.aead != .exportOnly else { throw Errors.exportOnlyMode }
            guard sequenceNumber < UInt64.max else { throw Errors.outOfRangeSequenceNumber }
            let opened = try suite.aead.open(ciphertext, key: key, nonce: nonce(), authenticating: aad)
            try advance()
            return opened
        }

        func exportSecret(context: [UInt8], outputByteCount: Int) throws -> SymmetricKey {
            guard outputByteCount <= 255 * suite.kdf.hashByteCount else { throw Errors.inconsistentParameters }
            return SymmetricKey(data: suite.kdf.labeledExpand(suite: suite.identifier, pseudoRandomKey: exporterSecret, label: "sec",
                                                              info: context, outputByteCount: outputByteCount))
        }
    }

    // MARK: Sender

    /// Seals messages to a recipient's public key.
    public struct Sender: Sendable {
        var context: Context
        /// The key the recipient needs to open the messages: send it along with them.
        public let encapsulatedKey: Data
        /// The mode the sender was set up in.
        public let mode: Mode

        init<PK: HPKEDiffieHellmanPublicKey>(recipientKey: PK, ciphersuite: Ciphersuite, info: [UInt8], mode: Mode,
                                             psk: [UInt8], pskID: [UInt8],
                                             authenticate: ((PK) throws -> ([UInt8], [UInt8]))?) throws {
            let kem = ciphersuite.kem
            let recipient = try Array(recipientKey.hpkeRepresentation(kem: kem))
            let ephemeral = PK.EphemeralPrivateKey()
            let encapsulated = try Array(ephemeral.publicKey.hpkeRepresentation(kem: kem))
            var dh = HPKE.secretBytes(try ephemeral.sharedSecretFromKeyAgreement(with: recipientKey))
            var kemContext = encapsulated + recipient
            if let authenticate {
                let (senderDH, senderKey) = try authenticate(recipientKey)
                dh += senderDH
                kemContext += senderKey
            }
            let shared = HPKE.kemSharedSecret(kem: kem, dh: dh, context: kemContext)
            context = try Context(suite: ciphersuite, mode: mode, sharedSecret: shared, info: info, psk: psk, pskID: pskID)
            encapsulatedKey = Data(encapsulated)
            self.mode = mode
        }

        /// A sender in base mode: anyone with the recipient's public key could have sent the messages.
        public init<PK: HPKEDiffieHellmanPublicKey, Info: Sequence>(recipientKey: PK, ciphersuite: Ciphersuite, info: Info) throws
        where Info.Element == UInt8 {
            try self.init(recipientKey: recipientKey, ciphersuite: ciphersuite, info: Array(info), mode: .base, psk: [], pskID: [],
                          authenticate: nil)
        }

        /// A sender in PSK mode: only someone who holds the preshared key could have sent the messages.
        public init<PK: HPKEDiffieHellmanPublicKey, Info: Sequence, ID: Sequence>(
            recipientKey: PK, ciphersuite: Ciphersuite, info: Info, presharedKey psk: SymmetricKey, presharedKeyIdentifier pskID: ID
        ) throws where Info.Element == UInt8, ID.Element == UInt8 {
            try self.init(recipientKey: recipientKey, ciphersuite: ciphersuite, info: Array(info), mode: .psk,
                          psk: psk.withUnsafeBytes { Array($0) }, pskID: Array(pskID), authenticate: nil)
        }

        /// A sender in auth mode: the messages carry proof that the holder of `authenticatedBy` sent them.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence>(
            recipientKey: SK.PublicKey, ciphersuite: Ciphersuite, info: Info, authenticatedBy senderKey: SK
        ) throws where Info.Element == UInt8 {
            try self.init(recipientKey: recipientKey, ciphersuite: ciphersuite, info: Array(info), mode: .auth, psk: [], pskID: [],
                          authenticate: { recipient in try HPKE.senderShare(senderKey, recipient, ciphersuite.kem) })
        }

        /// A sender in auth-PSK mode: both proofs.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence, ID: Sequence>(
            recipientKey: SK.PublicKey, ciphersuite: Ciphersuite, info: Info, authenticatedBy senderKey: SK,
            presharedKey psk: SymmetricKey, presharedKeyIdentifier pskID: ID
        ) throws where Info.Element == UInt8, ID.Element == UInt8 {
            try self.init(recipientKey: recipientKey, ciphersuite: ciphersuite, info: Array(info), mode: .auth_psk,
                          psk: psk.withUnsafeBytes { Array($0) }, pskID: Array(pskID),
                          authenticate: { recipient in try HPKE.senderShare(senderKey, recipient, ciphersuite.kem) })
        }

        /// Seals the next message: its ciphertext followed by its tag.
        public mutating func seal<M: Sequence>(_ message: M) throws -> Data where M.Element == UInt8 {
            try context.seal(Array(message), authenticating: [])
        }

        /// Seals the next message, binding it to authenticated data that travels in the clear.
        public mutating func seal<M: Sequence, AD: Sequence>(_ message: M, authenticating aad: AD) throws -> Data
        where M.Element == UInt8, AD.Element == UInt8 {
            try context.seal(Array(message), authenticating: Array(aad))
        }

        /// A secret derived from the context that the recipient can derive too.
        public func exportSecret<C: Sequence>(context exporterContext: C, outputByteCount: Int) throws -> SymmetricKey
        where C.Element == UInt8 {
            try context.exportSecret(context: Array(exporterContext), outputByteCount: outputByteCount)
        }
    }

    /// The sender's static key's part in auth mode: its shared secret with the recipient, and its encoding.
    static func senderShare<SK: HPKEDiffieHellmanPrivateKey>(_ senderKey: SK, _ recipient: SK.PublicKey, _ kem: KEM) throws
        -> ([UInt8], [UInt8]) {
        (secretBytes(try senderKey.sharedSecretFromKeyAgreement(with: recipient)), Array(try senderKey.publicKey.hpkeRepresentation(kem: kem)))
    }

    // MARK: Recipient

    /// Opens messages sealed to its private key.
    public struct Recipient: Sendable {
        var context: Context

        init<SK: HPKEDiffieHellmanPrivateKey>(privateKey: SK, ciphersuite: Ciphersuite, info: [UInt8], encapsulatedKey: [UInt8],
                                              mode: Mode, psk: [UInt8], pskID: [UInt8], sender: SK.PublicKey?) throws {
            let kem = ciphersuite.kem
            guard encapsulatedKey.count == kem.encapsulatedKeyByteCount else { throw Errors.inconsistentParameters }
            let ephemeral = try SK.PublicKey(encapsulatedKey, kem: kem)
            var dh = HPKE.secretBytes(try privateKey.sharedSecretFromKeyAgreement(with: ephemeral))
            var kemContext = encapsulatedKey + Array(try privateKey.publicKey.hpkeRepresentation(kem: kem))
            if let sender {
                dh += HPKE.secretBytes(try privateKey.sharedSecretFromKeyAgreement(with: sender))
                kemContext += Array(try sender.hpkeRepresentation(kem: kem))
            }
            let shared = HPKE.kemSharedSecret(kem: kem, dh: dh, context: kemContext)
            context = try Context(suite: ciphersuite, mode: mode, sharedSecret: shared, info: info, psk: psk, pskID: pskID)
        }

        /// A recipient in base mode.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence, Enc: Sequence>(
            privateKey: SK, ciphersuite: Ciphersuite, info: Info, encapsulatedKey: Enc
        ) throws where Info.Element == UInt8, Enc.Element == UInt8 {
            try self.init(privateKey: privateKey, ciphersuite: ciphersuite, info: Array(info), encapsulatedKey: Array(encapsulatedKey),
                          mode: .base, psk: [], pskID: [], sender: nil)
        }

        /// A recipient in PSK mode.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence, Enc: Sequence, ID: Sequence>(
            privateKey: SK, ciphersuite: Ciphersuite, info: Info, encapsulatedKey: Enc,
            presharedKey psk: SymmetricKey, presharedKeyIdentifier pskID: ID
        ) throws where Info.Element == UInt8, Enc.Element == UInt8, ID.Element == UInt8 {
            try self.init(privateKey: privateKey, ciphersuite: ciphersuite, info: Array(info), encapsulatedKey: Array(encapsulatedKey),
                          mode: .psk, psk: psk.withUnsafeBytes { Array($0) }, pskID: Array(pskID), sender: nil)
        }

        /// A recipient in auth mode: opening checks the messages came from the holder of the sender's key.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence, Enc: Sequence>(
            privateKey: SK, ciphersuite: Ciphersuite, info: Info, encapsulatedKey: Enc, authenticatedBy senderKey: SK.PublicKey
        ) throws where Info.Element == UInt8, Enc.Element == UInt8 {
            try self.init(privateKey: privateKey, ciphersuite: ciphersuite, info: Array(info), encapsulatedKey: Array(encapsulatedKey),
                          mode: .auth, psk: [], pskID: [], sender: senderKey)
        }

        /// A recipient in auth-PSK mode.
        public init<SK: HPKEDiffieHellmanPrivateKey, Info: Sequence, Enc: Sequence, ID: Sequence>(
            privateKey: SK, ciphersuite: Ciphersuite, info: Info, encapsulatedKey: Enc, authenticatedBy senderKey: SK.PublicKey,
            presharedKey psk: SymmetricKey, presharedKeyIdentifier pskID: ID
        ) throws where Info.Element == UInt8, Enc.Element == UInt8, ID.Element == UInt8 {
            try self.init(privateKey: privateKey, ciphersuite: ciphersuite, info: Array(info), encapsulatedKey: Array(encapsulatedKey),
                          mode: .auth_psk, psk: psk.withUnsafeBytes { Array($0) }, pskID: Array(pskID), sender: senderKey)
        }

        /// Opens the next message; throws when it was not sealed in this context or was changed.
        public mutating func open<C: Sequence>(_ ciphertext: C) throws -> Data where C.Element == UInt8 {
            try context.open(Array(ciphertext), authenticating: [])
        }

        /// Opens the next message, checking the authenticated data it was sealed with.
        public mutating func open<C: Sequence, AD: Sequence>(_ ciphertext: C, authenticating aad: AD) throws -> Data
        where C.Element == UInt8, AD.Element == UInt8 {
            try context.open(Array(ciphertext), authenticating: Array(aad))
        }

        /// A secret derived from the context that the sender can derive too.
        public func exportSecret<C: Sequence>(context exporterContext: C, outputByteCount: Int) throws -> SymmetricKey
        where C.Element == UInt8 {
            try context.exportSecret(context: Array(exporterContext), outputByteCount: outputByteCount)
        }
    }
}

// MARK: - Keys

extension P256.KeyAgreement.PublicKey: HPKEDiffieHellmanPublicKey {
    public typealias EphemeralPrivateKey = P256.KeyAgreement.PrivateKey
    public init<D: Sequence>(_ serialization: D, kem: HPKE.KEM) throws where D.Element == UInt8 {
        guard kem == .P256_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        try self.init(x963Representation: serialization)
    }
    public func hpkeRepresentation(kem: HPKE.KEM) throws -> Data {
        guard kem == .P256_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        return x963Representation
    }
}
extension P256.KeyAgreement.PrivateKey: HPKEDiffieHellmanPrivateKeyGeneration {}

extension P384.KeyAgreement.PublicKey: HPKEDiffieHellmanPublicKey {
    public typealias EphemeralPrivateKey = P384.KeyAgreement.PrivateKey
    public init<D: Sequence>(_ serialization: D, kem: HPKE.KEM) throws where D.Element == UInt8 {
        guard kem == .P384_HKDF_SHA384 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        try self.init(x963Representation: serialization)
    }
    public func hpkeRepresentation(kem: HPKE.KEM) throws -> Data {
        guard kem == .P384_HKDF_SHA384 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        return x963Representation
    }
}
extension P384.KeyAgreement.PrivateKey: HPKEDiffieHellmanPrivateKeyGeneration {}

extension P521.KeyAgreement.PublicKey: HPKEDiffieHellmanPublicKey {
    public typealias EphemeralPrivateKey = P521.KeyAgreement.PrivateKey
    public init<D: Sequence>(_ serialization: D, kem: HPKE.KEM) throws where D.Element == UInt8 {
        guard kem == .P521_HKDF_SHA512 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        try self.init(x963Representation: serialization)
    }
    public func hpkeRepresentation(kem: HPKE.KEM) throws -> Data {
        guard kem == .P521_HKDF_SHA512 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        return x963Representation
    }
}
extension P521.KeyAgreement.PrivateKey: HPKEDiffieHellmanPrivateKeyGeneration {}

extension Curve25519.KeyAgreement.PublicKey: HPKEDiffieHellmanPublicKey {
    public typealias EphemeralPrivateKey = Curve25519.KeyAgreement.PrivateKey
    public init<D: Sequence>(_ serialization: D, kem: HPKE.KEM) throws where D.Element == UInt8 {
        guard kem == .Curve25519_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        try self.init(rawRepresentation: serialization)
    }
    public func hpkeRepresentation(kem: HPKE.KEM) throws -> Data {
        guard kem == .Curve25519_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        return rawRepresentation
    }
}
extension Curve25519.KeyAgreement.PrivateKey: HPKEDiffieHellmanPrivateKeyGeneration {}
