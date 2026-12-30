//
//  SecretStorage.swift
//  Veilix
//
//  Keychain items shared by the app and the share extension. They stay on this
//  device and out of backups.
//

import Foundation
import LocalAuthentication
import Security

nonisolated enum SecretItem: String, CaseIterable, Sendable {
    /// Needs a face, a finger or the device passcode every time it is read.
    case contacts
    /// The check for the wipe password. Always there, set or not.
    case wipeCheck
    /// Present only while everything is being erased.
    case wipeMarker

    var needsAuthentication: Bool { self == .contacts }
}

nonisolated protocol SecretStorage: Sendable {
    func read(_ item: SecretItem, context: LAContext?) throws -> Data?
    func write(_ data: Data, to item: SecretItem, context: LAContext?) throws
    func delete(_ item: SecretItem) throws
}

nonisolated struct KeychainStorage: SecretStorage {
    struct Failure: Error { var status: OSStatus }

    private func query(_ item: SecretItem, context: LAContext?) -> [CFString: Any] {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "cattivole.Veilix",
            kSecAttrAccount: item.rawValue,
            // The data protection keychain on every platform the app may run on.
            kSecUseDataProtectionKeychain: true
        ]
        if let context { query[kSecUseAuthenticationContext] = context }
        return query
    }

    func read(_ item: SecretItem, context: LAContext?) throws -> Data? {
        var query = query(item, context: context)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure(status: status) }
        return result as? Data
    }

    func write(_ data: Data, to item: SecretItem, context: LAContext?) throws {
        let update = SecItemUpdate(
            query(item, context: context) as CFDictionary,
            [kSecValueData: data] as CFDictionary
        )
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw Failure(status: update) }

        var attributes = query(item, context: context)
        attributes[kSecValueData] = data
        if item.needsAuthentication {
            guard let access = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil
            ) else { throw Failure(status: errSecParam) }
            attributes[kSecAttrAccessControl] = access
        } else {
            attributes[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    func delete(_ item: SecretItem) throws {
        let status = SecItemDelete(query(item, context: nil) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }
}
