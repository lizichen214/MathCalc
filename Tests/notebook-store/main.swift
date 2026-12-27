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

Task { @MainActor in
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("mathcalc-store-tests-\(UUID().uuidString)", isDirectory: true)
    let dir = root.appendingPathComponent("workspace", isDirectory: true)
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let defaults = UserDefaults(suiteName: "mathcalc-store-tests-\(UUID().uuidString)")!

    let store = NotebookStore(directory: dir, defaults: defaults)
    var reloadCalls: [(lines: [NotebookLine], focus: UUID?)] = []
    store.reloadWeb = { lines, focus in
        reloadCalls.append((lines, focus))
    }

    // 1) 欢迎页：未打开文件不能编辑，也不能隐式创建文件
    check(store.fileURL == nil, "启动时不打开文件（欢迎页）")
    check(store.lines.isEmpty, "欢迎页没有行")
    check(store.files.isEmpty, "空目录文件列表为空")
    check(store.directory == dir, "目录为传入工作区目录")
    let ghostID = UUID()
    store.handleSync([(ghostID, "1+1")])
    check(store.fileURL == nil, "未新建文件时 handleSync 不生效")
    check(store.lines.isEmpty, "未新建文件时不会产生编辑内容")
    check(NotebookFiles.scan(directory: dir).isEmpty, "未新建文件时不会隐式创建 .mcalc")
    check(reloadCalls.isEmpty, "未打开文件时不触发 Web 加载")
    store.updateLatex(id: ghostID, latex: "2+2")
    check(store.lines.isEmpty, "未打开文件时 updateLatex 不生效")

    // 2) 新建文件：立刻落盘并进入编辑
    let firstURL = store.createAndOpenNotebook()
    let expectedFirst = dir.appendingPathComponent("笔记本 1.mcalc")
    check(firstURL?.standardizedFileURL == expectedFirst.standardizedFileURL, "新建文件为 笔记本 1.mcalc", firstURL?.lastPathComponent ?? "nil")
    check(fm.fileExists(atPath: expectedFirst.path), "新建后文件真实写到磁盘")
    check(store.fileURL?.standardizedFileURL == expectedFirst.standardizedFileURL, "新建后进入该文件")
    check(store.lines.count == 1 && store.lines[0].latex == "", "新文件初始一行空输入")
    check(store.files.count == 1 && store.files[0].title == "笔记本 1" && store.files[0].lineCount == 1, "侧栏列表出现新文件", "\(store.files.map { "\($0.title):\(String(describing: $0.lineCount))" })")
    check(reloadCalls.count == 1 && reloadCalls[0].focus == store.lines[0].id, "新建后触发 Web 加载并聚焦首行")
    if let data = try? Data(contentsOf: expectedFirst), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.title == "笔记本 1" && doc.lines.count == 1 && doc.lines[0].latex == "", "新建文件内容为空笔记本")
    } else {
        check(false, "能读回新建文件")
    }

    // 3) 编辑：每次同步自动写回文件
    let l1 = UUID()
    let l2 = UUID()
    store.handleSync([(l1, "let x = 3"), (l2, "x + 1")])
    check(store.lines.count == 2, "handleSync 保留两行")
    check(store.fileURL?.standardizedFileURL == expectedFirst.standardizedFileURL, "编辑不改变当前文件")
    check(store.files.count == 1 && store.files[0].lineCount == 2, "侧栏行数自动更新", "\(store.files.map { "\($0.title):\(String(describing: $0.lineCount))" })")
    if let data = try? Data(contentsOf: expectedFirst), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.lines.count == 2 && doc.lines[0].latex == "let x = 3", "编辑内容自动写回 .mcalc")
    } else {
        check(false, "能读回编辑后的文件")
    }
    if case .symbolicValue(let symbolic, let approx, _) = store.lines[1].outcome {
        check(symbolic == "x + 1" && abs(approx - 4) < 1e-9, "第二行按既有规则求值（化简式 + 代入值）", "\(store.lines[1].outcome)")
    } else {
        check(false, "第二行按既有规则求值（化简式 + 代入值）", "\(store.lines[1].outcome)")
    }
    check(reloadCalls.count == 1, "普通编辑不触发整页重载")

    // 4) AI 结果写回文件
    store.beginAI(id: l2)
    let answer = AIService.Answer(
        answerLatex: "x = 2",
        solution: "两式相加消元",
        raw: "{}",
        reasoning: "想法",
        model: "test",
        finishReason: "stop",
        elapsed: 0.1
    )
    store.finishAI(id: l2, answer: answer)
    check(store.lines[1].aiStatus == .done && store.lines[1].aiAnswerLatex == "x = 2", "AI 完成写入行状态")
    if let data = try? Data(contentsOf: expectedFirst), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.lines[1].aiAnswerLatex == "x = 2", "AI 答案自动写回 .mcalc")
        check(doc.lines[1].aiSolution == "两式相加消元", "AI 解答自动写回 .mcalc")
    } else {
        check(false, "AI 结果后能读回磁盘文件")
    }

    // 5) ⌘N 新建第二个文件
    guard let secondURL = store.createAndOpenNotebook() else { exit(1) }
    check(secondURL.lastPathComponent == "笔记本 2.mcalc", "再次新建为 笔记本 2.mcalc", secondURL.lastPathComponent)
    check(store.fileURL?.standardizedFileURL == secondURL.standardizedFileURL, "新建后切换到新文件")
    check(store.files.count == 2, "同目录列表出现 2 个文件", "\(store.files.map(\.title))")
    check(store.lines.count == 1 && store.lines[0].latex == "", "新文件是空笔记本")
    check(reloadCalls.count == 2 && reloadCalls[1].focus == store.lines[0].id, "切换文件触发 Web 重载并聚焦首行")
    check(fm.fileExists(atPath: expectedFirst.path), "旧文件保留在磁盘")

    // 6) 在新文件里计算 + AI；再切回第一本
    let l3 = UUID()
    store.handleSync([(l3, "1+1")])
    if case .value(let approx, _) = store.lines[0].outcome {
        check(abs(approx - 2) < 1e-9, "新文件里求值正常")
    } else {
        check(false, "新文件里求值正常", "\(store.lines[0].outcome)")
    }
    store.beginAI(id: l3)
    store.finishAI(id: l3, answer: answer)
    store.openFile(expectedFirst)
    check(store.fileURL?.standardizedFileURL == expectedFirst.standardizedFileURL, "openFile 切回第一本")
    check(store.lines.count == 2 && store.lines[0].latex == "let x = 3", "切回后行内容从文件恢复")
    check(reloadCalls.count == 3 && reloadCalls[2].focus == store.lines[0].id, "切换文件重载 Web")
    if case .symbolicValue = store.lines[1].outcome {
        check(true, "切回后重新求值")
    } else {
        check(false, "切回后重新求值", "\(store.lines[1].outcome)")
    }
    check(store.lines[1].aiStatus == .done && store.lines[1].aiAnswerLatex == "x = 2", "AI 结果从文件恢复")

    store.openFile(secondURL)
    check(store.fileURL?.standardizedFileURL == secondURL.standardizedFileURL, "切到第二本")
    check(store.lines.count == 1 && store.lines[0].latex == "1+1", "第二本行内容正确")
    check(store.lines[0].aiStatus == .done && store.lines[0].aiAnswerLatex == "x = 2", "第二本 AI 状态从文件恢复")

    // 7) 新窗口 / 重启：欢迎页（不自动打开文件），但恢复上次目录与同目录文件列表
    let store2 = NotebookStore(defaults: defaults)
    check(store2.fileURL == nil, "新会话停在欢迎页（不自动打开上次文件）")
    check(store2.lines.isEmpty, "欢迎页没有编辑行")
    check(store2.directory.standardizedFileURL == dir.standardizedFileURL, "新会话恢复上次目录", store2.directory.path)
    check(store2.files.count == 2, "欢迎页侧栏列出同目录文件", "\(store2.files.map(\.title))")

    // 8) 重命名（当前文件 / 非当前文件 / 重名编号 / 空名忽略）
    store.openFile(secondURL)
    let renamed = store.renameFile(at: secondURL, to: "代数")
    let renamedURL = dir.appendingPathComponent("代数.mcalc")
    check(renamed?.standardizedFileURL == renamedURL.standardizedFileURL, "重命名当前文件返回新 URL", "\(String(describing: renamed))")
    check(!fm.fileExists(atPath: secondURL.path) && fm.fileExists(atPath: renamedURL.path), "磁盘上旧文件改名")
    check(store.fileURL?.standardizedFileURL == renamedURL.standardizedFileURL, "当前 fileURL 跟着改")
    check(store.files.contains(where: { $0.title == "代数" }) && !store.files.contains(where: { $0.title == "笔记本 2" }), "侧栏列表跟着改")
    if let data = try? Data(contentsOf: renamedURL), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.title == "代数" && doc.lines.first?.aiAnswerLatex == "x = 2", "改名后文件内 title 更新且内容保留")
    } else {
        check(false, "改名后能读回")
    }
    let firstRenamed = store.renameFile(at: expectedFirst, to: "代数")
    check(firstRenamed?.lastPathComponent == "代数 2.mcalc", "重命名撞名自动加编号", firstRenamed?.lastPathComponent ?? "nil")
    check(store.fileURL?.standardizedFileURL == renamedURL.standardizedFileURL, "重命名非当前文件不影响当前 fileURL")
    check(store.renameFile(at: renamedURL, to: "   ")?.standardizedFileURL == renamedURL.standardizedFileURL, "空名重命名被忽略")

    // 9) 外部增删文件后 refreshFromDisk
    let externalURL = dir.appendingPathComponent("外部.mcalc")
    try! NotebookFiles.write(NotebookDocument(title: "外部", lines: [NotebookLineRecord(latex: "2+2")]), to: externalURL)
    let badURL = dir.appendingPathComponent("损坏.mcalc")
    try! Data("junk".utf8).write(to: badURL)
    try! Data("ignore".utf8).write(to: dir.appendingPathComponent("说明.txt"))
    store.refreshFromDisk()
    check(store.files.contains(where: { $0.title == "外部" && $0.lineCount == 1 }), "refreshFromDisk 扫到外部新增文件")
    check(store.files.contains(where: { $0.title == "损坏" && $0.lineCount == nil }), "坏文件也列出但标为无法读取")
    check(!store.files.contains(where: { $0.title == "说明" }), "非 mcalc 不列出")

    // 打开同目录其他文件 / 坏文件报错
    store.openFile(externalURL)
    check(store.fileURL?.standardizedFileURL == externalURL.standardizedFileURL, "openFile 打开同目录其他文件")
    check(store.lines.count == 1 && store.lines[0].latex == "2+2", "打开外部文件内容正确")
    store.openFile(badURL)
    check(store.errorMessage != nil, "打开坏文件报错误")
    check(store.fileURL?.standardizedFileURL == externalURL.standardizedFileURL, "打开坏文件不改变当前文件")
    store.errorMessage = nil

    // 10) 打开其他目录里的文件：欢迎页切换目录；侧栏扫描新目录
    let dir2 = root.appendingPathComponent("other", isDirectory: true)
    try! NotebookFiles.ensureDirectory(dir2)
    let otherURL = dir2.appendingPathComponent("别处.mcalc")
    try! NotebookFiles.write(NotebookDocument(title: "别处", lines: [NotebookLineRecord(latex: "\\frac12")]), to: otherURL)
    store.openFile(otherURL)
    check(store.directory.standardizedFileURL == dir2.standardizedFileURL, "切换目录后 directory 更新")
    check(store.files.map(\.title) == ["别处"], "侧栏只列新目录里的文件", "\(store.files.map(\.title))")
    check(store.lines.first?.latex == "\\frac12", "打开别处文件内容正确")
    check(reloadCalls.last?.focus == store.lines.first?.id, "跨目录打开重载 Web")

    // 11) 删除文件
    let firstCurrent = firstRenamed ?? dir.appendingPathComponent("代数 2.mcalc")
    store.openFile(firstCurrent)
    store.deleteFile(at: externalURL)
    check(!fm.fileExists(atPath: externalURL.path), "删除非当前文件从磁盘消失")
    check(!store.files.contains(where: { $0.title == "外部" }), "删除非当前文件后侧栏更新")
    check(store.fileURL?.standardizedFileURL == firstCurrent.standardizedFileURL, "删除非当前文件不影响当前")
    store.deleteFile(at: firstCurrent)
    check(!fm.fileExists(atPath: firstCurrent.path), "删除当前文件从磁盘消失")
    check(store.fileURL == nil, "删除当前文件后回到欢迎页")
    check(store.lines.isEmpty, "欢迎页没有编辑行")
    check(store.files.allSatisfy { $0.title != "代数 2" }, "侧栏不再列出被删文件")

    // 外部删除当前文件：refreshFromDisk 回到欢迎页
    store.openFile(otherURL)
    try! fm.removeItem(at: otherURL)
    store.refreshFromDisk()
    check(store.fileURL == nil, "当前文件被外部删除后回到欢迎页")
    check(store.errorMessage == nil, "外部删除不报错")

    // 12) ⌘S 立即保存 + ⇧⌘S 另存为
    store.openFile(renamedURL)
    let l4 = UUID()
    store.handleSync([(l4, "let x = 5")])
    store.updateLatex(id: l4, latex: "let x = 6")
    store.persistNow()
    if let data = try? Data(contentsOf: renamedURL), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.lines.first?.latex == "let x = 6", "persistNow（⌘S）立即写回文件")
    } else {
        check(false, "能读回 ⌘S 后的文件")
    }
    let copyURL = dir2.appendingPathComponent("副本.mcalc")
    let saved = store.saveAs(to: copyURL)
    check(saved, "saveAs 返回成功")
    check(fm.fileExists(atPath: copyURL.path), "另存为写出新文件")
    check(fm.fileExists(atPath: renamedURL.path), "另存为保留原文件")
    check(store.fileURL?.standardizedFileURL == copyURL.standardizedFileURL, "另存为后切换到新文件")
    check(store.directory.standardizedFileURL == dir2.standardizedFileURL, "另存为后侧栏切到新目录")
    check(store.files.contains(where: { $0.title == "副本" }), "新目录列表包含另存为文件")
    if let data = try? Data(contentsOf: copyURL), let doc = try? NotebookDocument.decode(from: data) {
        check(doc.title == "副本" && doc.lines.first?.latex == "let x = 6", "另存为文件内容与标题正确")
    } else {
        check(false, "能读回另存为文件")
    }
    check(store.activeLineID == l4, "另存为保持当前行")

    print("笔记本会话 / 外部文件测试：\(passed) 通过，\(failed) 失败")
    exit(failed == 0 ? 0 : 1)
}
RunLoop.main.run()
