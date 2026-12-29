import Foundation

/// 模型配置与原生 URLSession 流式请求（预设与协议原样对齐 `Llm.kt`）。
struct LlmConfig: Equatable {
    var wire: String = "direct"
    var base: String = "https://api.deepseek.com"
    var model: String = "deepseek-chat"
    var key: String = ""
    var temp: Double = 0.5
    var proxy: String = "http://127.0.0.1:8080"
    var preferAsync: Bool = true

    var trimmed: LlmConfig {
        var config = self
        config.base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        config.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        config.key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        config.proxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)
        return config
    }
}

struct LlmProvider: Identifiable, Equatable {
    var id: String { k }
    let k: String
    let n: String
    let base: String
    let model: String
    let note: String
    let url: String
}

enum LlmService {
    static let providers: [LlmProvider] = [
        LlmProvider(k: "deepseek", n: "DeepSeek", base: "https://api.deepseek.com", model: "deepseek-chat",
                    note: "便宜、稳，实测可直接连", url: "https://platform.deepseek.com/api_keys"),
        LlmProvider(k: "zhipu", n: "智谱 GLM", base: "https://open.bigmodel.cn/api/paas/v4", model: "glm-5.3-flash",
                    note: "新号送 2000 万 tokens · 推荐先试", url: "https://open.bigmodel.cn/login"),
        LlmProvider(k: "silicon", n: "硅基流动", base: "https://api.siliconflow.cn/v1", model: "deepseek-ai/DeepSeek-V3",
                    note: "模型多、常有赠额", url: "https://cloud.siliconflow.cn/account/ak"),
        LlmProvider(k: "kimi", n: "Kimi（月之暗面）", base: "https://api.moonshot.cn/v1", model: "moonshot-v1-8k",
                    note: "长文写作强", url: "https://platform.moonshot.cn/console/api-keys"),
        LlmProvider(k: "openai", n: "OpenAI", base: "https://api.openai.com/v1", model: "gpt-4o-mini",
                    note: "要能访问外网", url: "https://platform.openai.com/api_keys"),
        LlmProvider(k: "minimax", n: "MiniMax", base: "https://api.minimax.cn/v1", model: "MiniMax-M3.1-Flash",
                    note: "长文与角色扮演强", url: "https://platform.minimax.cn/user-center"),
        LlmProvider(k: "gemini", n: "Gemini", base: "https://generativelanguage.googleapis.com/v1beta/openai", model: "gemini-2.5-flash",
                    note: "要能访问外网", url: "https://aistudio.google.com/app/apikey")
    ]

    static let fallbackModels: [String: [String]] = [
        "deepseek": ["deepseek-chat", "deepseek-reasoner"],
        "zhipu": ["glm-5.3-flash", "glm-5.3-flashx", "glm-5.3"],
        "silicon": ["deepseek-ai/DeepSeek-V3", "Qwen/Qwen2.5-7B-Instruct", "THUDM/glm-4-9b-chat"],
        "kimi": ["moonshot-v1-8k", "moonshot-v1-32k", "kimi-latest"],
        "openai": ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"],
        "minimax": ["MiniMax-M3.1-Flash", "MiniMax-M3.1", "MiniMax-Text-01", "abab6.5s-chat"],
        "gemini": ["gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.0-flash"]
    ]

    static let rvSys = "你是道家小六壬（邵一尘所传「卜法卷」）的复盘者。卦主事后确认了实际结果，而这一卦我断错了。请复盘。\n\n规矩：\n① 只说本体系内的话，不许掺别家体系（六爻、梅花、八字…）；材料里没有的就说没有。\n② 必须扣着这一卦的具体信息说（三宫、时辰、类象、五行生克、体用、应期、太极点…），不要讲空泛的道理。\n③ 没有把握就直说「这一例信息不足，归不了因」——不许硬凑原因。这也是对卦主负责。\n④ 别把判据复述一遍当复盘。要指出【具体哪一步推错了】。\n\n输出四段（不要表格，不要客套）：\n【错在哪】具体到哪一步：是落宫吉凶判反了、还是类象收错了、还是体用/生克看错、还是应期取错。\n【依据】点名本体系的哪一条在起作用（宫性／五行／三宫／体用／应期／太极点／心法），能引原话就引。\n【修正】一句话，能当准则记下来，下次遇到同类能照做。\n【把握】高／中／低——你对这次归因的把握。\n\n最后单独一行，把【修正】压成一条不超过 40 字的准则：\nRULE: ……"

