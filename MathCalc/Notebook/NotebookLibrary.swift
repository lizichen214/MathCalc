import Foundation
import Combine

/// 多本笔记本的本地库：所有窗口共享同一实例。
/// 存储位置：沙箱容器的 `Application Support/MathCalc/library.json`；首次启动把旧版单草稿迁成「草稿」笔记本。
@MainActor
final class NotebookLibrary: ObservableObject {
    /// 按创建顺序排列的笔记本（含各自的行）
    @Published private(set) var notebooks: [NotebookDocument] = []

    /// 最近激活的笔记本 id（新窗口 / 新启动默认打开它）
    private(set) var lastActiveID: UUID?

    private let directoryURL: URL
    private let fileURL: URL
    private static let legacyDraftKey = "notebook.draft.lines.v1"

    init(directory: URL? = nil) {
        let fm = FileManager.default
        let resolved = directory ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MathCalc", isDirectory: true)
        self.directoryURL = resolved
        self.fileURL = resolved.appendingPathComponent("library.json")
        try? fm.createDirectory(at: resolved, withIntermediateDirectories: true)
        load()
    }

    // MARK: - 查询

    func document(for id: UUID) -> NotebookDocument? {
        notebooks.first { $0.id == id }
    }

    func setLastActive(_ id: UUID?) {
        guard let id, notebooks.contains(where: { $0.id == id }), lastActiveID != id else { return }
        lastActiveID = id
        save()
    }

    /// 保证标题唯一：重名时自动加 " 2"、" 3"…
    func uniqueTitle(base: String) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.isEmpty ? "未命名" : trimmed
        let existing = Set(notebooks.map(\.title))
        if !existing.contains(candidate) { return candidate }
        var n = 2
        while existing.contains("\(candidate) \(n)") { n += 1 }
        return "\(candidate) \(n)"
    }

    private func nextDefaultTitle() -> String {
        let existing = Set(notebooks.map(\.title))
        var n = 1
        while existing.contains("笔记本 \(n)") { n += 1 }
        return "笔记本 \(n)"
    }

    // MARK: - 增删改

    /// 新建一本空笔记本（默认名「笔记本 N」），返回新 id 并设为最近激活。
    @discardableResult
    func createNotebook(title: String? = nil) -> UUID {
        let name = uniqueTitle(base: title ?? nextDefaultTitle())
        let doc = NotebookDocument(title: name, lines: [NotebookLineRecord(latex: "")])
        notebooks.append(doc)
        lastActiveID = doc.id
        save()
        return doc.id
    }

    /// 编辑器每次落盘：只更新行与 updatedAt；无变化时提前返回，避免无谓刷新与写盘。
    func updateLines(id: UUID, lines: [NotebookLineRecord]) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        if notebooks[index].lines == lines { return }
        notebooks[index].lines = lines
        notebooks[index].updatedAt = Date()
        save()
    }

    func renameNotebook(id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        guard notebooks[index].title != trimmed else { return }
        let others = Set(notebooks.filter { $0.id != id }.map(\.title))
        var candidate = trimmed
        if others.contains(candidate) {
            var n = 2
            while others.contains("\(candidate) \(n)") { n += 1 }
            candidate = "\(candidate) \(n)"
        }
        notebooks[index].title = candidate
        notebooks[index].updatedAt = Date()
        save()
    }

    /// 删除一本笔记本；至少保留一本。返回删除后应选中的笔记本 id（若删的是最近激活）。
    @discardableResult
    func deleteNotebook(id: UUID) -> UUID? {
        guard notebooks.count > 1,
              let index = notebooks.firstIndex(where: { $0.id == id }) else { return lastActiveID }
        notebooks.remove(at: index)
        if lastActiveID == id {
            lastActiveID = notebooks.first?.id
        }
        save()
        return lastActiveID ?? notebooks.first?.id
    }

    // MARK: - 导入 / 导出（.mcalc）

    /// 导入 `.mcalc`：校验格式版本，分配新 id、标题重名自动编号、清理重复行 id，加入库并设为最近激活。
    @discardableResult
    func importNotebook(from url: URL) throws -> UUID {
        let data = try Data(contentsOf: url)
        let decoded = try NotebookDocument.decode(from: data)
        var seen = Set<UUID>()
        var lines: [NotebookLineRecord] = []
        for var record in decoded.lines {
            if seen.contains(record.id) {
                record.id = UUID()
            }
            seen.insert(record.id)
            lines.append(record)
        }
        if lines.isEmpty {
            lines = [NotebookLineRecord(latex: "")]
        }
        let doc = NotebookDocument(title: uniqueTitle(base: decoded.title), lines: lines)
        notebooks.append(doc)
        lastActiveID = doc.id
        save()
        return doc.id
    }

    /// 导出指定笔记本为 `.mcalc`（JSON，UTF-8）。
    func exportNotebook(id: UUID, to url: URL) throws {
        guard let doc = document(for: id) else {
            throw NotebookFormatError.invalidJSON("找不到要导出的笔记本")
        }
        let data = try doc.encoded()
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            // 沙箱里对保存面板选中的新文件，原子写（同目录临时文件 + 改名）偶尔会被拒；退回直接写。
            try data.write(to: url)
        }
    }

    // MARK: - 持久化

    private struct LibraryPayload: Codable {
        var format: String = "mathcalc.library"
        var version: Int = 1
        var lastActiveID: UUID?
        var notebooks: [NotebookDocument]
    }

    private struct LegacyDraftLine: Codable {
        let id: UUID
        var latex: String
        var aiAnswerLatex: String?
        var aiSolution: String?
        var aiReasoning: String?
        var aiChat: [AIChatMessage]?
    }

    private func save() {
        let payload = LibraryPayload(lastActiveID: lastActiveID, notebooks: notebooks)
        do {
            let data = try NotebookDocument.encoder().encode(payload)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("MathCalc: 保存笔记本库失败：\(error.localizedDescription)")
        }
    }

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let payload = try? NotebookDocument.decoder().decode(LibraryPayload.self, from: data),
           !payload.notebooks.isEmpty {
            notebooks = payload.notebooks
            if let active = payload.lastActiveID, notebooks.contains(where: { $0.id == active }) {
                lastActiveID = active
            } else {
                lastActiveID = notebooks.first?.id
            }
            return
        }

        // 首次启动（或无本地库）：把旧版单草稿迁成「草稿」笔记本
        var migrated: [NotebookLineRecord] = []
        if let legacyData = UserDefaults.standard.data(forKey: Self.legacyDraftKey),
           let legacy = try? JSONDecoder().decode([LegacyDraftLine].self, from: legacyData) {
            migrated = legacy.map {
                NotebookLineRecord(
                    id: $0.id,
                    latex: $0.latex,
                    aiAnswerLatex: $0.aiAnswerLatex,
                    aiSolution: $0.aiSolution,
                    aiReasoning: $0.aiReasoning,
                    aiChat: $0.aiChat
                )
            }
        }
        if migrated.isEmpty {
            migrated = [NotebookLineRecord(latex: "")]
        }
        let first = NotebookDocument(title: "草稿", lines: migrated)
        notebooks = [first]
        lastActiveID = first.id
        save()
    }
}
