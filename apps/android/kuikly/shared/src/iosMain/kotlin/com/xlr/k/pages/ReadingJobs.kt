package com.xlr.k.pages

import com.xlr.k.judge.dumpRows
import com.xlr.k.judge.parseRows
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import kotlinx.datetime.Clock
import kotlin.coroutines.coroutineContext

/** 只在本机暂存。既不污染速断、追问、复盘，也不把任务编号、请求内容或 Key 写进导出文件。 */
internal data class ReadingDraft(
    val text: String = "",
    val ticket: String = "",
    val model: String = "",
    val note: String = "",
) {
    fun save(id: String) {
        Platform.put?.invoke(key(id), dumpRows(listOf(mapOf(
            "text" to text, "ticket" to ticket, "model" to model, "note" to note,
        ))))
    }

    companion object {
        private fun key(id: String) = "xlr-reading.$id"
        fun load(id: String): ReadingDraft? {
            val r = parseRows(Platform.get?.invoke(key(id))).firstOrNull() ?: return null
            return ReadingDraft(r["text"].orEmpty(), r["ticket"].orEmpty(), r["model"].orEmpty(), r["note"].orEmpty())
        }
        fun clear(id: String) {
            Platform.remove?.invoke(key(id)) ?: Platform.put?.invoke(key(id), "")
        }
    }
}

/**
 * 主线程拥有任务表和生命周期。一个卦例只有一个在途任务，换页、换卦均不改变写回目标。
 * 重新启动时只允许通过已保存的任务号 GET，绝不重放生成请求。
 */
internal object ReadingJobs {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val running = mutableMapOf<String, Run>()
    var onState: ((String, String) -> Unit)? = null

    private fun now() = Clock.System.now().toEpochMilliseconds()

    private class Run(val id: String, var draft: ReadingDraft) {
        lateinit var job: Job
        val start = now()
        var lastSave = 0L
        var lastDisplay = 0L
        var writing = false
        val current get() = Session.recId == id
        fun signal(phase: String) { onState?.invoke(id, phase) }
        fun save() {
            draft.save(id)
            lastSave = now()
        }

        fun failure(result: TaskReply.Failed): Nothing {
            draft = draft.copy(ticket = "", text = result.partial.ifBlank { draft.text })
            throw ReadingIssue(result.reason)
        }

        fun received(text: String) {
            if (running[id] !== this) return
            draft = draft.copy(text = text)
            val t = now()
            if (!writing) {
                writing = true
                signal("writing")
            }
            if (current && t - lastDisplay >= 90) {
                Session.askAnswer = text
                lastDisplay = t
            }
            if (lastSave == 0L || t - lastSave >= 750) {
                save()
                if (Session.recordsOpen) drawerPush()
            }
        }
    }

    fun busy(id: String) = id in running

    // 入口由 Kuikly 或原生抽屉触发。用显式的参数区分“用户发起”和“仅查结果”。
    fun start(id: String, sys: String, user: String) {
        scope.launch { begin(id, sys, user) }
    }

    fun query(id: String) {
        scope.launch { begin(id, null, null) }
    }

