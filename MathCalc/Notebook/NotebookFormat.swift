import Foundation
import UniformTypeIdentifiers

/// 一行笔记本在 `.mcalc` 文件 / 本地库里的存储形式（不含运行时求值结果）。
public struct NotebookLineRecord: Codable, Equatable {
    public var id: UUID
    public var latex: String
    public var aiAnswerLatex: String?
    public var aiSolution: String?
    public var aiReasoning: String?
    public var aiChat: [AIChatMessage]?

    public init(
        id: UUID = UUID(),
        latex: String = "",
        aiAnswerLatex: String? = nil,
        aiSolution: String? = nil,
        aiReasoning: String? = nil,
        aiChat: [AIChatMessage]? = nil
    ) {
        self.id = id
        self.latex = latex
        self.aiAnswerLatex = aiAnswerLatex
        self.aiSolution = aiSolution
        self.aiReasoning = aiReasoning
        self.aiChat = aiChat
    }
}

public enum NotebookFormatError: LocalizedError, Equatable {
    case emptyFile
    case notMathCalcFile
    case unsupportedVersion(Int)
    case invalidJSON(String)

    public var errorDescription: String? {
        switch self {
        case .emptyFile:
            return "文件是空的，不是 MathCalc 笔记本。"
        case .notMathCalcFile:
            return "不是 MathCalc 笔记本文件（缺少 format = \(NotebookDocument.formatIdentifier)）。"
        case .unsupportedVersion(let version):
            return "不支持的笔记本版本 \(version)（当前最高支持 \(NotebookDocument.currentVersion)）。"
        case .invalidJSON(let detail):
            return "笔记本文件内容无法解析：\(detail)"
        }
    }
}

/// `.mcalc` 笔记本文件（同时用于应用内本地库）。
public struct NotebookDocument: Codable, Equatable, Identifiable {
    public static let formatIdentifier = "mathcalc.notebook"
    public static let currentVersion = 1
    public static let fileExtension = "mcalc"

    /// 面板里选择的类型（`mcalc`，Info.plist 中声明；取不到时退回 `.json` 动态类型）。
    public static var contentType: UTType {
        UTType(filenameExtension: fileExtension) ?? UTType(exportedAs: "com.mathcalc.notebook", conformingTo: .json)
    }

    public var format: String
    public var version: Int
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var lines: [NotebookLineRecord]

    public init(
        id: UUID = UUID(),
        title: String,
        lines: [NotebookLineRecord] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.format = Self.formatIdentifier
        self.version = Self.currentVersion
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lines = lines
    }

    enum CodingKeys: String, CodingKey {
        case format, version, id, title, createdAt, updatedAt, lines
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let format = try container.decodeIfPresent(String.self, forKey: .format) ?? ""
        guard format == Self.formatIdentifier else {
            throw NotebookFormatError.notMathCalcFile
        }
        let version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 0
        guard version >= 1, version <= Self.currentVersion else {
            throw NotebookFormatError.unsupportedVersion(version)
        }
        self.format = format
        self.version = version
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.title = try container.decodeIfPresent(String.self, forKey: .title) ?? "未命名"
        let created = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.createdAt = created
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? created
        self.lines = try container.decodeIfPresent([NotebookLineRecord].self, forKey: .lines) ?? []
    }

    // MARK: - 编解码

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public func encoded() throws -> Data {
        try Self.encoder().encode(self)
    }

    public static func decode(from data: Data) throws -> NotebookDocument {
        guard !data.isEmpty else { throw NotebookFormatError.emptyFile }
        do {
            return try decoder().decode(NotebookDocument.self, from: data)
        } catch let error as NotebookFormatError {
            throw error
        } catch {
            throw NotebookFormatError.invalidJSON(error.localizedDescription)
        }
    }
}
