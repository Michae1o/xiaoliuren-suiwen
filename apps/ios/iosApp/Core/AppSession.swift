import SwiftUI
import UIKit

/// 草稿随进程保留。只有保存后，模型请求才读取新配置。
final class ModelDraft: ObservableObject {
    @Published var draft = LlmService.loadConfig()
    @Published var models: [String] = []
    @Published var selectedCustom = ""

    func clear() {
        draft = LlmConfig()
        models = []
        selectedCustom = ""
    }
}

/// 只让断辞和追问订阅逐段输出，避免每次网络回调都让整条翻页轨道失效。
@MainActor
final class ReadingOutput: ObservableObject {
    @Published var modelText = ""
    @Published var followItems: [(q: String, a: String)] = []
    @Published var followInput = ""
}

/// 全局状态机（纯 Swift 原生版，彻底替代 Kuikly 侧 Session / AskBridge / DrawerBridge / RootPage）。
@MainActor
final class AppSession: ObservableObject {

    // MARK: - 共享子模型（直接复用既有原生 UI 组件）
    let modelEditor = ModelDraft()
    let skin = SkinStore()
    let ask = AskCardModel()
    let drawer = DrawerModel()
    let skinMenu = SkinMenuModel()
    let toast = ToastModel()
    let recall = RecallState.shared
    @Published var revealModelKey = false
    var guideStart = 0

    // MARK: - 页面导航与浮层
    /// 0 = 壹·问卦, 1 = 贰·排盘, 2 = 叁·断辞
    @Published var page: Int = 0
    // 从引导或缺配置提示直达模型页时，返回原来的操作位置。
    enum SettingsEntry { case overview, model }
    @Published var settingsEntry: SettingsEntry? {
        didSet { if settingsEntry == nil { revealModelKey = false } }
    }
    var showSettings: Bool { settingsEntry != nil }
    @Published var showGuide: Bool = false
    @Published var showSplash: Bool = true
    @Published var splashExiting = false
    @Published var cardReveal: Bool = false
    @Published var seedHandoff = false
    @Published var castFxPlaying: Bool = false
    @Published var swipeUnlocked: Bool = false
    /// 原生起卦卡在屏幕上的精确矩形（pt），由 NativeAskCard 上报，供开屏球形变落地
    @Published var askCardRect: CGRect = .zero

    // MARK: - 当前这一卦
    @Published var currentCast: CastResult? = nil
    @Published var currentCtx: JudgeContext? = nil
    @Published var currentBlocks: [JudgeBlock] = []
    @Published var currentRecId: String = ""
    @Published var quickText: String = ""
    let output = ReadingOutput()
    @Published private(set) var readingPhase: ReadingPhase = .idle
    var modelBusy: Bool { readingPhase != .idle }
    @Published var modelError: String = ""
    @Published var modelDone = false
    @Published var modelStatus = ""
    @Published private(set) var readingPending = false
    @Published var suggesting = false
    @Published var llmCfg: LlmConfig = LlmService.loadConfig()

    // MARK: - 叁页追问
    @Published var followSuggestions: [String] = []
    @Published var followBusy: Bool = false
    @Published var followNote = ""

    private let readingJobs = ReadingJobs()
    private var followTasks: [String: Task<Void, Never>] = [:]
    private var reviewTasks: [String: Task<Void, Never>] = [:]
    private var suggestionTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    var hasModelConfigured: Bool {
        LlmService.missing(llmCfg).isEmpty
    }

