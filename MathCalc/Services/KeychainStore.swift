import Foundation
import Security

public enum KeychainError: Error, LocalizedError {
    case emptyKey
    case notFound
    case accessDenied
    case unexpected(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .emptyKey:
            return "API Key 不能为空"
        case .notFound:
            return "还没保存 API Key，请到设置里填写"
        case .accessDenied:
            return "钥匙串授权被拒绝，请在弹出的系统窗口中点「始终允许」"
        case .unexpected(let status):
            return "钥匙串操作失败（错误码 \(status)）"
        }
    }

    public var errorDescriptionForUI: String { errorDescription ?? "钥匙串操作失败" }
}

/// DeepSeek API Key 的钥匙串存取。
///
/// 注意（避坑指南 §3.3）：读钥匙串可能触发系统授权弹窗，
/// **绝对不要在 SwiftUI 的 body 里调用 `load()`**。界面只看 `hasKey` 缓存（UserDefaults）。
public enum KeychainStore {
    public static let service = "MathCalc.DeepSeek"
    public static let account = "apiKey"
    /// 缓存「是否有 Key」的 UserDefaults 键，界面用 @AppStorage 观察它
    public static let hasKeyCacheKey = "ai.hasKey.cached"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    /// 只读本地缓存，不碰钥匙串，可在任何视图 body 里安全使用。
    public static var hasKey: Bool {
        UserDefaults.standard.bool(forKey: hasKeyCacheKey)
    }

    @discardableResult
    public static func save(_ key: String) -> Result<Void, KeychainError> {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyKey) }

        SecItemDelete(baseQuery as CFDictionary)

        var query = baseQuery
        query[kSecValueData as String] = Data(trimmed.utf8)
        query[kSecAttrLabel as String] = "MathCalc DeepSeek API Key"
        query[kSecAttrDescription as String] = "MathCalc 调用 DeepSeek 使用的 API Key"

        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecSuccess {
            UserDefaults.standard.set(true, forKey: hasKeyCacheKey)
            return .success(())
        }
        if status == errSecUserCanceled || status == errSecAuthFailed {
            return .failure(.accessDenied)
        }
        return .failure(.unexpected(status))
    }

    /// 读取 Key。调用点应在用户点「AI 解析」时调用，而不是界面渲染时。
    public static func load() -> Result<String, KeychainError> {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let key = String(data: data, encoding: .utf8) else {
                return .failure(.unexpected(status))
            }
            UserDefaults.standard.set(true, forKey: hasKeyCacheKey)
            return .success(key)
        case errSecItemNotFound:
            UserDefaults.standard.set(false, forKey: hasKeyCacheKey)
            return .failure(.notFound)
        case errSecUserCanceled, errSecAuthFailed:
            return .failure(.accessDenied)
        default:
            return .failure(.unexpected(status))
        }
    }

    public static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
        UserDefaults.standard.set(false, forKey: hasKeyCacheKey)
    }
}
