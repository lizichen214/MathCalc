import Foundation

/// 诊断日志。
///
/// 必须写到 `FileManager.default.temporaryDirectory`（沙箱里是容器内 `Data/tmp/`），
/// 不能写 `/tmp`——沙箱应用写 `/tmp` 会静默失败（避坑指南 §2.2）。日志不记录 API Key。
public enum AILog {
    public static var fileURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("mathcalc-ai.log")
    }

    public static func write(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let entry = "[\(stamp)] \(line)\n"
        guard let data = entry.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        } else {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// 把整篇回答的摘要写进日志（长度、finish_reason），不写正文全文。
    public static func summary(prefix: String, text: String) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        return "\(prefix) len=\(text.count) head=\(flat.prefix(60))"
    }
}
