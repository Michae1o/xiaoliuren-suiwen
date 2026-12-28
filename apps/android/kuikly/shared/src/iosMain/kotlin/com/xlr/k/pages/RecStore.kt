package com.xlr.k.pages

import com.xlr.k.judge.Rec
import com.xlr.k.judge.dumpRows
import kotlinx.datetime.Clock
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import platform.Foundation.NSRecursiveLock

/* 卦例本（旧 apps/mobile-web/src/data/recordsStore.js 的存储层，键名沿用 `xlr-cases`）
   一条记录＝一次起卦；模型解完把断辞写回同一条（早期版本 `__recId` 那套）。
   ⚠ 数据是扁平字符串表，落盘走 judge/JsonLite.kt（导出就是合法 JSON，能看到早期版本那套字段名）。 */

internal object RecStore {
    private const val KEY = "xlr-cases"
    private val caseRows = RecordRows()
    private val ruleRows = RecordRows()

    // Kuikly 在渲染线程起卦，后台任务在主线程写回。整表的读改写必须不可分割。
    private val lock = NSRecursiveLock()
    internal inline fun <T> edit(change: () -> T): T {
        lock.lock()
        try { return change() } finally { lock.unlock() }
    }

    private fun stamp(): String {
        val d = Clock.System.now().toLocalDateTime(TimeZone.currentSystemDefault())
        fun p(x: Int) = if (x < 10) "0$x" else "$x"
        return "${d.year}-${p(d.monthNumber)}-${p(d.dayOfMonth)} ${p(d.hour)}:${p(d.minute)}"
    }

    fun loadRaw(): MutableList<Rec> = caseRows.read(Platform.get?.invoke(KEY))

    /** 未删除的（界面用） */
    fun load(): List<Rec> = loadRaw().filter { (it["deleted"] ?: "").isEmpty() }

    fun save(a: List<Rec>) {
        val write = Platform.put ?: return
        val encoded = dumpRows(a)
        write(KEY, encoded)
        caseRows.written(encoded, a)
    }

    /** 起一卦就记一条（同一卦不重复记：调用方传已有 id 就跳过） */
    fun add(q: String, bg: String, gua: String, cat: String, catKey: String, src: String, zi: Int): String = edit {
        val id = "c" + Clock.System.now().toEpochMilliseconds()
        val a = loadRaw()
        a.add(
            mutableMapOf(
                "id" to id,
                "t" to stamp(),
                "q" to q,
                "bg" to bg,
                "gua" to gua,
                "cat" to cat,
                "catKey" to catKey,
                "zi" to zi.toString(),
                "src" to src,
                "duanci" to "",
                "ans" to "",
                "fb" to "",
                "note" to "",
                "rv" to "",
                "rvWhy" to "",
                "rvAt" to "",
            )
        )
        save(a)
        id
    }

    fun updateDuanci(id: String, text: String, model: Boolean): Boolean = edit {
        if (id.isEmpty() || text.isBlank()) return@edit false
        val rows = loadRaw()
        val row = rows.firstOrNull { it["id"] == id } ?: return@edit false
        if (!row["deleted"].isNullOrEmpty() || row["ans"] == "model") return@edit false
        if (!model && !row["duanci"].isNullOrBlank()) return@edit false
        row["duanci"] = text
        if (model) row["ans"] = "model"
        save(rows)
        true
    }

    /** 这一条现在存着的断辞（没存过就是空串） */
    fun duanciOf(id: String): String =
        if (id.isEmpty()) "" else (loadRaw().firstOrNull { it["id"] == id }?.get("duanci") ?: "")

    /** 这一条是不是模型解过卦（ans == "model"） */
    fun isModelAnswered(id: String): Boolean =
        id.isNotEmpty() && loadRaw().firstOrNull { it["id"] == id }?.get("ans") == "model"

