package com.xlr.k.judge

import java.time.LocalDate
import java.util.Base64
import kotlinx.datetime.LocalDateTime

// 直接调用开源 Kotlin 源码。所有文本（含空白与标点）按 UTF-8 比较，不存入仓库。
private fun emit(kind: String, args: String, expected: String) {
    println("$kind\t$args\t" + Base64.getEncoder().encodeToString(expected.toByteArray()))
}

private fun describe(c: Cast?): String {
    if (c == null) return "-"
    val lunar = c.lunar?.let { listOf(it.y, it.m, it.d, it.leap).joinToString(",") } ?: ""
    return listOf(c.mode, c.steps.joinToString(","), c.zi, c.gi.joinToString(","),
                  c.g.joinToString(","), c.ziName, c.src, lunar).joinToString("|")
}

private fun describeBlock(block: Block) =
    (listOf(block.n, block.t, block.d, block.disabled.toString()) +
        block.items.flatMap { listOf(it.lb, it.tx, it.src) }).joinToString("\u001f")

fun main() {
    val now = LocalDateTime(2026, 10, 28, 12, 30)
    emit("prompt", "all", (listOf(SYS, FOLLOW_HEAD, FOLLOW_L_JUDGE, FOLLOW_L_DUANCI,
        FOLLOW_L_ASKED, FOLLOW_L_FIRST, FOLLOW_L_ASK, FOLLOW_L_RULES, FOLLOW_Q_PRE, FOLLOW_A_PRE,
        FOLLOW_COLON) + FOLLOW_RULES).joinToString("\u001f"))
    for (cycle in listOf("h11", "h12", "h23", "h24")) {
        for (h in 0..23) for (m in 0..59) {
            val dt = LocalDateTime(2026, 10, 28, h, m)
            emit("clock", "$cycle $h $m", describe(castByClock(dt, hourCycle = cycle)))
        }
    }
    var date = LocalDate.of(LUNAR.keys.min() - 1, 12, 31)
    val end = LocalDate.of(LUNAR.keys.max() + 1, 1, 1)
    while (date <= end) {
        emit("date", date.toString(), describe(castByDate(date.toString(), dt = now)))
        date = date.plusDays(1)
    }
    val numbers = listOf("0,0,0", "-2, 7 ,0", "1, ,3", "1,,3", "+1,0008,4", "１,２,０",
                         "2147483648,3,4", "4,9,invalid")
    for (input in numbers) {
        val n = input.split(",")
        emit("numbers", input, describe(castByNums(n, 12, now)))
        emit("manual", input, describe(castByClock(now, n, 1)))
    }
    val tidy = listOf("不小5小，。，。", "1中文!半角,符号?数字123不变", "** 1起首　", "正文\u200b：行尾  \n第二段。。")
    for (text in tidy) emit("tidy", Base64.getEncoder().encodeToString(text.toByteArray()), tidyDuanci(text))
    val examples = linkedMapOf(
        "general" to "这件事什么时候能解决", "marriage" to "和他适合结婚吗",
        "preg" to "怀的是男孩还是女孩", "ill" to "什么时候能出院",
        "lost" to "我丢的钥匙在哪", "money" to "借出去的钱能收回来吗",
        "work" to "我这次面试能过吗", "weather" to "明天会下雨吗",
        "fengshui" to "这房子风水怎么样", "intent" to "他在想什么",
        "exam" to "考试成绩如何", "law" to "这场官司能赢吗",
        "travel" to "明天出行顺利吗", "shefu" to "手里藏了什么", "gamble" to "这次能赢吗")
    check(examples.keys == CATS.keys)
    val queries = examples.toList() + listOf("money" to "能挣多少钱", "lost" to "人能找回来吗",
        "weather" to "何时会晴", "preg" to "有没有怀孕", "travel" to "他几点到家",
        "general" to "有几个人", "marriage" to "近期能不能复合")
    val keywords = CATS.values.flatMap { it.kw }
    for (q in (keywords + keywords.zipWithNext { a, b -> a+b } +
        QUICK_CASES.map { it.q } + queries.map { it.second } + "无匹配").distinct()) {
        emit("category", q, autoCat(q))
    }
    for (g in GONG) for (z in 1..12) {
        val b = bodyUse(g, z)
        emit("body", "$g $z", listOf(b.t, b.jx, b.txt, b.why).joinToString("|"))
    }
    // 三个独立步长各取 1..6，穷举 6³ 个落宫序列。昼夜各取一个时辰。
    for (a in 1..6) for (b in 1..6) for (d in 1..6) {
        val nums = listOf("$a", "$b", "$d")
        for (z in listOf(1, 7)) {
            val cast = castByNums(nums, z, now)
            val key = "$a$b$d $z"
            if (z == 1) {
                emit("gBlock", "$a$b$d", describeBlock(gBlock(buildContext("", "", "general", cast))))
            }
            for ((cat, q) in queries) {
                val ctx = buildContext(q, "测试背景", cat, cast)
                val input = "$key $cat $q"
                emit("quick", input, quickRead(ctx, now))
                if (z == 7 && examples[cat] == q) {
                    val blocks = buildBlocks(ctx)
                    emit("blocks", input, blocks.joinToString("\u001e", transform = ::describeBlock))
                    emit("plain", input, plainAll(ctx, blocks))
                }
            }
        }
    }
    emit("complete", "end", "OK")
}