    init() {
        let now = Date()
        let cal = Calendar.current
        ask.year = cal.component(.year, from: now)
        ask.month = cal.component(.month, from: now)
        ask.day = cal.component(.day, from: now)
        let autoTest = (KVStore.get("xlr-autotest") == "1")
        if autoTest {
            #if targetEnvironment(simulator)
            // 测试卦例只注册为本次进程的缺省值，不写入或替换用户记录。
            if let records = ProcessInfo.processInfo.environment["SUIWEN_UI_CASES"] {
                UserDefaults.standard.register(defaults: ["xlr-k-llm.xlr-cases": records])
            }
            #endif
            showSplash = false
            cardReveal = true
            showGuide = false
        }
        ask.refreshClock()
        refreshGreeting()
        skin.sync(to: ask)
        syncFromWidgetIfNeeded()
        syncLatestCaseToWidget()

        readingJobs.onChange = { [weak self] id, progress in self?.readingChanged(id, progress) }
        installObservers()
        pushTopBar()
    }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }

    func finishSplash() {
        showSplash = false
        cardReveal = true
        pushTopBar()
        let onboard = KVStore.get("xlr-onboarded-2") ?? ""
        if onboard.isEmpty && KVStore.get("xlr-autotest") != "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self] in
                guard let self else { return }
                withAnimation(.easeOut(duration: 0.22)) { self.showGuide = true }
                self.pushTopBar()
            }
        }
    }

    // MARK: - 问候语（1:1 复刻 YiPage.kt 十二时辰本名 + 别名随机造句）

    private static let shichen: [(String, [String])] = [
        ("夜半", ["子夜", "夜分", "中夜", "未旦", "宵分"]),
        ("鸡鸣", ["荒鸡"]),
        ("平旦", ["平明", "旦明", "黎明", "早旦", "日旦", "昧旦", "早晨", "早朝", "昧爽", "旦日", "旦时"]),
        ("日出", ["日上", "日生", "日始", "日晞", "旭日", "破晓"]),
        ("食时", ["早食", "宴食", "蚤食"]),
        ("隅中", ["日禺", "禺中"]),
        ("日中", ["日正", "日午", "日高", "正午", "亭午", "日当午"]),
        ("日昳", ["日昃", "日仄", "日侧", "日跌", "日斜"]),
        ("晡时", ["馎时", "日馎", "日稷", "夕食"]),
        ("日入", ["日没", "日沉", "日西", "日落", "日逝", "日晏", "日旰", "日晦", "傍晚"]),
        ("黄昏", ["日夕", "日末", "日暮", "日晚", "日闇", "日堕", "日曛", "曛黄"]),
        ("人定", ["定昏", "夤夜"]),
    ]

    private static let greetSubPool: [String] = [
        "嘘——六宫已列，说吧。",
        "六宫在侧，静候一问。",
        "卦可通神，但吐实情。",
        "天地不语，六神指路。",
        "神明默会，静听起落。",
        "机发于心，动于毫芒。",
        "疑而不决，卦以决疑。",
        "当下即是局，信手便成占。",
        "事有前因，落盘见分晓。",
        "莫道无常，数在指掌间。",
        "心诚则灵，心静则明。",
        "起一念，动一机，问便问了。",
        "吉凶悔吝，总有去处。",
        "凝神定虑，不过求个心安。",
        "卦不空起，问过便放下。",
        "一动一应，冥冥自有定数。",
    ]

    func refreshGreeting() {
        let h = Calendar.current.component(.hour, from: Date())
        let zc = Self.shichen[((h + 1) / 2) % 12]
        let pool = [zc.0] + zc.1
        let w = pool.randomElement() ?? zc.0
        let tpls = [
            "坐对\(w)，何事悬而未决？",
            "转眼\(w)，何必独自悬心。",
            "逢此\(w)，且把心事说清楚。",
            "时至\(w)，心里动了哪一念？",
            "独坐\(w)，所向可有定数？",
            "此刻\(w)，你动了哪一桩念头？",
            "恰是\(w)，心念一转便成卦。",
            "借这\(w)机缘，探一句分明。",
            "正当\(w)，求吉凶还是问归期？",
            "因缘逢\(w)，信手起一课吧。",
            "\(w)已过半，心里的结慢慢解。",
            "且趁\(w)，说来与六宫听听。",
            "\(w)风息，但问无妨。",
            "莫负\(w)，一疑一问见端倪。",
            "天时在\(w)，遂问替你掌灯。",
            "\(w)时分，想问什么？",
            "此刻正是\(w)，问一句吧。",
            "\(w)方至，一事一卦方见灵验。",
        ]
        let main = (tpls.randomElement() ?? "\(w)时分，想问什么？")
            .replacingOccurrences(of: "，", with: "，\n")
        ask.greet1 = main
        ask.greet2 = Self.greetSubPool.randomElement() ?? "疑而不决，卦以决疑。"
    }

    // MARK: - 顶栏与皮肤同步

    func pushTopBar(glyph: String? = nil, covered: Bool = false) {
        let (step, label): (String, String)
        switch page {
        case 1:  (step, label) = ("贰", "起卦")
        case 2:  (step, label) = ("叁", "断卦")
        default: (step, label) = ("壹", "问卦")
        }
        let hidden = showSplash || castFxPlaying || showSettings || showGuide || drawer.open || covered
        NotificationCenter.default.post(
            name: Notification.Name("xlrTopBar"),
            object: nil,
            userInfo: [
                "step": glyph ?? step,
                "label": label,
                "dark": skin.isDark,
                "hidden": hidden
            ]
        )
    }

    func applySkin(_ key: String) {
        skin.apply(key)
        skin.sync(to: ask)
        pushTopBar()
    }

    func toggleDayNight() {
        xlrEndEditing()
        skin.toggleDayNight()
        skin.sync(to: ask)
        pushTopBar()
    }

    func openSkinMenu() {
        xlrEndEditing()
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
            skinMenu.open.toggle()
        }
    }

    func showToast(_ msg: String) {
        toast.show(msg)
    }

    func refreshDrawer() {
        drawer.load(noModel: !hasModelConfigured)
        syncLatestCaseToWidget()
    }

    func openDrawer() {
        xlrEndEditing()
        refreshDrawer()
        drawer.ensureMounted()
        drawer.open = true
        pushTopBar()
    }

    func closeDrawer() {
        drawer.open = false
        pushTopBar()
    }

    func openReading(_ url: URL) {
        guard let id = ReadingLink.recordID(url), let record = RecStore.record(id: id),
              (record["deleted"] ?? "").isEmpty else { return }
        if currentRecId != id || currentCast == nil || currentCtx == nil {
            guard let reading = ReadingPrompt.castAndContextFromRecord(record) else {
                showToast("这一卦的排盘资料不完整。")
                return
            }
            restoreReading(record, id: id, cast: reading.cast, context: reading.context)
        }

        xlrEndEditing()
        showSplash = false
        splashExiting = false
        showGuide = false
        cardReveal = true
        settingsEntry = nil
        castFxPlaying = false
        skinMenu.open = false
        drawer.open = false
        recall.report = nil
        PickerCenter.shared.finish(cancelled: true)
        swipeUnlocked = true
        page = 2
        pushTopBar()
        if UIApplication.shared.applicationState == .active {
            generateFollowSuggestionsIfNeeded()
        }
    }

    private func restoreReading(_ record: RawRec, id: String, cast: CastResult, context: JudgeContext) {
        clearReading()
        currentRecId = id
        currentCast = cast
        currentCtx = context
        currentBlocks = JudgeEngine.buildBlocks(context)

        let savedAnswer = record["duanci"] ?? ""
        if record["ans"] == "model" {
            output.modelText = savedAnswer
            modelDone = true
            modelStatus = "模型已解"
        } else {
            quickText = savedAnswer
            let progress = readingJobs.progress(id)
            if let draft = progress?.draft ?? ReadingDraft.load(id) {
                output.modelText = draft.text
                modelError = draft.note
                readingPending = !draft.ticket.isEmpty
                if progress == nil && !draft.text.isEmpty {
                    modelStatus = "解卦尚未完成"
                }
            }
            if progress?.phase.running == true { readingPhase = .start() }
        }

        output.followItems = RecStore.decodeThread(record["thread"]).map { (q: $0[0], a: $0[1]) }
        if let pending = drawer.activity.pending[id] {
            output.followItems.append((q: pending.question, a: pending.answer))
            followBusy = true
        } else if let error = drawer.activity.followErrors[id] {
            followNote = error.message
            output.followInput = error.question
        }
    }

    // MARK: - 小组件同步与 Deep Link

    func syncLatestCaseToWidget() {
        guard let latest = RecStore.load().last else {
            WidgetSharedStore.saveLatestCase(nil)
            return
        }
        let guaRaw = latest["gua"] ?? ""
        let palaces = guaRaw
            .components(separatedBy: CharacterSet(charactersIn: "·　 "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { JudgeData.gong.contains($0) }
        guard palaces.count >= 3 else { return }
        let zi = max(1, min(12, Int(latest["zi"] ?? "") ?? JudgeEngine.ziOf(hour: Calendar.current.component(.hour, from: Date()))))
        let ziName = JudgeData.zhi[zi - 1]
        let hasModel = !(latest["ans"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        WidgetSharedStore.saveLatestCase(WidgetCaseSnapshot(
            id: latest["id"] ?? "",
            q: latest["q"] ?? "",
            gua: guaRaw,
            g1: palaces[0],
            g2: palaces[1],
            g3: palaces[2],
            zi: zi,
            ziName: ziName,
            cat: latest["cat"] ?? "",
            quickBrief: WidgetDivination.cleanQuickBrief(latest["duanci"] ?? "", maxChars: 36),
            stamp: latest["t"] ?? "",
            jxGrade: WidgetJxGrade.of(palace: palaces[2]),
            statusBadge: hasModel ? "模型已解" : "本机速断"
        ))
    }

    /// 回到前台或打开深链时：双向承接用户在小组件上切换的皮肤。
    func syncFromWidgetIfNeeded() {
        if let changedSkin = WidgetSharedStore.consumeWidgetSkinChange(),
           changedSkin != skin.cur,
           SkinDef.all.contains(where: { $0.key == changedSkin }) {
            applySkin(changedSkin)
        }
    }

    func handleWidgetURL(_ url: URL) {
        guard let route = WidgetDeepLink.parse(url) else { return }
        syncFromWidgetIfNeeded()
        xlrEndEditing()
        showSplash = false
        splashExiting = false
        cardReveal = true
        showGuide = false
        settingsEntry = nil
        drawer.open = false

        switch route {
        case .now:
            ask.resetToClockMode()
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.28)) {
                page = 0
            }
            pushTopBar()

        case .ask:
            ask.resetToClockMode()
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)) {
                page = 0
            }
            pushTopBar()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                self?.ask.requestAskFocus()
            }

        case let .recent(id):
            openDrawer()
            if !id.isEmpty, RecStore.record(id: id) != nil {
                drawer.detailId = id
            }
        }
    }

    func readingEnteredBackground() { readingJobs.enteredBackground() }
    func readingBecameActive() {
        readingJobs.becameActive(cfg: llmCfg)
        if page == 2 { generateFollowSuggestionsIfNeeded() }
    }

    // MARK: - 起卦主流程（1:1 对齐 RootPage.kt tryCast + CastFx + doCast）

    func tryCast() {
        let q = ask.q.trimmingCharacters(in: .whitespacesAndNewlines)
        let err: String
        if q.isEmpty {
            err = "先写清楚你要问的事。"
        } else if q.count < 4 {
            err = "问题太短了——「问什么，卦就答什么」，请写具体一点。"
        } else if ask.mode == 2 && !JudgeEngine.numsFilled(ask.nums) {
            err = "三个数都要报。"
        } else if ask.mode == 1 && JudgeEngine.castByDate(year: ask.year, month: ask.month, day: ask.day, zi: nil, date: Date()) == nil {
            err = "超出内置农历表范围（2020–2040）。改用报数，或手工把农历月日填进报数。"
        } else {
            err = ""
        }
        ask.err = err
        guard err.isEmpty, !castFxPlaying else { return }
        xlrHaptic(.heavy)
        xlrEndEditing()
        castFxPlaying = true
        pushTopBar()
    }

    func castNow() {
        let q = ask.q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            ask.err = "先写清楚你要问的事。"
            return
        }
        ask.err = ""
        xlrEndEditing()

        let now = Date()
        let hc = JudgeEngine.detectHourCycle()
        let cast: CastResult
        switch ask.mode {
        case 1:
            if let c = JudgeEngine.castByDate(year: ask.year, month: ask.month, day: ask.day, zi: ask.ziOverride, date: now) {
                cast = c
            } else {
                ask.err = "超出内置农历表范围（2020–2040）。改用报数，或手工把农历月日填进报数。"
                return
            }
        case 2:
            if !JudgeEngine.numsFilled(ask.nums) {
                ask.err = "三个数都要报。"
                return
            }
            cast = JudgeEngine.castByNums(ask.nums, zi: ask.ziOverride, date: now)
        default:
            let manual = ask.manual ? ask.nums : nil
            cast = JudgeEngine.castByClock(date: now, manualNums: manual, ziOverride: ask.ziOverride, hourCycle: hc)
        }

        let catKey = ask.catKey == "auto" ? JudgeEngine.autoCat(q + " " + ask.bg) : ask.catKey
        let ctx = JudgeEngine.buildContext(q: q, bg: ask.bg.trimmingCharacters(in: .whitespacesAndNewlines), catKey: catKey, cast: cast)
        let blocks = JudgeEngine.buildBlocks(ctx)
        let quick = QuickRead.run(ctx, now: now)

        let guaDisplay = "\(ctx.g1) · \(ctx.g2) · \(ctx.g3)　\(cast.ziName)时"
        let recId = RecStore.add(
            q: ctx.q, bg: ctx.bg, gua: guaDisplay,
            cat: ctx.cat.name, catKey: ctx.catKey, src: ctx.src, zi: ctx.zi, quick: quick
        )

        clearReading()
        currentCast = cast
        currentCtx = ctx
        currentBlocks = blocks
        currentRecId = recId
        quickText = quick
        swipeUnlocked = true

        if drawer.mounted || showSettings { refreshDrawer() }

        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.30)) {
            page = 1
        }
        pushTopBar()
    }

    private func clearReading() {
        resetFollowSuggestions()
        readingPhase = .idle
        readingPending = false
        followBusy = false
        currentRecId = ""
        currentCtx = nil
        currentCast = nil
        currentBlocks = []
        quickText = ""
        output.modelText = ""
        modelDone = false
        modelError = ""
        modelStatus = ""
        output.followInput = ""
        followNote = ""
        output.followItems = []
    }

    func resetToAsk() {
        xlrEndEditing()
        ask.q = ""
        ask.bg = ""
        ask.err = ""
        clearReading()
        goPage(0)
    }

    func goPage(_ idx: Int) {
        let maxPage = swipeUnlocked ? 2 : 0
        let clamped = max(0, min(maxPage, idx))
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.30)) {
            page = clamped
        }
        pushTopBar()
    }

    private func plainReading(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func copyReading(_ ctx: JudgeContext, _ cast: CastResult, text: String) {
        var rows = ["【所问】" + ctx.q]
        if !ctx.bg.isEmpty { rows.append("【背景】" + ctx.bg) }
        rows.append("【卦】\(cast.g.joined(separator: " · "))　\(cast.ziName)时　（\(ctx.src)）")
        if !ctx.cat.name.isEmpty { rows.append("【事类】" + ctx.cat.name) }
        if !text.isEmpty { rows.append("【断辞】\n" + plainReading(text)) }
        rows.append("遂问")
        UIPasteboard.general.string = rows.joined(separator: "\n")
        showToast("已复制")
    }

    // MARK: - 模型流式解卦

    func nextReadingPhrase() {
        guard output.modelText.isEmpty, readingPhase == .normal else { return }
        if readingPhase.nextPhrase() { xlrHaptic(.medium) }
    }

    func startModelDecode() {
        guard !modelDone, !modelBusy, let ctx = currentCtx,
              let record = RecStore.record(id: currentRecId), (record["deleted"] ?? "").isEmpty else { return }
        #if targetEnvironment(simulator)
        // 原生界面测试仅展示临时文本，跳过模型服务和记录写入。
        if let preview = ProcessInfo.processInfo.environment["SUIWEN_UI_READING"] {
            output.modelText = preview
            modelDone = true
            modelStatus = "本地排版示例"
            return
        }
        #endif
        let miss = LlmService.missing(llmCfg)
        if !miss.isEmpty {
            modelError = miss
            xlrEndEditing()
            settingsEntry = .model
            pushTopBar()
            return
        }
        let user = ReadingPrompt.readingPrompt(ctx, blocks: currentBlocks)
        readingJobs.start(id: currentRecId, cfg: llmCfg, prompt: (AppEnv.sysPrompt, user))
    }

    private func readingChanged(_ id: String, _ progress: ReadingJobs.Progress) {
        // The detail view alone observes live text. Refresh the records only when the stored answer changes.
        drawer.activity.readings[id] = progress.phase.running ? progress : nil
        if !progress.phase.running { refreshDrawer() }
        guard id == currentRecId else {
            if !progress.draft.note.isEmpty, drawer.open && drawer.detailId == id { showToast(progress.draft.note) }
            return
        }
        output.modelText = progress.draft.text
        readingPending = !progress.draft.ticket.isEmpty && progress.phase != .completed
        modelError = progress.draft.note
        if progress.phase.running {
            if !modelBusy {
                readingPhase = .start()
                if readingPhase.goldSince != nil && UIApplication.shared.applicationState == .active {
                    xlrHaptic(.medium)
                }
            }
        } else {
            readingPhase = .idle
            modelDone = progress.phase == .completed
            modelStatus = progress.summary
            if UIApplication.shared.applicationState == .active {
                generateFollowSuggestionsIfNeeded()
            }
        }
    }

    private func runDrawerReading(id: String, queryOnly: Bool) {
        if queryOnly {
            readingJobs.start(id: id, cfg: llmCfg)
        } else if let record = RecStore.record(id: id), let ctx = ReadingPrompt.contextFromRecord(record) {
            let missing = LlmService.missing(llmCfg)
            guard missing.isEmpty else { handleDrawerAction("modelSettings", ""); return }
            let user = ReadingPrompt.readingPrompt(ctx, blocks: JudgeEngine.buildBlocks(ctx))
            readingJobs.start(id: id, cfg: llmCfg, prompt: (AppEnv.sysPrompt, user))
        }
    }

    private func resetFollowSuggestions() {
        suggestionTask?.cancel()
        suggestionTask = nil
        suggesting = false
        followSuggestions = []
    }

    private func generateFollowSuggestionsIfNeeded() {
        let cfg = llmCfg
        let duanci = output.modelText
        guard modelDone, let ctx = currentCtx, !currentRecId.isEmpty,
              !duanci.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              output.followItems.isEmpty, followSuggestions.isEmpty, suggestionTask == nil,
              LlmService.missing(cfg).isEmpty else { return }
        let bg = ctx.bg.isEmpty ? "" : "背景：\(ctx.bg)\n"
        let prompt = "所问：\(ctx.q)\n\(bg)卦象：\(ctx.g1) · \(ctx.g2) · \(ctx.g3)\n断辞摘要：\n\(duanci.prefix(700))"
        let recId = currentRecId
        suggesting = true
        suggestionTask = Task {
            defer {
                if !Task.isCancelled && self.currentRecId == recId {
                    self.suggestionTask = nil
                    self.suggesting = false
                }
            }
            guard let raw = try? await LlmService.chatOnce(cfg: cfg, sys: LlmService.followSuggestSys, user: prompt) else { return }
            guard !Task.isCancelled, self.currentRecId == recId, self.output.followItems.isEmpty else { return }
            self.followSuggestions = ModelReply.suggestions(raw)
        }
    }

    // 两个入口共享同一卦的对话，历史只取已成功写入的问答。不同卦的任务互不抢占。
    func sendFollowUp(_ text: String? = nil) {
        guard modelDone, let ctx = currentCtx, !followBusy else { return }
        let q = (text ?? output.followInput).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let judge = JudgeEngine.plainAll(ctx, blocks: currentBlocks)
        beginFollow(recId: currentRecId, q: q, judge: judge, answer: output.modelText, source: .reading)
    }

    private func runDrawerFollow(recId: String, q: String) {
        guard let rec = RecStore.record(id: recId) else { return }
        let judge = ReadingPrompt.contextFromRecord(rec).map {
            JudgeEngine.plainAll($0, blocks: JudgeEngine.buildBlocks($0))
        } ?? ""
        beginFollow(recId: recId, q: q, judge: judge, answer: rec["duanci"] ?? "", source: .drawer)
    }

    private func cancelFollow(_ id: String) {
        followTasks.removeValue(forKey: id)?.cancel()
        drawer.activity.pending[id] = nil
        drawer.activity.followErrors[id] = nil
        if id == currentRecId {
            if followBusy && !output.followItems.isEmpty { output.followItems.removeLast() }
            followBusy = false
        }
    }

    private func cancelReview(_ id: String) {
        reviewTasks.removeValue(forKey: id)?.cancel()
        drawer.activity.reviews[id] = nil
    }

    func cancelRecordTasks() {
        readingJobs.cancelAll()
        for id in Array(followTasks.keys) { cancelFollow(id) }
        for id in Array(reviewTasks.keys) { cancelReview(id) }
        drawer.activity.followErrors.removeAll()
    }

    private func beginFollow(recId: String, q: String, judge: String, answer: String, source: ReadingPrompt.FollowSource) {
        guard !recId.isEmpty, !q.isEmpty, followTasks[recId] == nil, readingJobs.progress(recId) == nil else { return }
        let cfg = llmCfg
        let missing = LlmService.missing(cfg)
        guard missing.isEmpty else { showToast(missing); return }
        let stored = RecStore.record(id: recId)
        let history = RecStore.decodeThread(stored?["thread"])
        let user = ReadingPrompt.buildFollowUserPrompt(judgeText: judge, duanci: answer,
                                                     history: history, ask: q, source: source)
        drawer.activity.pending[recId] = .init(question: q)
        drawer.activity.followErrors[recId] = nil
        if recId == currentRecId {
            resetFollowSuggestions()
            if source == .reading { xlrEndEditing(); output.followInput = "" }
            followNote = ""
            followBusy = true
            output.followItems = history.map { (q: $0[0], a: $0[1]) } + [(q: q, a: "")]
        }
        followTasks[recId] = Task {
            defer {
                if !Task.isCancelled {
                    self.followTasks[recId] = nil
                    self.drawer.activity.pending[recId] = nil
                    if recId == self.currentRecId { self.followBusy = false }
                }
            }
            do {
                let raw = try await LlmService.streamChat(cfg: cfg, sys: AppEnv.sysPrompt, user: user) { [weak self] partial in
                    guard !Task.isCancelled, let self else { return }
                    let text = JudgeEngine.tidyDuanci(partial)
                    self.drawer.activity.pending[recId]?.answer = text
                    if self.currentRecId == recId, self.output.followItems.indices.contains(history.count) {
                        self.output.followItems[history.count].a = text
                    }
                }
                try Task.checkCancellation()
                let final = try ModelReply.requireText(JudgeEngine.tidyDuanci(raw))
                RecStore.appendThread(id: recId, q: q, a: final)
                if recId == self.currentRecId {
                    self.output.followItems = history.map { (q: $0[0], a: $0[1]) } + [(q: q, a: final)]
                    self.followNote = "已答。可继续追问，够用即止。"
                }
                self.refreshDrawer()
            } catch {
                guard !Task.isCancelled else { return }
                let message = "追问失败：" + error.localizedDescription
                self.drawer.activity.followErrors[recId] = .init(question: q, message: message)
                if recId == self.currentRecId {
                    self.output.followItems = history.map { (q: $0[0], a: $0[1]) }
                    self.followNote = message
                    if self.output.followInput.isEmpty { self.output.followInput = q }
                }
            }
        }
    }

    // MARK: - 抽屉内复盘与追问

    private func handleDrawerAction(_ k: String, _ v: String) {
        switch k {
        case "sync":
            refreshDrawer()
        case "close":
            closeDrawer()
        case "recall":
            xlrEndEditing()
            recall.openFromDrawer()
        case "settings", "modelSettings":
            xlrEndEditing()
            settingsEntry = k == "settings" ? .overview : .model
            pushTopBar()
        case "copy":
            if let r = RecStore.record(id: v) {
                UIPasteboard.general.string = plainReading(r["duanci"] ?? "")
                showToast("已复制断辞")
            }
        case "del":
            readingJobs.cancel(v)
            cancelFollow(v)
            cancelReview(v)
            RecStore.del(id: v)
            refreshDrawer()
            showToast("已移入回收站")
        case "delMany":
            let ids = Set(v.components(separatedBy: CharacterSet(charactersIn: "\n,")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
            for id in ids { readingJobs.cancel(id); cancelFollow(id); cancelReview(id) }
            RecStore.delMany(ids: ids)
            refreshDrawer()
            showToast("已移入回收站")
        case "restore":
            RecStore.restore(id: v)
            refreshDrawer()
            showToast("已还原")
        case "restoreAll":
            RecStore.restoreAll()
            refreshDrawer()
            showToast("已全部还原")
        case "purge":
            readingJobs.cancel(v, purge: true)
            RecStore.purge(id: v)
            refreshDrawer()
        case "purgeAll":
            for id in RecStore.loadDeleted().compactMap({ $0["id"] }) { readingJobs.cancel(id, purge: true) }
            RecStore.purgeAllDeleted()
            refreshDrawer()
            showToast("回收站已清空")
        case "fb":
            let parts = v.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 {
                cancelReview(parts[0])
                RecStore.setFb(id: parts[0], fb: parts[1])
                refreshDrawer()
            }
        case "note":
            let parts = v.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 {
                RecStore.setNote(id: parts[0], note: parts[1])
                refreshDrawer()
            }
        case "review":
            runDrawerReview(recId: v)
        case "ruleAdd":
            if let r = RecStore.record(id: v) {
                let rule = (r["rvRule"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let why = r["rvWhy"] ?? ""
                if !rule.isEmpty {
                    RecStore.addRule(from: r, rule: rule, why: why)
                    RecStore.dropRv(id: v)
                    refreshDrawer()
                    drawer.tab = "rules"
                    drawer.detailId = ""
                    showToast("已写入准则")
                } else {
                    showToast("本次复盘未给出准则，请重新复盘")
                }
            }
        case "ruleDrop":
            RecStore.dropRv(id: v)
            refreshDrawer()
        case "ruleDel":
            RecStore.delRule(id: v)
            refreshDrawer()
            showToast("已删去该条准则")
        case "readingQuery", "readingRetry":
            runDrawerReading(id: v, queryOnly: k == "readingQuery")
        case "follow":
            let parts = v.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 {
                runDrawerFollow(recId: parts[0], q: parts[1])
            }
        default:
            break
        }
    }

    private func runDrawerReview(recId: String) {
        guard reviewTasks[recId] == nil, let rec = RecStore.record(id: recId), rec["fb"] == "错" else { return }
        let cfg = llmCfg
        let miss = LlmService.missing(cfg)
        if !miss.isEmpty {
            RecStore.setRvErr(id: recId, err: miss)
            refreshDrawer()
            return
        }
        drawer.activity.reviews[recId] = ""
        let user = ReadingPrompt.buildReviewUserPrompt(rec)
        let sys = AppEnv.sysPrompt + LlmService.rvSys + LlmService.rvGuard
        reviewTasks[recId] = Task {
            defer {
                if !Task.isCancelled {
                    self.reviewTasks[recId] = nil
                    self.drawer.activity.reviews[recId] = nil
                    self.refreshDrawer()
                }
            }
            do {
                let raw = try await LlmService.streamChat(cfg: cfg, sys: sys, user: user) { [weak self] partial in
                    guard !Task.isCancelled else { return }
                    self?.drawer.activity.reviews[recId] = ModelReply.review(partial).show
                }
                try Task.checkCancellation()
                let parsed = ModelReply.review(raw)
                let text = try ModelReply.requireText(parsed.show)
                RecStore.setRv(id: recId, text: text, why: parsed.why, rule: parsed.rule)
            } catch {
                guard !Task.isCancelled else { return }
                RecStore.setRvErr(id: recId, err: error.localizedDescription)
            }
        }
    }

    // MARK: - 顶栏、皮肤菜单与抽屉

    // 收到通知只拆出字符串；所有界面操作再统一回到 MainActor。
    private func installObservers() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: Notification.Name("xlrTopAction"), object: nil, queue: nil) { [weak self] note in
            guard let act = note.userInfo?["act"] as? String else { return }
            Task { @MainActor in
                guard let self else { return }
                switch act {
                case "menu", "records": self.openDrawer()
                case "skin":            self.openSkinMenu()
                case "daynight":        self.toggleDayNight()
                default: break
                }
            }
        })

        observers.append(nc.addObserver(forName: Notification.Name("xlrSkinMenuPick"), object: nil, queue: nil) { [weak self] note in
            let key = (note.userInfo?["key"] as? String) ?? ""
            Task { @MainActor in
                if !key.isEmpty { self?.applySkin(key) }
            }
        })

        observers.append(nc.addObserver(forName: Notification.Name("xlrDrawerAct"), object: nil, queue: nil) { [weak self] note in
            let k = (note.userInfo?["k"] as? String) ?? ""
            let v = (note.userInfo?["v"] as? String) ?? ""
            Task { @MainActor in
                self?.handleDrawerAction(k, v)
            }
        })
    }
}
