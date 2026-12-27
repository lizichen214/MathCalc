import Foundation

/// 侧栏里的一项：当前目录下的一个 `.mcalc` 文件。
struct NotebookFileEntry: Identifiable, Equatable {
    let url: URL
    let title: String
    /// 行数；文件损坏读不出来时为 nil
    let lineCount: Int?
    let modifiedAt: Date

    var id: URL { url }
}

/// 外部 `.mcalc` 文件的读写、目录扫描、命名与旧库迁移（不依赖 UI / 求值引擎）。
enum NotebookFiles {
    static let extensionName = NotebookDocument.fileExtension

    /// 默认存放新建笔记本的目录：~/MathCalc
    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("MathCalc", isDirectory: true)
    }

    static func title(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// 文件名里不能出现 / 或 :；空白回退「未命名」。
    static func sanitizedTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
        return cleaned.isEmpty ? "未命名" : cleaned
    }

    static func isNotebookFile(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == extensionName
    }

    static func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// 生成不撞名的文件 URL：重名自动加 " 2"、" 3"…
    static func uniqueURL(forTitle title: String, in directory: URL, excluding: URL? = nil) -> URL {
        let base = sanitizedTitle(title)
        let excluded = excluding?.standardizedFileURL.path.lowercased()
        var candidate = directory.appendingPathComponent("\(base).\(extensionName)", isDirectory: false)
        if !exists(candidate, excluding: excluded) { return candidate }
        var n = 2
        while true {
            candidate = directory.appendingPathComponent("\(base) \(n).\(extensionName)", isDirectory: false)
            if !exists(candidate, excluding: excluded) { return candidate }
            n += 1
        }
    }

    private static func exists(_ url: URL, excluding excludedPath: String?) -> Bool {
        if let excludedPath, url.standardizedFileURL.path.lowercased() == excludedPath { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// 新建笔记本的默认标题：笔记本 1、2…（跳过已有文件）。
    static func nextDefaultTitle(in directory: URL) -> String {
        var n = 1
        while true {
            let title = "笔记本 \(n)"
            let url = directory.appendingPathComponent("\(title).\(extensionName)", isDirectory: false)
            if !FileManager.default.fileExists(atPath: url.path) { return title }
            n += 1
        }
    }

    /// 扫描目录里全部 `.mcalc`（不递归、跳过隐藏文件），按标题自然排序。
    static func scan(directory: URL) -> [NotebookFileEntry] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var entries: [NotebookFileEntry] = []
        for url in urls where isNotebookFile(url) {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            if values?.isRegularFile == false { continue }
            let modified = values?.contentModificationDate ?? .distantPast
            var count: Int?
            if let data = try? Data(contentsOf: url), let doc = try? NotebookDocument.decode(from: data) {
                count = doc.lines.count
            }
            entries.append(NotebookFileEntry(
                url: url,
                title: title(for: url),
                lineCount: count,
                modifiedAt: modified
            ))
        }
        return entries.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// 读取一个 `.mcalc`：校验格式 / 版本，清理重复行 id，空文件补一条空行。
    static func read(from url: URL) throws -> NotebookDocument {
        let data = try Data(contentsOf: url)
        var doc = try NotebookDocument.decode(from: data)
        doc.lines = deduplicatedLines(doc.lines)
        if doc.lines.isEmpty {
            doc.lines = [NotebookLineRecord(latex: "")]
        }
        return doc
    }

    static func deduplicatedLines(_ lines: [NotebookLineRecord]) -> [NotebookLineRecord] {
        var seen = Set<UUID>()
        return lines.map { record in
            var copy = record
            if seen.contains(copy.id) { copy.id = UUID() }
            seen.insert(copy.id)
            return copy
        }
    }

    static func write(_ document: NotebookDocument, to url: URL) throws {
        try write(document.encoded(), to: url)
    }

    static func write(_ data: Data, to url: URL) throws {
        try ensureDirectory(url.deletingLastPathComponent())
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            // 原子写偶尔受限时退回直接写
            try data.write(to: url)
        }
    }

    // MARK: - 旧版内部库迁移

    private struct LegacyLibrary: Codable {
        var format: String
        var version: Int
        var lastActiveID: UUID?
        var notebooks: [NotebookDocument]
    }

    /// v1.5.1 及之前的内部库位置（沙箱容器；以及兼容非沙箱路径）。
    static func legacyLibraryURLs(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [
            home.appendingPathComponent("Library/Containers/devplaceholder.TBPN5196.mathcalc/Data/Library/Application Support/MathCalc/library.json"),
            home.appendingPathComponent("Library/Application Support/MathCalc/library.json")
        ]
    }

    /// 把旧内部库的每本笔记本写成目录里的 `.mcalc` 文件；返回旧「最后激活」对应的文件 URL。
    @discardableResult
    static func migrateLegacyLibrary(contentsOf libraryURL: URL, into directory: URL) throws -> URL? {
        let data = try Data(contentsOf: libraryURL)
        let library = try NotebookDocument.decoder().decode(LegacyLibrary.self, from: data)
        guard library.format == "mathcalc.library", !library.notebooks.isEmpty else { return nil }
        try ensureDirectory(directory)
        var lastURL: URL?
        var firstURL: URL?
        for notebook in library.notebooks {
            let url = uniqueURL(forTitle: notebook.title, in: directory)
            if firstURL == nil { firstURL = url }
            var doc = notebook
            doc.format = NotebookDocument.formatIdentifier
            doc.version = NotebookDocument.currentVersion
            doc.title = title(for: url)
            doc.lines = deduplicatedLines(doc.lines)
            if doc.lines.isEmpty { doc.lines = [NotebookLineRecord(latex: "")] }
            try write(doc, to: url)
            if let active = library.lastActiveID, notebook.id == active {
                lastURL = url
            }
        }
        return lastURL ?? firstURL
    }
}
