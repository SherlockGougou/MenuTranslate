import Foundation
import Security

protocol SecretStoring {
    func load() throws -> String?
    func save(_ secret: String) throws
    func delete() throws
}

enum SecretStoreError: LocalizedError, Equatable {
    case read(OSStatus)
    case write(OSStatus)
    case delete(OSStatus)
    case invalidData

    var errorDescription: String? {
        switch self {
        case .read:
            return "无法读取 API Key，请检查钥匙串访问后重试"
        case .write:
            return "API Key 保存失败，当前配置未更改"
        case .delete:
            return "API Key 删除失败，当前配置未更改"
        case .invalidData:
            return "已保存的 API Key 数据无效，请重新输入"
        }
    }
}

struct KeychainSecretStore: SecretStoring {
    private let service: String
    private let account: String

    init(
        service: String = Bundle.main.bundleIdentifier ?? "tech.heartcraft.translate",
        account: String = "llm-api-key"
    ) {
        self.service = service
        self.account = account
    }

    func load() throws -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data,
                  let value = String(data: data, encoding: .utf8) else {
                throw SecretStoreError.invalidData
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw SecretStoreError.read(status)
        }
    }

    func save(_ secret: String) throws {
        guard let data = secret.data(using: .utf8) else {
            throw SecretStoreError.invalidData
        }

        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
        ]
        let updateStatus = SecItemUpdate(
            baseQuery as CFDictionary,
            updateAttributes as CFDictionary
        )
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw SecretStoreError.write(updateStatus)
        }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw SecretStoreError.write(addStatus)
        }
    }

    func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretStoreError.delete(status)
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }
}

