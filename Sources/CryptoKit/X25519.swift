// X25519 key agreement (RFC 7748), as `Curve25519.KeyAgreement`: the Montgomery ladder over the
// same field arithmetic Ed25519 uses. Keys are 32 bytes; a shared secret of all zeros (the other
// party sent a point of small order) throws, as Apple's does.

extension Curve25519 {
    /// X25519 key agreement.
    public enum KeyAgreement {
        /// A key the other party shares.
        public struct PublicKey: Sendable, Equatable {
            let bytes: [UInt8]

            /// A key from its 32 bytes.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 32 else { throw CryptoKitError.incorrectKeySize }
                self.bytes = bytes
            }

            init(_bytes: [UInt8]) { bytes = _bytes }

            /// The key's 32 bytes.
            public var rawRepresentation: Data { Data(bytes) }
        }

        /// A key kept private.
        public struct PrivateKey: Sendable {
            let bytes: [UInt8]

            /// A new random key.
            public init() {
                var generator = SystemRandomNumberGenerator()
                bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
            }

            /// A key from its 32 bytes.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 32 else { throw CryptoKitError.incorrectKeySize }
                self.bytes = bytes
            }

            /// The key's 32 bytes.
            public var rawRepresentation: Data { Data(bytes) }

            /// The public key that goes with this key.
            public var publicKey: PublicKey { PublicKey(_bytes: _X25519.scalarMultiply(bytes, _X25519.basePoint)) }

            /// The secret this key and the other party's public key share.
            public func sharedSecretFromKeyAgreement(with publicKeyShare: PublicKey) throws -> SharedSecret {
                let secret = _X25519.scalarMultiply(bytes, publicKeyShare.bytes)
                guard secret.contains(where: { $0 != 0 }) else { throw CryptoKitError.invalidParameter }
                return SharedSecret(bytes: secret)
            }
        }
    }
}

/// The X25519 function: a clamped scalar times a u-coordinate, by the Montgomery ladder.
enum _X25519 {
    typealias GF = _Ed25519.GF

    static let basePoint: [UInt8] = [9] + [UInt8](repeating: 0, count: 31)
    static let a24: GF = [0xDB41, 1] + [Int64](repeating: 0, count: 14)

    static func scalarMultiply(_ scalar: [UInt8], _ point: [UInt8]) -> [UInt8] {
        var z = scalar
        z[31] = (scalar[31] & 127) | 64
        z[0] &= 248
        let x = _Ed25519.unpack(point)
        var a = _Ed25519.gf1, b = x, c = _Ed25519.gf0, d = _Ed25519.gf1
        for i in stride(from: 254, through: 0, by: -1) {
            let bit = Int64((z[i >> 3] >> UInt8(i & 7)) & 1)
            _Ed25519.sel(&a, &b, bit)
            _Ed25519.sel(&c, &d, bit)
            var e = _Ed25519.add(a, c)
            a = _Ed25519.sub(a, c)
            c = _Ed25519.add(b, d)
            b = _Ed25519.sub(b, d)
            d = _Ed25519.sq(e)
            let f = _Ed25519.sq(a)
            a = _Ed25519.mul(c, a)
            c = _Ed25519.mul(b, e)
            e = _Ed25519.add(a, c)
            a = _Ed25519.sub(a, c)
            b = _Ed25519.sq(a)
            c = _Ed25519.sub(d, f)
            a = _Ed25519.mul(c, a24)
            a = _Ed25519.add(a, d)
            c = _Ed25519.mul(c, a)
            a = _Ed25519.mul(d, f)
            d = _Ed25519.mul(b, x)
            b = _Ed25519.sq(e)
            _Ed25519.sel(&a, &b, bit)
            _Ed25519.sel(&c, &d, bit)
        }
        return _Ed25519.pack(_Ed25519.mul(a, _Ed25519.inv(c)))
    }
}
