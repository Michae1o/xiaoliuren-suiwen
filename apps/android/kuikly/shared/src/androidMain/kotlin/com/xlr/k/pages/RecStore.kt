package com.xlr.k.pages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.xlr.k.judge.Rec
import com.xlr.k.judge.dumpRows
import kotlinx.datetime.Clock
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime

/* 卦例本（旧 apps/mobile-web/src/data/recordsStore.js 的存储层，键名沿用 `xlr-cases`）
   一条记录＝一次起卦；模型解完把断辞写回同一条（早期版本 `__recId` 那套）。
   ⚠ 数据是扁平字符串表，落盘走 judge/JsonLite.kt（导出就是合法 JSON，能看到早期版本那套字段名）。 */

internal object RecStore {
    private const val KEY = "xlr-cases"
    private val caseRows = RecordRows()
    private val ruleRows = RecordRows()

    /** 已落地的修改版本：抽屉已打开时也要重读，而不只等到下次开合。 */
    var caseRevision by mutableStateOf(0)
        private set
    var ruleRevision by mutableStateOf(0)
        private set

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
        caseRevision++
    }

    /** 起一卦就记一条（同一卦不重复记：调用方传已有 id 就跳过） */
    fun add(q: String, bg: String, gua: String, cat: String, catKey: String, src: String, zi: Int): String {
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
        return id
    }

    /** 速断只填空项；模型可升级速断，但新请求失败或空白时不得清掉已存断辞。 */
    fun updateDuanci(id: String, text: String, model: Boolean) {
        if (id.isBlank() || text.isBlank()) return
        val a = loadRaw()
        val r = a.firstOrNull { it["id"] == id && it["deleted"].isNullOrEmpty() } ?: return
        if (!model && (r["duanci"].orEmpty().isNotBlank() || r["ans"] == "model")) return
        if (r["duanci"] == text && (!model || r["ans"] == "model")) return
        r["duanci"] = text
        if (model) r["ans"] = "model"
        save(a)
    }

    /** 应验标记：再点一次取消（早期版本 setFb 的取反语义） */
    fun setFb(id: String, fb: String) {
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

    fun setNote(id: String, note: String) {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) r["note"] = note
        save(a)
    }

    fun del(id: String) {
        val a = loadRaw()
        for (r in a) if (r["id"] == id) r["deleted"] = Clock.System.now().toEpochMilliseconds().toString()
        save(a)
    }

    /** 批量软删除进回收站（一次落盘） */
    fun delMany(ids: Set<String>) {
        if (ids.isEmpty()) return
        val a = loadRaw()
        val now = Clock.System.now().toEpochMilliseconds().toString()
        var changed = false
        for (r in a) {
            if (r["id"] in ids && (r["deleted"] ?: "").isEmpty()) {
                r["deleted"] = now
                changed = true
            }
        }
        if (changed) save(a)
    }

    /** 回收站里的（已标记删除） */
    fun loadDeleted(): List<Rec> = loadRaw().filter { (it["deleted"] ?: "").isNotEmpty() }

    fun restore(id: String) = restoreMany(setOf(id))

    /** 只修改当前仍在回收站的目标行，保持原顺序，整批只读写一次。 */
    fun restoreMany(ids: Set<String>? = null) {
        if (ids != null && ids.isEmpty()) return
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

    fun purgeMany(ids: Set<String>? = null) {
        if (ids != null && ids.isEmpty()) return
        val rows = loadRaw()
        val removed = rows.removeAll { row ->
            val id = row["id"]
            id != null && (ids == null || id in ids) && !row["deleted"].isNullOrEmpty()
        }
        if (removed) save(rows)
    }

    fun clearAll() {
        val a = loadRaw()
        val now = Clock.System.now().toEpochMilliseconds().toString()
        for (r in a) if ((r["deleted"] ?: "").isEmpty()) r["deleted"] = now
        save(a)
    }

    /** 全部重置用：卦例本**真删干净**（不进回收站）——早期版本那句 removeItem('xlr-cases') */
    fun wipeCases() {
        save(emptyList())
    }

    /* ---------- 复盘结果（写在同一条记录上，字段名照早期版本 rv/rvWhy/rvRule） ---------- */

    fun setRv(id: String, html: String, why: String, rule: String) {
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
        ruleRevision++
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
    fun mergeCases(incoming: List<Rec>): Int {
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
        return added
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
