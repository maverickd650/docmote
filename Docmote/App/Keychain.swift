import Foundation
import Security

/// Holds the API keys. They stay on this device and out of backups.
enum Keychain {
    struct Failure: LocalizedError {
        var status: OSStatus
        var errorDescription: String? {
            let reason = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
            return "Couldn’t save the API key to the keychain: \(reason)"
        }
    }

    enum Item: String, CaseIterable {
        case browse = "doco-cd-api-key"
        case write = "doco-cd-write-key"
    }

    private static func query(_ item: Item) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Docmote",
            kSecAttrAccount as String: item.rawValue,
        ]
    }

    static func read(_ item: Item) -> String? {
        var query = query(item)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, to item: Item) throws {
        delete(item)
        var attributes = query(item)
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    static func delete(_ item: Item) {
        SecItemDelete(query(item) as CFDictionary)
    }
}
