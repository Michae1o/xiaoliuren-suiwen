package com.xlr.k.pages

import com.xlr.k.judge.Rec
import com.xlr.k.judge.parseRows

/**
 * 抽屉、回观和设置常在同一帧读取同一份记录。每个存储键只保留最新一次解析，
 * 始终比较实际读回的原文。调用者可以直接修改返回的列表和行，不会污染下次读取。
 */
internal class RecordRows {
    private class Snapshot(val text: String, val rows: List<Rec>)

    @kotlin.concurrent.Volatile
    private var recent: Snapshot? = null

    fun read(text: String?): MutableList<Rec> {
        if (text.isNullOrEmpty() || text == "[]") {
            recent = null
            return mutableListOf()
        }
        val snapshot = recent?.takeIf { it.text == text }
            ?: Snapshot(text, parseRows(text)).also { recent = it }
        return copyRows(snapshot.rows)
    }

    fun written(text: String, rows: List<Rec>) {
        recent = if (rows.isEmpty()) null else Snapshot(text, copyRows(rows))
    }

    private fun copyRows(rows: List<Rec>): MutableList<Rec> =
        rows.mapTo(ArrayList(rows.size)) { it.toMutableMap() }
}
