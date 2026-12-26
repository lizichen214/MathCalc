import Foundation

/// AI 接口配置（存 UserDefaults）。
public enum AIConfig {
    public static let defaultBaseURL = "https://api.deepseek.com"
    public static let defaultModel = "deepseek-flash"

    public static let baseURLKey = "ai.baseURL"
    public static let modelKey = "ai.model"
    public static let maxTokensKey = "ai.maxTokens"
    /// 推理型模型思考量经常是正文的十倍以上（避坑指南 §4.3），默认给足额度避免正文被截空。
    public static let defaultMaxTokens = 16384

    public static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            baseURLKey: defaultBaseURL,
            modelKey: defaultModel,
            maxTokensKey: defaultMaxTokens
        ])
    }

    public static var baseURL: String {
        let raw = UserDefaults.standard.string(forKey: baseURLKey) ?? defaultBaseURL
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultBaseURL : trimmed
    }

    public static var model: String {
        let raw = UserDefaults.standard.string(forKey: modelKey) ?? defaultModel
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultModel : trimmed
    }

    public static var maxTokens: Int {
        let value = UserDefaults.standard.integer(forKey: maxTokensKey)
        return value > 0 ? value : defaultMaxTokens
    }
}
