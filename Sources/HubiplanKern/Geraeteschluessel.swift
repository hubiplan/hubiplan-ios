import Foundation

/// Unterschreibt mit dem Geräteschlüsselpaar (Härtung H7).
public protocol DeviceKeySigner: Sendable {
    /// Öffentlicher Teil, wie die App ihn als `device_key` meldet.
    var publicKey: String { get }
    /// Unterschrift (ECDSA P-256 mit SHA-256, DER, base64url).
    func sign(_ message: Data) throws -> String
    /// Liegt der private Teil in Hardware (Secure Enclave)?
    var inHardware: Bool { get }
    /// Post-Quanten-Anteil (ML-DSA-65, roh, base64url) als `device_pq_key`; leer ohne.
    var pqPublicKey: String { get }
    /// ML-DSA-65-Unterschrift über dieselbe Nachricht; leer ohne Post-Quanten-Anteil.
    func signPq(_ message: Data) throws -> String
}

extension DeviceKeySigner {
    public var pqPublicKey: String { "" }
    public func signPq(_ message: Data) throws -> String { "" }
}

/// ML-DSA-65-Teil eines Schlüsselpaars (FIPS 204, ohne Kontext). Die App legt ihn ab iOS 26 in
/// der Secure Enclave an; der Kern (Linux) kennt nur die Form. Ist einer gemeldet, verlangt
/// HUBIplan beide Unterschriften (P-256 und ML-DSA-65).
public struct PqKey: Sendable {
    /// Öffentlicher Teil, roh (1952 Byte), base64url
    public let publicKey: String
    /// Zum Ablegen im Schlüsselbund (ohne Leerzeichen und Komma)
    public let stored: String
    let signer: @Sendable (Data) throws -> String

    public init(publicKey: String, stored: String, sign: @escaping @Sendable (Data) throws -> String) {
        self.publicKey = publicKey
        self.stored = stored
        self.signer = sign
    }

    /// Unterschrift, roh (3309 Byte), base64url
    public func sign(_ message: Data) throws -> String { try signer(message) }
}

/// Woher ML-DSA-Schlüssel kommen. Ohne (Kern, ältere Geräte) bleibt es bei P-256.
public protocol PqKeyStore: Sendable {
    /// Neuer Schlüssel; nil, wenn das Gerät kein ML-DSA kann.
    func create(forAdmin: Bool) -> PqKey?
    func load(_ stored: String) -> PqKey?
}

public struct NoPqKeys: PqKeyStore {
    public init() {}
    public func create(forAdmin: Bool) -> PqKey? { nil }
    public func load(_ stored: String) -> PqKey? { nil }
}

/// Woher das Geräteschlüsselpaar kommt (Gesamtaudit 15.11., APP-03). Die App nutzt die Secure
/// Enclave, wenn das Gerät eine hat; der Kern und die Tests den Software-Schlüssel.
public protocol DeviceKeyStore: Sendable {
    /// Neues Schlüsselpaar; `stored` legt die App im Schlüsselbund ab.
    func create() throws -> (signer: DeviceKeySigner, stored: String)
    /// Gespeichertes Schlüsselpaar laden; nil, wenn es sich nicht (mehr) laden lässt.
    func load(_ stored: String) -> DeviceKeySigner?
    /// Kann diese Quelle Schlüssel in Hardware anlegen? Ohne (Simulator, Kern) brächte ein
    /// erneutes Verbinden nichts, also auch kein Hinweis auf den älteren Schlüssel.
    var hardwareAvailable: Bool { get }
}

extension DeviceKeyStore {
    public var hardwareAvailable: Bool { false }
}

/// Software-Schlüssel (CryptoKit/swift-crypto); so verbundene Geräte bleiben gültig.
public struct SoftwareDeviceKeys: DeviceKeyStore {
    public init() {}

    public func create() throws -> (signer: DeviceKeySigner, stored: String) {
        let key = P256.Signing.PrivateKey()
        return (SoftwareSigner(key: key), Base64Url.encode(key.rawRepresentation))
    }

    public func load(_ stored: String) -> DeviceKeySigner? {
        guard let raw = Base64Url.decode(stored), let key = try? P256.Signing.PrivateKey(rawRepresentation: raw) else {
            return nil
        }
        return SoftwareSigner(key: key)
    }
}

/// Hält den Schlüssel als Rohdaten: `P256.Signing.PrivateKey` ist unter Linux (swift-crypto)
/// nicht `Sendable`, `Data` überall.
struct SoftwareSigner: DeviceKeySigner {
    private let raw: Data
    let publicKey: String
    var inHardware: Bool { false }

    init(key: P256.Signing.PrivateKey) {
        raw = key.rawRepresentation
        publicKey = SignedFormat.publicKey(key.publicKey)
    }

    func sign(_ message: Data) throws -> String {
        try SignedFormat.sign(message, with: P256.Signing.PrivateKey(rawRepresentation: raw))
    }
}
