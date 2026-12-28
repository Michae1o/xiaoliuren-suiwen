package com.xlr.k.pages

import com.xlr.k.judge.tidyDuanci

/* 断辞正文排版（旧 apps/mobile-web/src/data/docRender.js ＋ legacy.css #llmPane #doc 那几条）
   规则：先 tidyDuanci 清洗 → 按行拆：
     · 空行           ⇒ 段距 7px
     · 【xxx】余下文字 ⇒ 小节标题 h4（13/500/上 14 下 4）
     · 首块正文：
         · 前面没有小标题 ⇒ 本机速断：立成大字（44px 衬线、判定色，这里按屏宽取 34）
         · 前面有小标题   ⇒ 模型结论，长结论的括注另起一行
     · 其余           ⇒ 普通正文 13.5 / 行高 1.95
   判词与括注：`判定词（括注）余下` ⇒ 判词上判定色、括注降灰降一档、余下照常。 */

internal sealed interface DocBlk {
    data class H(val t: String) : DocBlk
    /** kind: 0 普通 / 1 速断大字 / 2 模型结论 / 3 长结论下方的括注 */
    data class P(val t: String, val kind: Int) : DocBlk
    data object Gap : DocBlk
}

private val RE_HEAD = Regex("^【(.+?)】\\s*(.*)$")
internal val docVerdict = Regex("^(\\*\\*)?([^（）()*]{1,16})(?:\\*\\*)?（([^（）]{0,44})）(\\*\\*)?(.*)$")
private val longNote = Regex("^([^（）]{17,72})(（[^（）]{1,32}）)$")
private val RE_BOLD = Regex("\\*\\*(.+?)\\*\\*")

/* 去掉粗体标记。★ 速断/模型现在常写「**正文**（括注）」——
   旧正则的正文段允许吃进 `*`，闭口的 `**` 会被吞进正文，渲染出来就是
   「…太阳**（速喜）」。这里把落单的 `**` 也一并清掉，兜住所有老格式。 */
internal fun stripBold(s: String): String = s.replace(RE_BOLD, "$1").replace("**", "")

private data class ParagraphState(var headSeen: Boolean = false, var bodySeen: Boolean = false) {
    fun consume(line: String, bigFirst: Boolean, out: MutableList<DocBlk>) {
        val s = line.trim()
        if (s.isEmpty()) {
            out.add(DocBlk.Gap)
            return
        }
        val heading = if (s.startsWith('【')) RE_HEAD.find(s) else null
        if (heading != null) {
            out.add(DocBlk.H("【" + heading.groupValues[1] + "】"))
            headSeen = true
        }
        val text = heading?.groupValues?.get(2) ?: s
        if (text.isEmpty()) return
        val kind = if (bodySeen) 0 else if (headSeen || !bigFirst) 2 else 1
        bodySeen = true
        if (bigFirst) out.add(DocBlk.P(text, kind))
        else modelParagraphs(text, kind, out)
    }
}

// 只拆展示块，记录和复制仍取原文。引号、括号和强调中的标点不作分段。
private fun modelParagraphs(text: String, initial: Int, out: MutableList<DocBlk>) {
    var kind = initial
    fun emit(part: String) {
        val m = if (kind == 2 && '（' in part) longNote.matchEntire(stripBold(part)) else null
        if (m == null) out.add(DocBlk.P(part, kind))
        else {
            out.add(DocBlk.P(m.groupValues[1], 2))
            out.add(DocBlk.P(m.groupValues[2], 3))
        }
    }
    if (text.length < 52) return emit(text)
    var start = 0
    var depth = 0
    var emphasis = false
    var code = false
    var i = 0
    while (i < text.length - 10) {
        val ch = text[i++]
        if (ch == '`') { code = !code; continue }
        if (code) continue
        if (ch == '*' && text[i] == '*') { emphasis = !emphasis; i++; continue }
        when (ch) {
            in "（(【「『“《[" -> depth++
            in "）)】」』”》]" -> depth = (depth - 1).coerceAtLeast(0)
        }
        if (depth > 0 || emphasis || ch !in "。！？；" || text[i] in "。！？；…") continue
        if (kind != 2 && i - start < (if (ch == '；') 54 else 42)) continue
        emit(text.substring(start, i))
        out.add(DocBlk.Gap)
        kind = 0
        start = i
    }
    emit(text.substring(start))
}

internal fun docBlocks(raw: String, bigFirst: Boolean = true): List<DocBlk> {
    val state = ParagraphState()
    val out = mutableListOf<DocBlk>()
    for (line in tidyDuanci(raw).splitToSequence('\n')) state.consume(line, bigFirst, out)
    return out
}

/**
 * 每张断辞卡只复用已经换行的段落。末行还可能变为标题或拆出结论，不能提前提交。
 * 清洗仍交给 tidyDuanci。只有完整正文行才能截断前缀，空白或单独的 ** 可能
 * 与下一行的文字一起被清洗。收到回改时重新排版，旧列表始终保持不变。
 */
internal class ReadingDocument(private val bigFirst: Boolean) {
    private var prefix = ""
    private var state = ParagraphState()
    private val complete = mutableListOf<DocBlk>()

    fun render(raw: String): List<DocBlk> {
        if (!raw.startsWith(prefix)) {
            prefix = ""
            state = ParagraphState()
            complete.clear()
        }
        val tail = raw.substring(prefix.length)
        val text = tidyDuanci(tail)
        val current = state.copy()
        val out = ArrayList<DocBlk>(complete.size + 2)
        out.addAll(complete)
        var start = 0
        while (true) {
            val newline = text.indexOf('\n', start)
            if (newline < 0) break
            current.consume(text.substring(start, newline), bigFirst, out)
            start = newline + 1
        }
        // 跳过纯空行。只在明确的文字、标点之后复用，单独成行的格式标记留到下一批。
        var end = start - 1
        while (end >= 0 && text[end].isWhitespace()) end--
        if (end >= 0 && (text[end].isLetterOrDigit() || text[end] in "。！？：；，）」】.!?")) {
            prefix = raw.substring(0, raw.lastIndexOf('\n') + 1)
            complete.addAll(out.subList(complete.size, out.size))
            state = current.copy()
        }
        current.consume(text.substring(start), bigFirst, out)
        return out
    }
}
