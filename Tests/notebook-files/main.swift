import Foundation

var passed = 0
var failed = 0

func check(_ condition: Bool, _ name: String, _ info: String = "") {
    if condition {
        passed += 1
    } else {
        failed += 1
        print("✗ \(name) \(info)")
    }
}

func expectThrows<E: Error & Equatable>(_ name: String, _ expected: E, _ body: () throws -> Void) {
    do {
        try body()
        failed += 1
        print("✗ \(name)（没有抛错）")
    } catch let error as E {
        if error == expected {
            passed += 1
        } else {
            failed += 1
            print("✗ \(name) 得到 \(error)，期望 \(expected)")
        }
    } catch {
        failed += 1
        print("✗ \(name) 抛了别的错误 \(error)")
    }
}

Task { @MainActor in
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("mathcalc-files-tests-\(UUID().uuidString)", isDirectory: true)
    try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }

    // 1) 命名 / 路径
    check(NotebookFiles.title(for: URL(fileURLWithPath: "/tmp/函数题.mcalc")) == "函数题", "title 取文件名去后缀")
    check(NotebookFiles.sanitizedTitle("  a/b:c  ") == "a-b-c", "sanitizedTitle 替换 / 和 :", NotebookFiles.sanitizedTitle("  a/b:c  "))
    check(NotebookFiles.sanitizedTitle("   ") == "未命名", "空白标题回退未命名")
    check(NotebookFiles.isNotebookFile(URL(fileURLWithPath: "/tmp/a.mcalc")), "isNotebookFile 识别小写 mcalc")
    check(NotebookFiles.isNotebookFile(URL(fileURLWithPath: "/tmp/a.MCALC")), "isNotebookFile 大小写不敏感")
    check(!NotebookFiles.isNotebookFile(URL(fileURLWithPath: "/tmp/a.json")), "非 mcalc 不算")

    let dir = root.appendingPathComponent("files", isDirectory: true)
    try! NotebookFiles.ensureDirectory(dir)
    check(fm.fileExists(atPath: dir.path), "ensureDirectory 创建目录")

    let u1 = NotebookFiles.uniqueURL(forTitle: "函数题", in: dir)
    check(u1.lastPathComponent == "函数题.mcalc", "uniqueURL 正常命名", u1.lastPathComponent)
    try! Data("x".utf8).write(to: u1)
    let u2 = NotebookFiles.uniqueURL(forTitle: "函数题", in: dir)
    check(u2.lastPathComponent == "函数题 2.mcalc", "重名自动加 2", u2.lastPathComponent)
    try! Data("x".utf8).write(to: u2)
    let u3 = NotebookFiles.uniqueURL(forTitle: "函数题", in: dir)
    check(u3.lastPathComponent == "函数题 3.mcalc", "再次重名加 3", u3.lastPathComponent)
    let same = NotebookFiles.uniqueURL(forTitle: "函数题", in: dir, excluding: u1)
    check(same.lastPathComponent == "函数题.mcalc", "excluding 不把自己算作冲突", same.lastPathComponent)
    try? fm.removeItem(at: u1)
    try? fm.removeItem(at: u2)

    check(NotebookFiles.nextDefaultTitle(in: dir) == "笔记本 1", "空目录默认标题 笔记本 1")
    try! Data("x".utf8).write(to: dir.appendingPathComponent("笔记本 1.mcalc"))
    try! Data("x".utf8).write(to: dir.appendingPathComponent("笔记本 2.mcalc"))
    check(NotebookFiles.nextDefaultTitle(in: dir) == "笔记本 3", "跳过已有编号", NotebookFiles.nextDefaultTitle(in: dir))

    // 2) 读写 + 扫描 + 排序 + 坏文件
    let scanDir = root.appendingPathComponent("scan", isDirectory: true)
    try! NotebookFiles.ensureDirectory(scanDir)
    let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
    let chatMessages = [
        AIChatMessage(role: "user", text: "为什么？", date: fixedDate),
        AIChatMessage(role: "assistant", text: "因为消元", reasoning: "思考", date: fixedDate.addingTimeInterval(1))
    ]
    let docB = NotebookDocument(
        title: "B 笔记本",
        lines: [
            NotebookLineRecord(latex: "\\begin{cases}x+y=3\\\\x-y=1\\end{cases}", aiAnswerLatex: "x=2", aiSolution: "解答", aiReasoning: "想法", aiChat: chatMessages),
            NotebookLineRecord(latex: "f\\left(x\\right)=x^2")
        ],
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    try! NotebookFiles.write(docB, to: scanDir.appendingPathComponent("B 笔记本.mcalc"))
    let docA = NotebookDocument(title: "A", lines: [NotebookLineRecord(latex: "1+1")])
    try! NotebookFiles.write(docA, to: scanDir.appendingPathComponent("A.mcalc"))
    try! Data("not json".utf8).write(to: scanDir.appendingPathComponent("坏文件.mcalc"))
    try! Data("ignore".utf8).write(to: scanDir.appendingPathComponent("说明.txt"))
    try! Data("hidden".utf8).write(to: scanDir.appendingPathComponent(".隐藏.mcalc"))

    let entries = NotebookFiles.scan(directory: scanDir)
    check(entries.count == 3, "scan 只列出 .mcalc（跳过 txt 与隐藏文件）", "\(entries.map(\.title))")
    let titles = entries.map(\.title)
    check(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, "scan 按标题排序", "\(titles)")
    let entryB = entries.first { $0.title == "B 笔记本" }
    let entryA = entries.first { $0.title == "A" }
    let entryBad = entries.first { $0.title == "坏文件" }
    check(entryB?.lineCount == 2, "有效文件行数", "\(String(describing: entryB?.lineCount))")
    check(entryA?.lineCount == 1, "另一有效文件行数")
    check(entryBad?.lineCount == nil, "坏文件 lineCount 为 nil")
    check(entryB?.modifiedAt != nil, "带修改时间")

    let roundtrip = try! NotebookFiles.read(from: scanDir.appendingPathComponent("B 笔记本.mcalc"))
    check(roundtrip.lines == docB.lines, "read 往返保留全部行与 AI 记录")
    check(roundtrip.title == "B 笔记本", "read 保留标题")

    let dupID = UUID()
    let dupDoc = NotebookDocument(title: "重复行", lines: [
        NotebookLineRecord(id: dupID, latex: "a"),
        NotebookLineRecord(id: dupID, latex: "b")
    ])
    let dupURL = scanDir.appendingPathComponent("重复行.mcalc")
    try! NotebookFiles.write(dupDoc, to: dupURL)
    let dupRead = try! NotebookFiles.read(from: dupURL)
    check(dupRead.lines.count == 2 && dupRead.lines[0].id != dupRead.lines[1].id, "read 清理重复行 id")

    let emptyDoc = NotebookDocument(title: "空", lines: [])
    let emptyURL = scanDir.appendingPathComponent("空.mcalc")
    try! NotebookFiles.write(emptyDoc, to: emptyURL)
    let emptyRead = try! NotebookFiles.read(from: emptyURL)
    check(emptyRead.lines.count == 1 && emptyRead.lines[0].latex == "", "空文件补一条空行")

    let text = String(data: try! Data(contentsOf: scanDir.appendingPathComponent("B 笔记本.mcalc")), encoding: .utf8) ?? ""
    check(text.contains("\"format\" : \"mathcalc.notebook\"") && text.contains("\"version\" : 1") && text.contains("\"lines\" : ["), "写出的 JSON 带格式字段")

    // 3) 格式错误
    expectThrows("空文件 → emptyFile", NotebookFormatError.emptyFile) {
        _ = try NotebookDocument.decode(from: Data())
    }
    expectThrows("非 MathCalc JSON → notMathCalcFile", NotebookFormatError.notMathCalcFile) {
        _ = try NotebookDocument.decode(from: Data(#"{"format":"something.else","version":1}"#.utf8))
    }
    expectThrows("缺 format → notMathCalcFile", NotebookFormatError.notMathCalcFile) {
        _ = try NotebookDocument.decode(from: Data(#"{"title":"x"}"#.utf8))
    }
    expectThrows("未来版本 → unsupportedVersion", NotebookFormatError.unsupportedVersion(99)) {
        _ = try NotebookDocument.decode(from: Data(#"{"format":"mathcalc.notebook","version":99,"title":"x"}"#.utf8))
    }
    do {
        _ = try NotebookDocument.decode(from: Data("{not json".utf8))
        check(false, "坏 JSON 应抛错")
    } catch let error as NotebookFormatError {
        if case .invalidJSON = error { check(true, "坏 JSON → invalidJSON") }
        else { check(false, "坏 JSON → invalidJSON", "\(error)") }
    } catch {
        check(false, "坏 JSON → invalidJSON", "\(error)")
    }
    let minimal = Data(#"{"format":"mathcalc.notebook","version":1,"title":"最简","lines":[{"id":"\#(UUID().uuidString)","latex":"1+1"}]}"#.utf8)
    do {
        let doc = try NotebookDocument.decode(from: minimal)
        check(doc.title == "最简" && doc.lines.count == 1 && doc.lines[0].latex == "1+1", "缺省 id/日期字段时用默认值")
    } catch {
        check(false, "缺省可选字段解码失败：\(error)")
    }
    do {
        _ = try NotebookFiles.read(from: scanDir.appendingPathComponent("坏文件.mcalc"))
        check(false, "坏文件 read 应抛错")
    } catch {
        check(true, "坏文件 read 抛错")
    }

    // 4) 旧内部库迁移
    let legacyDir = root.appendingPathComponent("legacy", isDirectory: true)
    let legacyLibraryURL = root.appendingPathComponent("library.json")
    struct LegacyPayload: Encodable {
        var format = "mathcalc.library"
        var version = 1
        var lastActiveID: UUID?
        var notebooks: [NotebookDocument]
    }
    let n1 = NotebookDocument(title: "草稿", lines: docB.lines)
    let n2 = NotebookDocument(title: "草稿", lines: [NotebookLineRecord(latex: "x^2")])
    let payload = LegacyPayload(lastActiveID: n2.id, notebooks: [n1, n2])
    try! NotebookDocument.encoder().encode(payload).write(to: legacyLibraryURL)

    let last = try! NotebookFiles.migrateLegacyLibrary(contentsOf: legacyLibraryURL, into: legacyDir)
    let migrated = NotebookFiles.scan(directory: legacyDir)
    check(migrated.count == 2, "旧库迁移写出 2 个 .mcalc", "\(migrated.map(\.title))")
    check(Set(migrated.map(\.title)) == Set(["草稿", "草稿 2"]), "旧库重名文件自动编号", "\(migrated.map(\.title))")
    check(last?.lastPathComponent == "草稿 2.mcalc", "迁移返回旧最后激活对应的文件", last?.lastPathComponent ?? "nil")
    let migratedFirst = try! NotebookFiles.read(from: legacyDir.appendingPathComponent("草稿.mcalc"))
    let migratedSecond = try! NotebookFiles.read(from: legacyDir.appendingPathComponent("草稿 2.mcalc"))
    check(migratedFirst.lines == docB.lines, "迁移保留草稿内容 / AI 答案 / 追问")
    check(migratedSecond.lines.first?.latex == "x^2", "迁移保留第二本内容")
    check(migratedFirst.format == "mathcalc.notebook" && migratedFirst.version == 1, "迁移文件是标准 notebook 格式")
    check(migratedFirst.title == "草稿" && migratedSecond.title == "草稿 2", "迁移文件内 title 与文件名一致")

    // 再次迁移到已有同名文件的目录：自动编号不覆盖
    let lastAgain = try! NotebookFiles.migrateLegacyLibrary(contentsOf: legacyLibraryURL, into: legacyDir)
    let again = NotebookFiles.scan(directory: legacyDir)
    check(again.count == 4, "重复迁移自动编号不覆盖", "\(again.map(\.title))")
    check(lastAgain?.lastPathComponent == "草稿 4.mcalc", "重复迁移返回新编号文件", lastAgain?.lastPathComponent ?? "nil")

    // 非法旧库（format 不对）不写出文件
    let badLegacyDir = root.appendingPathComponent("bad-legacy", isDirectory: true)
    let badLegacyURL = root.appendingPathComponent("bad-library.json")
    try! Data(#"{"format":"something.else","version":1,"notebooks":[]}"#.utf8).write(to: badLegacyURL)
    do {
        let result = try NotebookFiles.migrateLegacyLibrary(contentsOf: badLegacyURL, into: badLegacyDir)
        check(result == nil, "非 mathcalc.library 库不迁移")
        check(NotebookFiles.scan(directory: badLegacyDir).isEmpty, "非 mathcalc.library 不写出文件")
    } catch {
        check(false, "非 mathcalc.library 应返回 nil 而不是抛错：\(error)")
    }

    // 5) 类型与扩展名
    check(NotebookDocument.fileExtension == "mcalc", "文件后缀为 mcalc")
    check(!NotebookDocument.contentType.identifier.isEmpty, "mcalc 内容类型可用")

    print("笔记本格式 / 文件测试：\(passed) 通过，\(failed) 失败")
    exit(failed == 0 ? 0 : 1)
}
RunLoop.main.run()
