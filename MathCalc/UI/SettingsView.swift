import SwiftUI

/// 设置窗口（⌘,）：接口地址、模型 ID 与 API Key。
struct SettingsView: View {
    @AppStorage(AIConfig.baseURLKey) private var baseURL: String = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model: String = AIConfig.defaultModel
    @AppStorage(KeychainStore.hasKeyCacheKey) private var hasKey: Bool = false

    @State private var keyInput: String = ""
    @State private var statusText: String = ""
    @State private var statusIsError: Bool = false

    var body: some View {
        Form {
            Section {
                TextField("Base URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
                TextField("模型 ID", text: $model)
                    .textFieldStyle(.roundedBorder)
                Text("DeepSeek 官方填 https://api.deepseek.com，默认模型 deepseek-flash；也可以换成任意 OpenAI 兼容中转站的地址和模型 ID。只填到域名或 /v1 即可，代码会自动补 /chat/completions。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("接口配置")
            }

            Section {
                SecureField("API Key（sk-…）", text: $keyInput)
                    .textFieldStyle(.roundedBorder)
                HStack(spacing: 10) {
                    Button("保存到钥匙串") { saveKey() }
                    Button("清除已保存的 Key", role: .destructive) { clearKey() }
                        .disabled(!hasKey)
                    Spacer()
                    Label(hasKey ? "已保存" : "未设置", systemImage: hasKey ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                        .foregroundStyle(hasKey ? Color.green : Color.secondary)
                }
                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(statusIsError ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Key 存在 macOS 钥匙串（服务名 \(KeychainStore.service)），不会写进偏好设置文件。每次重新编译安装后首次读取，系统可能再问一次授权，点「始终允许」即可。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("DeepSeek API Key")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 430)
        .onAppear {
            hasKey = KeychainStore.hasKey
        }
    }

    private func saveKey() {
        switch KeychainStore.save(keyInput) {
        case .success:
            statusText = "已保存。"
            statusIsError = false
            keyInput = ""
            hasKey = KeychainStore.hasKey
        case .failure(let error):
            statusText = error.errorDescriptionForUI
            statusIsError = true
        }
    }

    private func clearKey() {
        KeychainStore.delete()
        hasKey = false
        statusText = "已从钥匙串清除。"
        statusIsError = false
    }
}
