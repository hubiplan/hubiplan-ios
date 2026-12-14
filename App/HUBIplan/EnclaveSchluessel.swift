import CryptoKit
import Foundation
import HubiplanKern
import LocalAuthentication
import Security

/// Geräteschlüsselpaar in der Secure Enclave (Gesamtaudit 15.11., APP-03), wie Android im
/// Keystore: Der private Teil verlässt den Chip nie und lässt sich nicht exportieren; im
/// Schlüsselbund liegt nur der verschlüsselte Verweis (`dataRepresentation`), nutzbar nur auf
/// diesem Gerät. Ohne Secure Enclave (Simulator) bleibt es beim Software-Schlüssel.
/// Nur auf macOS/iOS prüfbar.
struct EnclaveDeviceKeys: DeviceKeyStore {
    static let prefix = "se1:"

    var hardwareAvailable: Bool { SecureEnclave.isAvailable }

    func create() throws -> (signer: DeviceKeySigner, stored: String) {
        guard SecureEnclave.isAvailable else { return try SoftwareDeviceKeys().create() }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            // Wie der übrige Schlüsselbund (Speicher.swift): Auch bei gesperrtem Gerät nach dem
            // ersten Entsperren nutzbar, etwa wenn ein Wecksignal das Erneuern auslöst.
            // Nur auf einem Gerät prüfbar.
            kCFAllocatorDefault, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, &error
        ) else {
            return try SoftwareDeviceKeys().create()
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
        // Ab iOS 26 dazu ML-DSA-65; gespeichert als „se1:<P-256>,<ML-DSA>“
        let pq = EnclavePqKeys().create(forAdmin: false)
        let stored = Self.prefix + key.dataRepresentation.base64EncodedString() + (pq.map { "," + $0.stored } ?? "")
        return (EnclaveSigner(key: key, pq: pq), stored)
    }

    func load(_ stored: String) -> DeviceKeySigner? {
        guard stored.hasPrefix(Self.prefix) else { return SoftwareDeviceKeys().load(stored) }
        let parts = stored.dropFirst(Self.prefix.count).split(separator: ",").map(String.init)
        guard (1...2).contains(parts.count),
              let data = Data(base64Encoded: parts[0]),
              let key = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data)
        else { return nil }
        var pq: PqKey?
        if parts.count == 2 {
            // Ohne seinen ML-DSA-Teil würde HUBIplan jede Erneuerung ablehnen
            guard let loaded = EnclavePqKeys().load(parts[1]) else { return nil }
            pq = loaded
        }
        return EnclaveSigner(key: key, pq: pq)
    }
}

struct EnclaveSigner: DeviceKeySigner {
    let key: SecureEnclave.P256.Signing.PrivateKey
    let pq: PqKey?
    var publicKey: String { Base64Url.encode(key.publicKey.x963Representation) }
    var inHardware: Bool { true }
    func sign(_ message: Data) throws -> String {
        Base64Url.encode(try key.signature(for: message).derRepresentation)
    }
    var pqPublicKey: String { pq?.publicKey ?? "" }
    func signPq(_ message: Data) throws -> String { try pq?.sign(message) ?? "" }
}

/// ML-DSA-65 in der Secure Enclave (iOS 26, FIPS 204 ohne Kontext). Vorher oder ohne Secure
/// Enclave (Simulator): nil, die App bleibt bei P-256. Nur auf einem Gerät prüfbar.
struct EnclavePqKeys: PqKeyStore {
    static let prefix = "mldsa1:"

    #if compiler(>=6.2)

    func create(forAdmin: Bool) -> PqKey? {
        guard #available(iOS 26.0, macOS 26.0, *), SecureEnclave.isAvailable else { return nil }
        var error: Unmanaged<CFError>?
        // Vorstand: nur bei entsperrtem Gerät (wie Android setUnlockedDeviceRequired);
        // Gerät: wie das P-256-Schlüsselpaar nach dem ersten Entsperren
        let protection = forAdmin ? kSecAttrAccessibleWhenUnlockedThisDeviceOnly : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard let access = SecAccessControlCreateWithFlags(kCFAllocatorDefault, protection, .privateKeyUsage, &error),
              let key = try? SecureEnclave.MLDSA65.PrivateKey(accessControl: access)
        else { return nil }
        let pq = Self.wrap(key)
        // Probe: Nur ein Schlüssel, der auch unterschreibt, wird gemeldet
        guard (try? pq.sign(Data("hubiplan-probe".utf8))) != nil else { return nil }
        return pq
    }

    func load(_ stored: String) -> PqKey? {
        guard #available(iOS 26.0, macOS 26.0, *), stored.hasPrefix(Self.prefix),
              let data = Data(base64Encoded: String(stored.dropFirst(Self.prefix.count))),
              let key = try? SecureEnclave.MLDSA65.PrivateKey(dataRepresentation: data)
        else { return nil }
        return Self.wrap(key)
    }

    @available(iOS 26.0, macOS 26.0, *)
    private static func wrap(_ key: SecureEnclave.MLDSA65.PrivateKey) -> PqKey {
        let blob = key.dataRepresentation
        return PqKey(
            publicKey: Base64Url.encode(key.publicKey.rawRepresentation),
            stored: prefix + blob.base64EncodedString()
        ) { message in
            let signer = try SecureEnclave.MLDSA65.PrivateKey(dataRepresentation: blob)
            return Base64Url.encode(try signer.signature(for: message))
        }
    }
    #else
    // Mit Xcode vor 26 (Swift vor 6.2) fehlt ML-DSA im SDK: dann nur P-256
    func create(forAdmin: Bool) -> PqKey? { nil }
    func load(_ stored: String) -> PqKey? { nil }
    #endif
}

/// Vorstands-Schlüsselpaar in der Secure Enclave (Prüfung 13.12., Nr. 20), wie Android im
/// Keystore: nur bei entsperrtem Gerät nutzbar, ohne ML-DSA-Teil (der kommt getrennt aus
/// `EnclavePqKeys`). Ohne Secure Enclave (Simulator) Software-Schlüssel wie bisher; ältere
/// Ablagen (Rohform) lädt `EnclaveDeviceKeys` weiter. Nur auf einem Gerät prüfbar.
struct EnclaveAdminKeys {
    func create() throws -> (signer: DeviceKeySigner, stored: String) {
        guard SecureEnclave.isAvailable else { return try SoftwareDeviceKeys().create() }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .privateKeyUsage, &error
        ), let key = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: access) else {
            return try SoftwareDeviceKeys().create()
        }
        return (EnclaveSigner(key: key, pq: nil), EnclaveDeviceKeys.prefix + key.dataRepresentation.base64EncodedString())
    }
}
