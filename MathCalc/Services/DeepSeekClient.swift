import Foundation

public struct ChatMessage: Codable, Equatable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public struct ChatResult: Equatable {
    public let content: String
    public let reasoning: String?
    public let finishReason: String?
    public let model: String?

    public init(content: String, reasoning: String?, finishReason: String?, model: String?) {
        self.content = content
        self.reasoning = reasoning
        self.finishReason = finishReason
        self.model = model
    }
}

public enum AIClientError: Error, LocalizedError {
    case invalidBaseURL(String)
    case network(String)
    case http(status: Int, message: String)
    case emptyContent(finishReason: String?)
    case decoding(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidBaseURL(let raw):
            return "Base URL 不合法：\(raw)"
        case .network(let message):
            return "网络请求失败：\(message)"
        case .http(let status, let message):
            let hint: String
            switch status {
            case 401, 403:
                hint = "Key 不对、没余额，或该账号没有这个模型的权限"
            case 404:
                hint = "接口路径不对：Base URL 一般只填到域名或 /v1，不要带 /chat/completions（代码会自动补）"
            case 400:
                hint = "请求被拒绝（可能是模型 ID 不存在，或该模型不支持当前参数）"
            case 429:
                hint = "请求太频繁或额度不足，稍后再试"
            case 500...599:
                hint = "服务端暂时出错，稍后再试"
            default:
                hint = "服务返回错误"
            }
            let detail = message.isEmpty ? "" : "；服务端说：\(message)"
            return "\(hint)（HTTP \(status)）\(detail)"
        case .emptyContent(let finishReason):
            if finishReason == "length" {
                return "模型没返回正文：额度被思考过程或输出吃光了（finish_reason=length）。请调大 max_tokens，或换非推理模型。"
            }
            return "模型返回了空内容（finish_reason=\(finishReason ?? "未知")）"
        case .decoding(let raw):
            return "响应不是预期的 JSON 结构：\(raw)"
        case .cancelled:
            return "已取消"
        }
    }
}

/// OpenAI 兼容 `/chat/completions` 客户端（DeepSeek 官方与多数中转站通用）。
public struct DeepSeekClient {
    public let baseURL: String
    public let apiKey: String
    public let maxTokens: Int

    public init(baseURL: String, apiKey: String, maxTokens: Int = AIConfig.maxTokens) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.maxTokens = maxTokens
    }

    /// 规范化后的接口地址：去尾斜杠；已以 `/chat/completions` 结尾则不再拼接。
    /// 不替用户剥 `/v1`（避坑指南 §4.1）。
    public var chatCompletionsURL: URL? {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return nil }
        let endpoint = trimmed.hasSuffix("/chat/completions") ? trimmed : trimmed + "/chat/completions"
        return URL(string: endpoint)
    }

    public func chat(
        messages: [ChatMessage],
        model: String = AIConfig.model,
        temperature: Double = 0.2,
        timeout: TimeInterval = 180
    ) async throws -> ChatResult {
        guard let url = chatCompletionsURL else { throw AIClientError.invalidBaseURL(baseURL) }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "stream": false,
            "max_tokens": maxTokens,
            "temperature": temperature
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let urlError as URLError {
            if urlError.code == .cancelled { throw AIClientError.cancelled }
            // 沙箱缺 network.client 时报 -1003 找不到主机，容易误判成 DNS
            let hint = urlError.code == .cannotFindHost ? "（若网络正常仍报此错，多半是沙箱缺少 network.client 权限）" : ""
            throw AIClientError.network("\(urlError.localizedDescription)\(hint)")
        }

        guard let http = response as? HTTPURLResponse else {
            throw AIClientError.network("没有收到 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = Self.extractErrorMessage(from: data)
                ?? String(decoding: data.prefix(400), as: UTF8.self)
            throw AIClientError.http(status: http.statusCode, message: message)
        }
        return try Self.parseResponse(data)
    }

    /// 解析 `choices[0].message`。推理型模型的思考在独立字段 `reasoning_content`，正文在 `content`。
    public static func parseResponse(_ data: Data) throws -> ChatResult {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any]
        else {
            throw AIClientError.decoding(String(decoding: data.prefix(400), as: UTF8.self))
        }

        let content = (message["content"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoningRaw = (message["reasoning_content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoning = (reasoningRaw?.isEmpty ?? true) ? nil : reasoningRaw
        let finish = first["finish_reason"] as? String
        let model = root["model"] as? String

        if content.isEmpty { throw AIClientError.emptyContent(finishReason: finish) }
        return ChatResult(content: content, reasoning: reasoning, finishReason: finish, model: model)
    }

    /// 从错误响应里提取可读信息：`{"error":{"message":…}}` 或 `{"message":…}`。
    public static func extractErrorMessage(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = root["error"] as? [String: Any], let message = error["message"] as? String {
            return message
        }
        if let message = root["message"] as? String {
            return message
        }
        return nil
    }
}
