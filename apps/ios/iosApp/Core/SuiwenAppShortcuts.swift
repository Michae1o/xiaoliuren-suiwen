import Foundation
#if canImport(AppIntents)
import AppIntents

/// Siri / 快捷指令 / iPhone 操作按钮 原生问卦入口（无需打开 App 即可通过系统弹窗打字或语音口述所问）。
/// 走完整流程：弹窗收所问 → 同源 `JudgeEngine` 排盘 → 若已配模型则静默调用 `LlmService.chatOnce` 解卦
/// → 写入 `RecStore` 卦例本并实时刷新桌面小组件。
@available(iOS 17.0, *)
struct AskSuiwenIntent: AppIntent {
    static var title: LocalizedStringResource = "向遂问问一卦"
    static var description = IntentDescription("通过系统原生弹窗或语音输入所问之事，原地起卦并请模型解卦，同时更新桌面小组件。")
    static var openAppWhenRun: Bool = false

    @Parameter(
        title: "所问之事",
        description: "具体想问的事情，例如「这次面试能过吗」",
        requestValueDialog: IntentDialog("想问什么事？")
    )
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("向遂问问 \(\.$question)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return .result(dialog: IntentDialog("请先写明具体所问之事，不疑不占。"))
        }

        let now = Date()
        let cast = JudgeEngine.castByClock(date: now)
        guard cast.g.count >= 3 else {
            return .result(dialog: IntentDialog("起卦未能完成，请稍后再试。"))
        }

        let catKey = JudgeEngine.autoCat(q)
        let catName = JudgeData.CATS[catKey]?.name ?? "通用"
        let ctx = JudgeEngine.buildContext(q: q, bg: "", catKey: catKey, cast: cast)
        let blocks = JudgeEngine.buildBlocks(ctx)
        let quickRaw = QuickRead.run(ctx, now: now)
        let quickBrief = WidgetDivination.cleanQuickBrief(quickRaw, maxChars: 40)

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = fmt.string(from: now)

        let gua = "\(cast.g[0]) · \(cast.g[1]) · \(cast.g[2])　\(cast.ziName)时"
        let grade = WidgetJxGrade.of(palace: cast.g[2])

        // 1) 写入卦例本，获得记录 ID
        let recId = RecStore.add(
            q: q, bg: "", gua: gua, cat: catName, catKey: catKey,
            src: cast.src, zi: cast.zi, quick: quickRaw
        )

        let cfg = LlmService.loadConfig()
        let canCallModel = LlmService.missing(cfg).isEmpty

        // 2) 先把落宫推上桌面小组件
        WidgetSharedStore.saveLatestCase(WidgetCaseSnapshot(
            id: recId, q: q, gua: gua,
            g1: cast.g[0], g2: cast.g[1], g3: cast.g[2],
            zi: cast.zi, ziName: cast.ziName, cat: catName,
            quickBrief: quickBrief, stamp: stamp, jxGrade: grade,
            statusBadge: canCallModel ? "解卦中…" : "本机速断"
        ))

        var finalBrief = quickBrief
        var finalBadge = "本机速断"

        // 3) 若已配置大模型，原地获取完整模型断辞并回写卦例本与小组件
        if canCallModel {
            let userPrompt = ReadingPrompt.readingPrompt(ctx, blocks: blocks)
            if let raw = try? await LlmService.chatOnce(cfg: cfg, sys: AppEnv.sysPrompt, user: userPrompt, timeout: 22) {
                let tidy = JudgeEngine.tidyDuanci(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tidy.isEmpty {
                    RecStore.updateDuanci(id: recId, text: tidy, model: true)
                    let lead = WidgetDivination.cleanQuickBrief(tidy, maxChars: 42)
                    if !lead.isEmpty { finalBrief = lead }
                    finalBadge = "模型已解"
                }
            }
        }

        WidgetSharedStore.saveLatestCase(WidgetCaseSnapshot(
            id: recId, q: q, gua: gua,
            g1: cast.g[0], g2: cast.g[1], g3: cast.g[2],
            zi: cast.zi, ziName: cast.ziName, cat: catName,
            quickBrief: finalBrief, stamp: stamp, jxGrade: grade,
            statusBadge: finalBadge
        ))

        let spoken = "\(cast.g[0])、\(cast.g[1])、\(cast.g[2])（\(cast.ziName)时）。\(finalBrief)"
        return .result(dialog: IntentDialog(stringLiteral: spoken))
    }
}

@available(iOS 17.0, *)
struct SuiwenAppShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskSuiwenIntent(),
            phrases: [
                "用\(.applicationName)问一卦",
                "在\(.applicationName)起一卦",
                "向\(.applicationName)问事"
            ],
            shortTitle: "遂问一占",
            systemImageName: "sparkles"
        )
    }
}
#endif