    static let rvGuard = "\n\n【一条硬规矩】\n· 不许复述字段名或代号（q、bg、duanci 这种一个都不要出现），直接用「所问」「断辞」「实际结果」说人话；所问不清就当信息不足，不许替卦主补情节。"

    static let followSuggestSys = "你是道家小六壬解卦助手。请根据用户的所问、本卦结果和刚给出的断辞，提炼 3 个用户最可能紧接着追问的短问题。要求：1）必须紧扣本卦具体事由与断辞细节，绝不泛泛而谈；2）每条不超过 15 个字，自然口语、直接可发；3）只输出 3 行纯问题文本，每行一条，不要编号、不要引号、不要多余说明。"

    // MARK: - 配置存储（兼容旧键名）

    static func loadConfig() -> LlmConfig {
        let d = LlmConfig()
        return LlmConfig(
            wire: KVStore.get("llm.wire") ?? d.wire,
            base: KVStore.get("llm.base") ?? d.base,
            model: KVStore.get("llm.model") ?? d.model,
            key: KVStore.get("llm.key") ?? d.key,
            temp: Double(KVStore.get("llm.temp") ?? "") ?? d.temp,
            proxy: { let p = KVStore.get("llm.proxy") ?? ""; return p.isEmpty ? d.proxy : p }(),
            preferAsync: KVStore.get("llm.preferAsync") != "0"
        ).trimmed
    }

    static func saveConfig(_ c: LlmConfig) {
        KVStore.put("llm.base", c.base)
        KVStore.put("llm.model", c.model)
        KVStore.put("llm.key", c.key)
        KVStore.put("llm.wire", c.wire)
        KVStore.put("llm.temp", "\(c.temp)")
        KVStore.put("llm.proxy", c.proxy)
        KVStore.put("llm.preferAsync", c.preferAsync ? "1" : "0")
    }

    static func clearConfig() {
        ["llm.base", "llm.model", "llm.key", "llm.wire", "llm.temp", "llm.proxy", "llm.preferAsync"].forEach { KVStore.remove($0) }
    }

    static func missing(_ c: LlmConfig) -> String {
        if c.base.trimmingCharacters(in: .whitespaces).isEmpty { return "还没选服务商，接口地址是空的。" }
        if c.model.trimmingCharacters(in: .whitespaces).isEmpty { return "还没挑模型。" }
        if c.wire == "direct" && c.key.trimmingCharacters(in: .whitespaces).isEmpty && !isLocalBase(c.base) {
            return "直连需要 API Key。"
        }
        if c.wire == "proxy" && c.proxy.trimmingCharacters(in: .whitespaces).isEmpty {
            return "选了本地中转，但中转地址是空的。"
        }
        return ""
    }

    static func isLocalBase(_ b: String) -> Bool {
        b.contains("localhost") || b.contains("127.0.0.1")
    }

    static func isAnthropic(_ base: String) -> Bool {
        base.range(of: "/anthropic(/|$)", options: [.caseInsensitive, .regularExpression]) != nil
    }

    static func guessProvider(_ base: String) -> String {
        let b = base.lowercased()
        for p in providers {
            let host = p.base.lowercased()
                .replacingOccurrences(of: "https://", with: "")
                .replacingOccurrences(of: "http://", with: "")
            if !host.isEmpty && (b == p.base.lowercased() || b.contains(host)) { return p.k }
        }
        return "custom"
    }

    // MARK: - 请求构造

