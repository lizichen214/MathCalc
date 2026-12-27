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
    try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }

    UserDefaults.standard.removeObject(forKey: "notebook.draft.lines.v1")
    let lib = NotebookLibrary(directory: root)
    let store = NotebookStore(library: lib)

    let firstID = lib.notebooks[0].id
    check(store.notebookID == firstID, "store 初始打开库中第一本")
    check(store.lines.count == 1 && store.lines[0].latex == "", "初始是一行空输入")

    var reloadCalls: [(lines: [NotebookLine], focus: UUID?)] = []
    store.reloadWeb = { lines, focus in
        reloadCalls.append((lines, focus))
    }

    // 编辑第一本：两行，含 let 定义；求值 + 持久化到库
    let l1 = UUID()
    let l2 = UUID()
    store.handleSync([(l1, "let x = 3"), (l2, "x + 1")])
    check(store.lines.count == 2, "handleSync 保留两行")
    check(lib.document(for: firstID)?.lines.count == 2, "每本的行落盘到库")
    check(lib.document(for: firstID)?.lines[0].latex == "let x = 3", "库保存第一行文本")
    if case .symbolicValue(let symbolic, let approx, _) = store.lines[1].outcome {
        check(symbolic == "x + 1" && abs(approx - 4) < 1e-9, "第二行按既有规则求值（化简式 + 代入值）", "\(store.lines[1].outcome)")
    } else {
        check(false, "第二行按既有规则求值（化简式 + 代入值）", "\(store.lines[1].outcome)")
    }
    check(reloadCalls.isEmpty, "普通编辑不触发整页重载")

    // ⌘N：新建并切到新笔记本
    let secondID = store.createAndOpenNotebook()
    check(secondID != firstID, "新建笔记本分配新 id")
    check(store.notebookID == secondID, "新建后当前 notebookID 指向新本")
    check(lib.notebooks.count == 2 && lib.document(for: secondID)?.title == "笔记本 1", "新本进库且默认名正确")
    check(store.lines.count == 1 && store.lines[0].latex == "", "切到新本后是空笔记本")
    check(reloadCalls.count == 1 && reloadCalls[0].focus == store.lines[0].id, "切换触发 Web 重载并聚焦首行")
    check(lib.document(for: firstID)?.lines.count == 2, "切换前旧本内容已落盘")

    // 在新本里计算 + AI 结果
    let l3 = UUID()
    store.handleSync([(l3, "1+1")])
    check(store.lines.count == 1 && store.lines[0].latex == "1+1", "新本可编辑")
    if case .value(let approx, _) = store.lines[0].outcome {
        check(abs(approx - 2) < 1e-9, "新本行求值正常")
    } else {
        check(false, "新本行求值正常", "\(store.lines[0].outcome)")
    }
    store.beginAI(id: l3)
    let answer = AIService.Answer(
        answerLatex: "x = 2",
        solution: "两式相加消元",
        raw: "{}",
        reasoning: "想法",
        model: "test",
        finishReason: "stop",
        elapsed: 0.1
    )
    store.finishAI(id: l3, answer: answer)
    check(store.lines[0].aiStatus == .done && store.lines[0].aiAnswerLatex == "x = 2", "AI 完成写入行状态")
    check(lib.document(for: secondID)?.lines.first?.aiAnswerLatex == "x = 2", "AI 结果落盘到库")
    check(lib.document(for: secondID)?.lines.first?.aiSolution == "两式相加消元", "AI 解答落盘到库")

    // 切回第一本：行内容与求值都恢复
    store.openNotebook(firstID)
    check(store.notebookID == firstID, "切回第一本")
    check(store.lines.count == 2 && store.lines[0].latex == "let x = 3", "切回后行内容正确")
    check(reloadCalls.count == 2 && reloadCalls[1].focus == store.lines[0].id, "切回也重载 Web")
    if case .symbolicValue = store.lines[1].outcome {
        check(true, "切回后重新求值")
    } else {
        check(false, "切回后重新求值", "\(store.lines[1].outcome)")
    }
    check(store.lines[0].aiStatus == .idle, "没跑过 AI 的行仍是 idle")

    // 再切到第二本：AI 完成状态与答案从库恢复
    store.openNotebook(secondID)
    check(store.lines.count == 1 && store.lines[0].latex == "1+1", "切到第二本行内容正确")
    check(store.lines[0].aiStatus == .done && store.lines[0].aiAnswerLatex == "x = 2", "AI 完成状态从库恢复")
    check(store.lines[0].aiSolution == "两式相加消元", "AI 解答从库恢复")

    // 新窗口：再来一个 store，默认落在最近激活的笔记本
    let store2 = NotebookStore(library: lib)
    check(store2.notebookID == secondID, "新窗口默认打开最近激活的笔记本")
    check(store2.lines.count == 1 && store2.lines[0].aiAnswerLatex == "x = 2", "新窗口载入该本内容")
    let thirdID = store2.createAndOpenNotebook()
    check(store2.notebookID == thirdID && lib.document(for: thirdID)?.title == "笔记本 2", "第二窗口新建笔记本编号递增")
    check(store2.lines.count == 1 && store2.lines[0].latex == "", "第二窗口新本为空")

    // 删除当前本：ContentView 流程 = library 删除拿 fallback，再 store.openNotebook
    let fallback = lib.deleteNotebook(id: thirdID)
    check(fallback != nil && fallback != thirdID, "删除当前本返回一个剩余本")
    if let fallback {
        store2.openNotebook(fallback)
        check(store2.notebookID == fallback, "删除后当前窗口切到剩余本")
        check(lib.document(for: thirdID) == nil, "被删本不再在库里")
        check(store2.lines.count >= 1, "剩余本有行")
    }

    // 更新文本并 persistNow（导出前保险）
    store.openNotebook(firstID)
    store.updateLatex(id: l1, latex: "let x = 5")
    store.persistNow()
    check(lib.document(for: firstID)?.lines[0].latex == "let x = 5", "updateLatex + persistNow 落盘")
    if case .symbolicValue(let symbolic, let approx, _) = store.lines[1].outcome {
        check(symbolic == "x + 1" && abs(approx - 6) < 1e-9, "改定义后重算（x=5 → 6）")
    } else {
        check(false, "改定义后重算（x=5 → 6）", "\(store.lines[1].outcome)")
    }

    print("笔记本会话 / 多本切换测试：\(passed) 通过，\(failed) 失败")
    exit(failed == 0 ? 0 : 1)
}
RunLoop.main.run()