    private fun begin(id: String, sys: String?, user: String?) {
        if (id.isBlank() || busy(id)) return
        val rec = RecStore.load().firstOrNull { it["id"] == id }
        if (rec == null) {
            if (sys != null || Session.recId == id) Session.say("这条卦例已删除")
            return
        }
        if (rec["ans"] == "model") return
        val old = ReadingDraft.load(id) ?: ReadingDraft()
        val pending = old.ticket.isNotEmpty()
        if (!pending && (sys == null || user == null)) return
        val cfg = LlmStore.load()
        val missing = LlmStore.missing(cfg)
        if (missing.isNotEmpty() || (pending && !supportsTaskApi(cfg))) {
            val msg = if (pending) "切回原智谱直连配置后可查询结果" else missing
            if (Session.recId == id) Session.askErr = msg
            if (Session.recordsOpen) Session.say(msg) else Session.settingsOpen = true
            return
        }
        val run = Run(id, old.copy(model = if (pending) old.model else cfg.model, note = ""))
        running[id] = run
        run.job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                run.signal("started")
                if (run.current) {
                    Session.askBusy = true
                    Session.askErr = ""
                    Session.askAnswer = ""
                    Session.askStat = ""
                    Session.followReady = false
                }
                run.draft.save(id)
                drawerPush()
                val result = withTimeout(10 * 60_000L) {
                    execute(run, cfg, sys, user)
                }
                coroutineContext.ensureActive()
                if (running[id] === run) complete(run, cfg, result.trim())
            } catch (e: Exception) {
                // 到期/删除已同步收尾。旧任务的取消回调不可覆盖刚启动的重试。
                if (running[id] === run) {
                    val reason = (e as? ReadingIssue)?.message ?: "网络中断或等待超时"
                    interrupt(run, reason)
                }
            }
        }
        run.job.start()
    }

    private suspend fun execute(run: Run, cfg: LlmCfg, sys: String?, user: String?): String {
        var ticket = run.draft.ticket
        if (ticket.isEmpty()) {
            require(sys != null && user != null)
            val submitted = if (cfg.preferAsync && supportsTaskApi(cfg)) {
                ModelRequests.submit(cfg, sys, user)
            } else TaskReply.Unsupported
            coroutineContext.ensureActive()
            when (submitted) {
                is TaskReply.Complete -> return submitted.answer
                is TaskReply.Failed -> run.failure(submitted)
                TaskReply.Unsupported -> return askModelStream(cfg, sys, user, run::received)
                is TaskReply.Waiting -> {
                    ticket = submitted.id
                    run.draft = run.draft.copy(ticket = ticket)
                    run.save()
                }
            }
        }
        run.signal("submitted")
        if (run.current) Session.askPending = true
        // 首次回到前台立刻查。新任务先让服务商工作一会儿，之后放慢查询频率。
        if (sys != null) delay(2_000L)
        var interval = 2_000L
        while (true) {
            val current = LlmStore.load()
            if (!supportsTaskApi(current) || current.key != cfg.key) {
                throw ReadingIssue("请切回原智谱配置后查询")
            }
            when (val result = ModelRequests.poll(cfg, ticket)) {
                is TaskReply.Complete -> return result.answer
                is TaskReply.Failed -> run.failure(result)
                is TaskReply.Waiting -> {
                    delay(interval)
                    interval = (interval + 1_000L).coerceAtMost(8_000L)
                }
                TaskReply.Unsupported -> throw ReadingIssue("暂时无法查询结果")
            }
        }
    }

    private fun complete(run: Run, cfg: LlmCfg, answer: String) {
        if (answer.isBlank()) throw ReadingIssue("模型没有返回正文")
        if (!RecStore.updateDuanci(run.id, answer, model = true)) {
            finish(run, "dismissed")
            return
        }
        ReadingDraft.clear(run.id)
        if (run.current) {
            val sec = ((now() - run.start) / 100L) / 10.0
            Session.askAnswer = answer
            Session.askErr = ""
            Session.askModelLabel = run.draft.model
            Session.askStat = "模型 " + run.draft.model + if (run.draft.ticket.isNotEmpty()) {
                " · 已取回断辞"
            } else {
                " · 用时 $sec 秒 · " + if (cfg.wire == "proxy") "本地中转" else "直连"
            }
            Session.askPending = false
            Session.modelDone = true
            Session.followReady = true
        }
        finish(run, "completed")
    }

    private fun interrupt(run: Run, reason: String) {
        val pending = run.draft.ticket.isNotEmpty()
        val note = when {
            pending -> "$reason，稍后可查询结果"
            run.draft.text.isNotBlank() -> "$reason，已保存未完断辞"
            else -> "$reason，未自动重试"
        }
        run.draft = run.draft.copy(note = note)
        run.save()
        if (run.current) {
            Session.askPending = pending
            Session.askAnswer = run.draft.text
            Session.askErr = note
        }
        finish(run, if (pending) "waiting" else "interrupted")
    }

    private fun finish(run: Run, phase: String) {
        running.remove(run.id)
        if (run.current) Session.askBusy = false
        run.signal(phase)
        drawerPush()
    }

    // UIKit 的到期回调不可挂起。先保存最新快照，后取消连接，最后由宿主归还时间。
    fun expire(id: String) {
        val run = running[id] ?: return
        interrupt(run, "后台时间已用完")
        run.job.cancel()
    }

    fun checkpoint() {
        running.values.forEach { it.save() }
    }

    fun resumePending() {
        val cfg = LlmStore.load()
        if (!supportsTaskApi(cfg) || cfg.key.isBlank()) return
        for (r in RecStore.load()) {
            val id = r["id"] ?: continue
            if (!busy(id) && r["ans"] != "model" && !ReadingDraft.load(id)?.ticket.isNullOrEmpty()) query(id)
        }
    }

    /** 删除不复活卦例。回收站保留未完文字，彻底删除或重置时再抹掉。 */
    fun forget(ids: Set<String>, purge: Boolean = false) {
        scope.launch {
            for (id in ids) {
                val run = running[id]
                if (run != null) {
                    if (!purge) run.save()
                    finish(run, "dismissed")
                    run.job.cancel()
                } else if (ReadingDraft.load(id)?.ticket?.isNotEmpty() == true) {
                    onState?.invoke(id, "dismissed")
                }
                if (purge) ReadingDraft.clear(id)
            }
        }
    }
}