    private static func makeRequest(cfg: LlmConfig, sys: String, user: String, stream: Bool?) throws -> URLRequest {
        let base = cfg.base.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let isProxy = cfg.wire == "proxy"
        let anth = isAnthropic(base)
        let urlStr = isProxy
            ? cfg.proxy.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/proxy"
            : base + (anth ? "/v1/messages" : "/chat/completions")
        guard let url = URL(string: urlStr) else {
            throw NSError(domain: "XLR", code: -1, userInfo: [NSLocalizedDescriptionKey: "接口地址格式不对：\(urlStr)"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !isProxy {
            if anth {
                req.setValue(cfg.key, forHTTPHeaderField: "x-api-key")
                req.setValue("Bearer \(cfg.key)", forHTTPHeaderField: "Authorization")
                req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            } else {
                req.setValue("Bearer \(cfg.key)", forHTTPHeaderField: "Authorization")
            }
        }
        var inner: [String: Any]
        if anth {
            inner = [
                "model": cfg.model,
                "messages": [["role": "user", "content": user]],
                "max_tokens": 4096,
                "system": sys,
                "temperature": max(0.0, min(1.0, cfg.temp))
            ]
        } else {
            inner = [
                "model": cfg.model,
                "messages": [
                    ["role": "system", "content": sys],
                    ["role": "user", "content": user]
                ],
                "temperature": cfg.temp
            ]
        }
        if let stream { inner["stream"] = stream }
        let bodyObj: [String: Any] = isProxy
            ? ["base": cfg.base, "key": cfg.key, "payload": inner]
            : inner
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyObj, options: [])
        return req
    }

    // MARK: - 真异步流式请求（支持 OpenAI & Anthropic SSE）

    private static let taskBase = "https://open.bigmodel.cn/api/paas/v4"

    static func supportsReadingTasks(_ cfg: LlmConfig) -> Bool {
        cfg.wire == "direct" && cfg.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == taskBase
    }

    static func submitReading(cfg: LlmConfig, sys: String, user: String) async throws -> ReadingTaskReply {
        guard supportsReadingTasks(cfg) else { return .unsupported }
        var request = try makeRequest(cfg: cfg, sys: sys, user: user, stream: nil)
        request.url = URL(string: taskBase + "/async/chat/completions")
        request.timeoutInterval = 60
        return try await readingTask(request)
    }

    static func pollReading(cfg: LlmConfig, ticket: String) async throws -> ReadingTaskReply {
        guard supportsReadingTasks(cfg), ReadingTaskReply.validTicket(ticket),
              let url = URL(string: taskBase + "/async-result/" + ticket) else {
            throw ModelReply.failure("请切回原智谱直连配置查询结果。")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("Bearer \(cfg.key)", forHTTPHeaderField: "Authorization")
        return try await readingTask(request, ticket: ticket)
    }

    private static func readingTask(_ request: URLRequest, ticket: String? = nil) async throws -> ReadingTaskReply {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ModelReply.failure("未能确认任务状态。")
        }
        return try ReadingTaskReply.parse(status: http.statusCode, data: data, ticket: ticket)
    }

    static func streamChat(
        cfg: LlmConfig,
        sys: String,
        user: String,
        onAccepted: (@MainActor () -> Void)? = nil,
        onText: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        let req = try makeRequest(cfg: cfg, sys: sys, user: user, stream: true)
        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            var errBody = ""
            for try await line in bytes.lines {
                errBody += line
                if errBody.count > 400 { break }
            }
            throw NSError(domain: "XLR", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "接口返回 HTTP \(http.statusCode)：\(errBody.prefix(200))"])
        }
        try Task.checkCancellation()
        await onAccepted?()
        var stream = ReadingStream()
        var lastEmit = Date.distantPast
        do {
            for try await line in bytes.lines {
                try Task.checkCancellation()
                let count = stream.text.utf8.count
                try stream.consume(line)
                if stream.finished { break }
                let now = Date()
                if stream.text.utf8.count != count, now.timeIntervalSince(lastEmit) >= 0.11 {
                    lastEmit = now
                    await onText(stream.text)
                }
            }
            let answer = try stream.result()
            await onText(answer)
            return answer
        } catch {
            if !Task.isCancelled, !stream.text.isEmpty { await onText(stream.text) }
            throw error
        }
    }

    static func chatOnce(cfg: LlmConfig, sys: String, user: String, timeout: TimeInterval = 120) async throws -> String {
        var req = try makeRequest(cfg: cfg, sys: sys, user: user, stream: false)
        req.timeoutInterval = timeout
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "XLR", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "接口返回 HTTP \(http.statusCode)：\(body.prefix(200))"])
        }
        return try ModelReply.single(data)
    }

    static func pullModels(cfg: LlmConfig) async throws -> [String] {
        let base = cfg.base.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let urlStr = cfg.wire == "proxy"
            ? cfg.proxy.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/proxy"
            : base + "/models"
        guard let url = URL(string: urlStr) else {
            throw NSError(domain: "XLR", code: -1, userInfo: [NSLocalizedDescriptionKey: "地址格式不对"])
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if cfg.wire != "proxy" {
            req.setValue("Bearer \(cfg.key)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "XLR", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "拉取失败（HTTP \(http.statusCode)）"])
        }
        return try ModelReply.modelIDs(data)
    }
}
