import UIKit

@MainActor
final class ReadingJobs {
    struct Progress: Equatable {
        let phase: ReadingActivityPhase
        let draft: ReadingDraft
        var summary = ""
    }

    @MainActor
    private final class Run {
        let id: String
        let cfg: LlmConfig
        let started = ProcessInfo.processInfo.systemUptime
        var task: Task<Void, Never>?
        var lease: UIBackgroundTaskIdentifier = .invalid
        var draft: ReadingDraft
        var lastCheckpoint: TimeInterval = 0
        var lastActivityUpdate: TimeInterval = 0
        var phase: ReadingActivityPhase = .started

        init(id: String, cfg: LlmConfig, draft: ReadingDraft) {
            self.id = id
            self.cfg = cfg
            self.draft = draft
        }

        func checkpoint() {
            draft.save(id)
            lastCheckpoint = ProcessInfo.processInfo.systemUptime
        }

        func release() {
            if lease != .invalid {
                UIApplication.shared.endBackgroundTask(lease)
                lease = .invalid
            }
        }
    }

    private var runs: [String: Run] = [:]
    var onChange: ((String, Progress) -> Void)?

    func progress(_ id: String) -> Progress? {
        runs[id].map { Progress(phase: $0.phase, draft: $0.draft) }
    }

    /// Without prompts this entry can only look up a previously accepted asynchronous task.
    func start(id: String, cfg: LlmConfig, prompt: (sys: String, user: String)? = nil) {
        guard !id.isEmpty, runs[id] == nil, let record = RecStore.record(id: id),
              (record["deleted"] ?? "").isEmpty, record["ans"] != "model" else { return }
        var draft = ReadingDraft.load(id) ?? ReadingDraft()
        guard prompt != nil || !draft.ticket.isEmpty else { return }
        let missing = LlmService.missing(cfg)
        if !draft.ticket.isEmpty && (!LlmService.supportsReadingTasks(cfg) || cfg.key.isEmpty) {
            draft.note = "切回原智谱直连配置后可查询结果。"
            onChange?(id, .init(phase: .waiting, draft: draft))
            return
        }
        guard missing.isEmpty else {
            draft.note = missing
            onChange?(id, .init(phase: .interrupted, draft: draft))
            return
        }
        if draft.ticket.isEmpty { draft.model = cfg.model }
        draft.note = ""
        let run = Run(id: id, cfg: cfg, draft: draft)
        runs[id] = run
        run.checkpoint()
        run.lease = UIApplication.shared.beginBackgroundTask(withName: "Suiwen.Reading") { [weak self, weak run] in
            guard let self, let run else { return }
            self.expire(run)
        }
        if #available(iOS 16.2, *) { ReadingActivity.start(id: id) }
        publish(run)
        run.task = Task { [weak self] in
            guard let self else { return }
            await self.execute(run, prompt: prompt)
        }
    }

    func enteredBackground() {
        for run in Array(runs.values) {
            guard run.lease != .invalid else {
                expire(run)
                continue
            }
            run.checkpoint()
            // 切到后台时向系统交接当前状态。北斗只在实时活动中转动。
            refreshActivity(run, immediately: true)
        }
    }

    func becameActive(cfg: LlmConfig) {
        if LlmService.supportsReadingTasks(cfg), !cfg.key.isEmpty {
            for record in RecStore.load() where record["ans"] != "model" {
                guard let id = record["id"], runs[id] == nil,
                      let draft = ReadingDraft.load(id), !draft.ticket.isEmpty else { continue }
                start(id: id, cfg: cfg)
            }
        }
        if #available(iOS 16.2, *) { ReadingActivity.reconcile(active: Set(runs.keys)) }
    }

