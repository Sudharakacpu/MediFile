import Foundation
import LocalAuthentication
import Security

protocol SessionVault {
    func read() throws -> AccountCredential?
    func save(_ credential: AccountCredential) throws
    func clear() throws
}

/// Session material is device-only and invalidated by removal of the device passcode.
struct KeychainVault: SessionVault {
    private var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "MediFile.FirebaseSession",
         kSecAttrAccount as String: "active"]
    }

    func read() throws -> AccountCredential? {
        var query = item
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw AccessError.storage }
        return try JSONDecoder().decode(AccountCredential.self, from: data)
    }

    func save(_ credential: AccountCredential) throws {
        var query = item
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        query[kSecValueData as String] = try JSONEncoder().encode(credential)
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update = [kSecValueData as String: try JSONEncoder().encode(credential)]
            guard SecItemUpdate(item as CFDictionary, update as CFDictionary) == errSecSuccess else {
                throw AccessError.storage
            }
        } else if status != errSecSuccess {
            throw AccessError.storage
        }
    }

    func clear() throws {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw AccessError.storage }
    }
}

protocol DeviceUnlocking {
    var available: Bool { get }
    func verify() async throws
    func cancel()
}

/// The system selects Face ID or Touch ID with device passcode recovery.
final class DeviceUnlock: DeviceUnlocking {
    private var active: LAContext?
    var available: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func verify() async throws {
        let context = LAContext()
        active = context
        defer { active = nil }
        let reason = String(localized: "Unlock MediFile to access your records.")
        guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        else { throw AccessError.unavailable }
    }

    func cancel() { active?.invalidate() }
}