    /** 应验标记：再点一次取消（早期版本 setFb 的取反语义） */
    fun setFb(id: String, fb: String) = edit {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) {
            r["fb"] = if (r["fb"] == fb) "" else fb
            if (r["fb"] != "错") {
                r["rv"] = ""
                r["rvWhy"] = ""
            }
        }
        save(a)
    }

    fun setNote(id: String, note: String) = edit {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) r["note"] = note
        save(a)
    }

    fun del(id: String) = edit {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) r["deleted"] = Clock.System.now().toEpochMilliseconds().toString()
        save(a)
        ReadingJobs.forget(setOf(id))
    }

    /** 批量软删除进回收站（一次落盘） */
    fun delMany(ids: Set<String>) = edit {
        if (ids.isEmpty()) return@edit
        val a = loadRaw()
        val now = Clock.System.now().toEpochMilliseconds().toString()
        var changed = false
        for (r in a) {
            if (r["id"] in ids && (r["deleted"] ?: "").isEmpty()) {
                r["deleted"] = now
                changed = true
            }
        }
        if (changed) {
            save(a)
            ReadingJobs.forget(ids)
        }
    }

    /** 回收站里的（已标记删除） */
    fun loadDeleted(): List<Rec> = loadRaw().filter { (it["deleted"] ?: "").isNotEmpty() }

    fun restore(id: String) = restoreMany(setOf(id))

    /** 只修改当前仍在回收站的目标行，保持原顺序，整批只读写一次。 */
    fun restoreMany(ids: Set<String>? = null) = edit {
        if (ids != null && ids.isEmpty()) return@edit
        val rows = loadRaw()
        var changed = false
        for (row in rows) {
            val id = row["id"] ?: continue
            if ((ids == null || id in ids) && !row["deleted"].isNullOrEmpty()) {
                row.remove("deleted")
                changed = true
            }
        }
        if (changed) save(rows)
    }

    fun purge(id: String) = purgeMany(setOf(id))

    fun purgeMany(ids: Set<String>? = null) = edit {
        if (ids != null && ids.isEmpty()) return@edit
        val rows = loadRaw()
        val removed = rows.mapNotNullTo(mutableSetOf()) { row ->
            row["id"]?.takeIf { id -> (ids == null || id in ids) && !row["deleted"].isNullOrEmpty() }
        }
        if (removed.isNotEmpty()) {
            save(rows.filterNot { it["id"] in removed })
            ReadingJobs.forget(removed, purge = true)
        }
    }

    fun clearAll() = edit {
        val a = loadRaw()
        val now = Clock.System.now().toEpochMilliseconds().toString()
        for (r in a) if ((r["deleted"] ?: "").isEmpty()) r["deleted"] = now
        save(a)
        ReadingJobs.forget(a.mapNotNull { it["id"] }.toSet())
    }

    /** 全部重置用：卦例本**真删干净**（不进回收站）——早期版本那句 removeItem('xlr-cases') */
    fun wipeCases() = edit {
        val ids = loadRaw().mapNotNull { it["id"] }.toSet()
        save(emptyList())
        ReadingJobs.forget(ids, purge = true)
    }

    /* ---------- 复盘结果（写在同一条记录上，字段名照早期版本 rv/rvWhy/rvRule） ---------- */

    fun setRv(id: String, html: String, why: String, rule: String) = edit {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) {
            r["rv"] = html
            r["rvWhy"] = why
            r["rvRule"] = rule
        }
        save(a)
    }

    /* ---------- 准则（早期版本 `xlr-rules`，只从「你确认过的复盘」来） ---------- */

    private const val RKEY = "xlr-rules"

    fun loadRules(): MutableList<Rec> = ruleRows.read(Platform.get?.invoke(RKEY))

    fun saveRules(a: List<Rec>) {
        val write = Platform.put ?: return
        val encoded = dumpRows(a)
        write(RKEY, encoded)
        ruleRows.written(encoded, a)
    }

    fun addRule(from: Rec, rule: String, why: String): Int {
        val a = loadRules()
        a.add(
            mutableMapOf(
                "id" to ("r" + Clock.System.now().toEpochMilliseconds()),
                "at" to stamp(),
                "from" to (from["id"] ?: ""),
                "gua" to (from["gua"] ?: ""),
                "q" to (from["q"] ?: ""),
                "rule" to rule,
                "why" to why,
            )
        )
        saveRules(a)
        return a.size
    }

    fun delRule(id: String) {
        saveRules(loadRules().filter { it["id"] != id })
    }

    /* ---------- 导出 / 导入（早期版本数据栏那套语义） ---------- */

    fun exportCasesText(): String = dumpRows(loadRaw())

    fun exportRulesText(): String = dumpRows(loadRules())

    /** 早期版本「只加不覆盖」：按 id 去重，本地已有的不动；没有 id 的现补一个；落盘前按时间排序 */
    fun mergeCases(incoming: List<Rec>): Int = edit {
        val cur = loadRaw()
        val seen = cur.map { it["id"] ?: "" }.toMutableSet()
        var added = 0
        for (r in incoming) {
            val id = r["id"] ?: ""
            if (id.isNotEmpty() && seen.contains(id)) continue
            if (id.isEmpty()) r["id"] = "c" + Clock.System.now().toEpochMilliseconds() + "_" + added
            seen.add(r["id"] ?: "")
            cur.add(r)
            added++
        }
        if (added > 0) {
            val sorted = cur.sortedBy { it["t"] ?: "" }
            save(sorted)
        }
        added
    }

    fun mergeRules(incoming: List<Rec>): Int {
        val cur = loadRules()
        val seen = cur.map { it["id"] ?: "" }.toMutableSet()
        var added = 0
        for (r in incoming) {
            val id = r["id"] ?: ""
            if (id.isNotEmpty() && seen.contains(id)) continue
            if (id.isEmpty()) r["id"] = "r" + Clock.System.now().toEpochMilliseconds() + "_" + added
            seen.add(r["id"] ?: "")
            cur.add(r)
            added++
        }
        if (added > 0) {
            saveRules(cur.sortedBy { it["at"] ?: "" })
        }
        return added
    }

    fun clearRules() {
        saveRules(emptyList())
    }
}