    func cancel(_ id: String, purge: Bool = false) {
        if let run = runs[id] {
            if !purge { run.checkpoint() }
            run.task?.cancel()
            finish(run, phase: .dismissed)
        } else if #available(iOS 16.2, *) {
            ReadingActivity.change(id: id, phase: .dismissed) {}
        }
        if purge { ReadingDraft.remove(id) }
    }

    func cancelAll() {
        for id in Array(runs.keys) { cancel(id) }
    }

    private func expire(_ run: Run) {
        if runs[run.id] === run {
            interrupt(run, "后台时间已用完")
            run.task?.cancel()
        }
        run.release()
    }

    private func execute(_ run: Run, prompt: (sys: String, user: String)?) async {
        do {
            let raw = try await response(run, prompt: prompt)
            let answer = JudgeEngine.tidyDuanci(raw)
            guard runs[run.id] === run else { return }
            try Task.checkCancellation()
            run.draft.text = try ModelReply.requireText(answer)
            guard let record = RecStore.record(id: run.id), (record["deleted"] ?? "").isEmpty,
                  record["ans"] != "model" else { finish(run, phase: .dismissed); return }
            RecStore.updateDuanci(id: run.id, text: run.draft.text, model: true)
            ReadingDraft.remove(run.id)
            let seconds = String(format: "%.1f", ProcessInfo.processInfo.systemUptime - run.started)
            let wire = run.cfg.wire == "proxy" ? "本地中转" : "直连"
            let detail = run.draft.ticket.isEmpty ? "用时 \(seconds) 秒 · 连接方式：\(wire)" : "已取回断辞"
            finish(run, phase: .completed, summary: "模型 \(run.draft.model) · \(detail)")
        } catch {
            guard runs[run.id] === run else { return }
            interrupt(run, error.localizedDescription)
        }
    }

    private func response(_ run: Run, prompt: (sys: String, user: String)?) async throws -> String {
        let cfg = run.cfg
        if run.draft.ticket.isEmpty, let prompt {
            let reply = cfg.preferAsync
                ? try await LlmService.submitReading(cfg: cfg, sys: prompt.sys, user: prompt.user)
                : .unsupported
            try Task.checkCancellation()
            switch reply {
            case .unsupported:
                if !run.draft.text.isEmpty {
                    run.draft.text = ""
                    run.checkpoint()
                    publish(run)
                }
                return try await LlmService.streamChat(cfg: cfg, sys: prompt.sys, user: prompt.user, onAccepted: { [weak self] in
                    guard let self, self.runs[run.id] === run else { return }
                    self.updatePhase(.submitted, for: run)
                }) { [weak self] text in
                    self?.receive(text, for: run)
                }
            default:
                if let answer = try accept(reply, run: run) { return answer }
            }
        }
        updatePhase(.submitted, for: run)
        if prompt != nil { try await Task.sleep(nanoseconds: 2_000_000_000) }
        var interval: UInt64 = 2
        while ProcessInfo.processInfo.systemUptime - run.started < 600 {
            let current = LlmService.loadConfig()
            guard LlmService.supportsReadingTasks(current), cfg.key == current.key else {
                throw ModelReply.failure("请切回原智谱直连配置查询结果。")
            }
            let reply = try await LlmService.pollReading(cfg: cfg, ticket: run.draft.ticket)
            try Task.checkCancellation()
            if let answer = try accept(reply, run: run) { return answer }
            refreshActivity(run)
            try await Task.sleep(nanoseconds: interval * 1_000_000_000)
            interval = min(interval + 1, 8)
        }
        throw ModelReply.failure("等待超时。")
    }

    private func accept(_ reply: ReadingTaskReply, run: Run) throws -> String? {
        switch reply {
        case .complete(let answer):
            return answer
        case .waiting(let ticket):
            if run.draft.ticket != ticket {
                run.draft.ticket = ticket
                run.checkpoint()
            }
            return nil
        case .failed(let reason, let partial):
            run.draft.ticket = ""
            if !partial.isEmpty { run.draft.text = JudgeEngine.tidyDuanci(partial) }
            throw ModelReply.failure(reason)
        case .unsupported:
            throw ModelReply.failure("暂时无法查询结果。")
        }
    }

    private func receive(_ partial: String, for run: Run) {
        guard runs[run.id] === run, !Task.isCancelled else { return }
        run.draft.text = JudgeEngine.tidyDuanci(partial)
        if run.phase != .writing || run.lastCheckpoint + 0.75 <= ProcessInfo.processInfo.systemUptime {
            run.checkpoint()
        }
        updatePhase(.writing, for: run)
    }

    private func interrupt(_ run: Run, _ reason: String) {
        let pending = !run.draft.ticket.isEmpty
        let hint = pending ? "可稍后查询结果。" : (run.draft.text.isEmpty ? "可手动重试。" : "已保存未完断辞。")
        run.draft.note = reason + " " + hint
        run.checkpoint()
        finish(run, phase: pending ? .waiting : .interrupted)
    }

    private func publish(_ run: Run, summary: String = "") {
        onChange?(run.id, Progress(phase: run.phase, draft: run.draft, summary: summary))
    }

    private func updatePhase(_ phase: ReadingActivityPhase, for run: Run) {
        let changed = run.phase != phase
        run.phase = phase
        refreshActivity(run, immediately: changed)
        publish(run)
    }

    // 限制相同阶段的回执和正文刷新频率，同时延续长请求的有效期。
    private func refreshActivity(_ run: Run, immediately: Bool = false) {
        guard #available(iOS 16.2, *) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard immediately || now - run.lastActivityUpdate >= 2 else { return }
        run.lastActivityUpdate = now
        ReadingActivity.change(id: run.id, phase: run.phase) {}
    }

    private func finish(_ run: Run, phase: ReadingActivityPhase, summary: String = "") {
        runs[run.id] = nil
        run.phase = phase
        if #available(iOS 16.2, *) {
            ReadingActivity.change(id: run.id, phase: phase) { run.release() }
        } else {
            run.release()
        }
        publish(run, summary: summary)
    }
}
