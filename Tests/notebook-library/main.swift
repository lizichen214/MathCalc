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
    let root = fm.temporaryDirectory.appendingPathComponent("mathcalc-library-tests-\(UUID().uuidString)", isDirectory: true)
    try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }

    // 1) 旧版 UserDefaults 草稿迁移成「草稿」
    let legacyJSONKey = "notebook.draft.lines.v1"
    let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
    let legacyMessages = [
        AIChatMessage(role: "user", text: "为什么？", date: fixedDate),
        AIChatMessage(role: "assistant", text: "因为消元", reasoning: "思考", date: fixedDate.addingTimeInterval(1))
    ]
    let legacy: [[String: Any]] = [[
        "id": UUID().uuidString,
        "latex": "\\begin{cases}x+y=3\\\\x-y=1\\end{cases}",
        "aiAnswerLatex": "x = 2,\\ y = 1",
        "aiSolution": "两式相加",
        "aiReasoning": "推理",
        "aiChat": legacyMessages.map { msg -> [String: Any] in
            var dict: [String: Any] = ["id": msg.id.uuidString, "role": msg.role, "text": msg.text, "date": msg.date.timeIntervalSinceReferenceDate]
            if let reasoning = msg.reasoning { dict["reasoning"] = reasoning }
            return dict
        }
    ]]
    let legacyData = try! JSONSerialization.data(withJSONObject: legacy)
    UserDefaults.standard.set(legacyData, forKey: legacyJSONKey)

    let dirA = root.appendingPathComponent("A", isDirectory: true)
    let libA = NotebookLibrary(directory: dirA)
    UserDefaults.standard.removeObject(forKey: legacyJSONKey)
    check(libA.notebooks.count == 1 && libA.notebooks[0].title == "草稿", "旧草稿迁移为「草稿」", "\(libA.notebooks.map(\.title))")
    check(libA.notebooks[0].lines.count == 1, "迁移保留 1 条旧行")
    check(libA.notebooks[0].lines.first?.latex == "\\begin{cases}x+y=3\\\\x-y=1\\end{cases}", "迁移 LaTeX 保留")
    check(libA.notebooks[0].lines.first?.aiAnswerLatex == "x = 2,\\ y = 1", "迁移 AI 答案保留")
    check(libA.notebooks[0].lines.first?.aiChat?.count == 2, "迁移追问记录保留")
    check(libA.notebooks[0].lines.first?.aiChat?.last?.reasoning == "思考", "迁移追问思考过程保留")
    check(fm.fileExists(atPath: dirA.appendingPathComponent("library.json").path), "本地库写盘 library.json")
    check(libA.lastActiveID == libA.notebooks[0].id, "迁移后 lastActiveID 指向草稿")

    // 2) 重新加载本地库
    let libA2 = NotebookLibrary(directory: dirA)
    check(libA2.notebooks.count == 1 && libA2.notebooks[0].lines.first?.aiAnswerLatex == "x = 2,\\ y = 1", "重新打开本地库保留内容")
    check(libA2.lastActiveID == libA.notebooks[0].id, "重新打开保留 lastActiveID")

    // 3) 新建笔记本：默认名递增、重名自动编号
    let id1 = libA2.createNotebook()
    check(libA2.notebooks.count == 2, "新建后共 2 本")
    check(libA2.document(for: id1)?.title == "笔记本 1", "第一本新笔记本默认名", libA2.document(for: id1)?.title ?? "")
    check(libA2.document(for: id1)?.lines.count == 1 && libA2.document(for: id1)?.lines.first?.latex == "", "新笔记本初始为一条空行")
    let id2 = libA2.createNotebook()
    check(libA2.document(for: id2)?.title == "笔记本 2", "第二本新笔记本默认名", libA2.document(for: id2)?.title ?? "")
    let id3 = libA2.createNotebook(title: "笔记本 1")
    check(libA2.document(for: id3)?.title == "笔记本 1 2", "显式重名自动加编号", libA2.document(for: id3)?.title ?? "")
    check(libA2.document(for: id3)?.id != id1, "新建分配不同 id")
    check(libA2.lastActiveID == id3, "新建后 lastActiveID 指向新本")

    // 4) updateLines 落盘 + 重新加载
    let updated = [
        NotebookLineRecord(id: UUID(), latex: "let x = 3"),
        NotebookLineRecord(id: UUID(), latex: "x^2 + 1")
    ]
    libA2.updateLines(id: id1, lines: updated)
    let libA3 = NotebookLibrary(directory: dirA)
    check(libA3.document(for: id1)?.lines == updated, "updateLines 持久化并在重开后保留")
    check(libA3.document(for: id1)?.updatedAt != nil, "updateLines 更新 updatedAt")
    let beforeUpdated = libA3.document(for: id1)?.updatedAt
    libA3.updateLines(id: id1, lines: updated)
    check(libA3.document(for: id1)?.updatedAt == beforeUpdated, "行内容无变化时 updateLines 提前返回")

    // 5) 重命名 / 重名编号 / 空名忽略
    libA3.renameNotebook(id: id1, title: "物理")
    check(libA3.document(for: id1)?.title == "物理", "重命名生效")
    libA3.renameNotebook(id: id2, title: "物理")
    check(libA3.document(for: id2)?.title == "物理 2", "重命名撞名自动加编号", libA3.document(for: id2)?.title ?? "")
    libA3.renameNotebook(id: id1, title: "   ")
    check(libA3.document(for: id1)?.title == "物理", "空白重命名被忽略")
    let libA4 = NotebookLibrary(directory: dirA)
    check(libA4.document(for: id1)?.title == "物理" && libA4.document(for: id2)?.title == "物理 2", "重命名持久化")

    // 6) 导出 / 导入 .mcalc
    let chatLineID = UUID()
    let exportLines = [
        NotebookLineRecord(id: chatLineID, latex: "\\begin{cases}x+y=3\\\\x-y=1\\end{cases}", aiAnswerLatex: "x=2", aiSolution: "解答", aiReasoning: "想法", aiChat: legacyMessages),
        NotebookLineRecord(id: UUID(), latex: "f\\\\left(x\\\\right)=x^2")
    ]
    libA4.updateLines(id: id2, lines: exportLines)
    let exportURL = root.appendingPathComponent("函数题.mcalc")
    try! libA4.exportNotebook(id: id2, to: exportURL)
    let raw = try! Data(contentsOf: exportURL)
    let decoded = try! NotebookDocument.decode(from: raw)
    check(decoded.format == "mathcalc.notebook" && decoded.version == 1, "导出文件包含格式标识与版本")
    check(decoded.title == "物理 2" && decoded.lines == exportLines, "导出内容与笔记本一致")
    let text = String(data: raw, encoding: .utf8) ?? ""
    check(text.contains("\"format\" : \"mathcalc.notebook\"") && text.contains("\"version\" : 1") && text.contains("\"lines\" : ["), "导出文件是带格式字段的 JSON")

    let dirB = root.appendingPathComponent("B", isDirectory: true)
    let libB = NotebookLibrary(directory: dirB)
    let importedID = try! libB.importNotebook(from: exportURL)
    let imported = libB.document(for: importedID)
    check(imported != nil && imported!.id != id2, "导入生成新 id（不与原笔记本冲突）")
    check(imported?.title == "物理 2", "导入保留标题")
    check(imported?.lines == exportLines, "导入保留全部行 / AI 答案 / 追问")
    check(libB.lastActiveID == importedID, "导入后设为最近激活")
    let importedAgainID = try! libB.importNotebook(from: exportURL)
    check(libB.document(for: importedAgainID)?.title == "物理 2 2", "重复导入标题自动编号", libB.document(for: importedAgainID)?.title ?? "")

    // 重复行 id 的导入文件会被清理
    let dupID = UUID()
    let dupDoc = NotebookDocument(title: "重复行", lines: [
        NotebookLineRecord(id: dupID, latex: "a"),
        NotebookLineRecord(id: dupID, latex: "b")
    ])
    let dupURL = root.appendingPathComponent("dup.mcalc")
    try! dupDoc.encoded().write(to: dupURL)
    let dupImportedID = try! libB.importNotebook(from: dupURL)
    let dupLines = libB.document(for: dupImportedID)?.lines ?? []
    check(dupLines.count == 2 && dupLines[0].id != dupLines[1].id, "重复行 id 导入时重新分配")

    // 空行文件的导入补一条空行
    let emptyDoc = NotebookDocument(title: "空本", lines: [])
    let emptyURL = root.appendingPathComponent("empty.mcalc")
    try! emptyDoc.encoded().write(to: emptyURL)
    let emptyImportedID = try! libB.importNotebook(from: emptyURL)
    check(libB.document(for: emptyImportedID)?.lines.count == 1, "空笔记本导入补一条空行")

    // 7) 格式错误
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
        if case .invalidJSON = error {
            check(true, "坏 JSON → invalidJSON")
        } else {
            check(false, "坏 JSON → invalidJSON", "\(error)")
        }
    } catch {
        check(false, "坏 JSON → invalidJSON", "\(error)")
    }
    let badURL = root.appendingPathComponent("bad.mcalc")
    try! Data("{oops".utf8).write(to: badURL)
    let countBeforeBad = libB.notebooks.count
    do {
        _ = try libB.importNotebook(from: badURL)
        check(false, "坏文件导入应抛错")
    } catch {
        check(libB.notebooks.count == countBeforeBad, "坏文件导入不改变库")
    }

    // 缺省可选字段的容错解码
    let minimal = Data(#"{"format":"mathcalc.notebook","version":1,"title":"最简","lines":[{"id":"\#(UUID().uuidString)","latex":"1+1"}]}"#.utf8)
    do {
        let doc = try NotebookDocument.decode(from: minimal)
        check(doc.title == "最简" && doc.lines.count == 1 && doc.lines[0].latex == "1+1", "缺省 id/日期字段时用默认值")
    } catch {
        check(false, "缺省可选字段解码失败：\(error)")
    }

    // 8) 删除
    let dirC = root.appendingPathComponent("C", isDirectory: true)
    let libC = NotebookLibrary(directory: dirC)
    check(libC.notebooks.count == 1, "全新库有一本默认草稿")
    let singleDelete = libC.deleteNotebook(id: libC.notebooks[0].id)
    check(libC.notebooks.count == 1 && singleDelete == libC.notebooks[0].id, "只剩一本时不可删除")
    let keepID = libC.notebooks[0].id
    let extraID = libC.createNotebook()
    let fallback = libC.deleteNotebook(id: extraID)
    check(libC.notebooks.count == 1 && fallback == keepID, "删除当前本后回退到剩余本")
    check(libC.document(for: extraID) == nil, "删除后文档不存在")
    let libC2 = NotebookLibrary(directory: dirC)
    check(libC2.notebooks.count == 1 && libC2.document(for: keepID) != nil, "删除结果持久化")

    // 9) 类型与扩展名
    check(NotebookDocument.fileExtension == "mcalc", "文件后缀为 mcalc")
    check(!NotebookDocument.contentType.identifier.isEmpty, "mcalc 内容类型可用")

    print("笔记本格式 / 库测试：\(passed) 通过，\(failed) 失败")
    exit(failed == 0 ? 0 : 1)
}
RunLoop.main.run()
