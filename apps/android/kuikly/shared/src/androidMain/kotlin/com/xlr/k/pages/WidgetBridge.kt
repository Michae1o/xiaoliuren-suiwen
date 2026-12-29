package com.xlr.k.pages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.xlr.k.judge.ZHI
import com.xlr.k.judge.lunarOf

/** 同步给安卓桌面小组件的「已占那一卦」轻量快照（只有用户在卦台真正起过卦才存在）。 */
data class WidgetCaseSnapshot(
    val id: String,
    val q: String,
    val gua: String,
    val g1: String,
    val g2: String,
    val g3: String,
    val zi: Int,
    val ziName: String,
    val cat: String,
    val quickBrief: String,
    val stamp: String,
    val jxGrade: String, // "good" | "neutral" | "bad"
)

/** 小组件触发的深链导航请求（由 MainActivity 写入，RootScreen / RecordsDrawer 消费一次）。 */
internal data class PendingWidgetRoute(
    val seq: Int,
    val route: String, // "now" | "ask" | "recent"
    val caseId: String = "",
)

internal var pendingWidgetRoute by mutableStateOf<PendingWidgetRoute?>(null)
    private set

private var widgetRouteSeq = 0

/** 供宿主 MainActivity 在收到 suiwen:// 深链或快捷方式时调用。 */
fun requestWidgetRoute(route: String, caseId: String = "") {
    widgetRouteSeq++
    pendingWidgetRoute = PendingWidgetRoute(widgetRouteSeq, route, caseId)
}

internal fun clearPendingWidgetRoute(seq: Int) {
    if (pendingWidgetRoute?.seq == seq) {
        pendingWidgetRoute = null
    }
}

/** 供宿主小组件直接复用判据层的农历换算（判据只存一份，不另抄）。 */
private val WIDGET_LUNAR_MONTHS = arrayOf(
    "正月", "二月", "三月", "四月", "五月", "六月",
    "七月", "八月", "九月", "十月", "冬月", "腊月",
)

private val WIDGET_LUNAR_DAYS = arrayOf(
    "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
    "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
    "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十",
)

fun widgetLunarShort(y: Int, m: Int, d: Int): String {
    val lunar = lunarOf(y, m, d) ?: return ""
    val mIdx = (lunar.m - 1).coerceIn(0, 11)
    val dIdx = (lunar.d - 1).coerceIn(0, 29)
    val leap = if (lunar.leap == 1) "闰" else ""
    return "$leap${WIDGET_LUNAR_MONTHS[mIdx]}${WIDGET_LUNAR_DAYS[dIdx]}"
}

/** 公历小时（0..23）→ 十二时辰序号（1=子..12=亥）。 */
fun widgetZiOfHour(hour: Int): Int = ((hour + 1) % 24) / 2 + 1

/** 十二时辰序号（1..12）→ 地支字（子..亥）。 */
fun widgetZhiName(zi: Int): String = ZHI[(zi - 1).coerceIn(0, 11)]

private fun widgetGradeOfPalace(palace: String): String = when (palace) {
    "大安", "速喜", "小吉" -> "good"
    "留连" -> "neutral"
    else -> "bad"
}

private fun cleanWidgetBrief(raw: String, maxChars: Int = 36): String {
    val stripped = raw
        .replace("**", "")
        .replace("【结论】", "")
        .replace("【先看】", "")
        .lineSequence()
        .map { it.trim() }
        .firstOrNull { it.isNotEmpty() && !(it.startsWith("【") && it.endsWith("】")) }
        ?: ""
    if (stripped.length <= maxChars) return stripped
    return stripped.substring(0, maxChars - 1) + "…"
}

private fun cleanWidgetCat(raw: String): String {
    val t = raw.trim()
    if (t.isEmpty() || t.startsWith("通用") || t.contains("不分")) return ""
    val cut = t.indexOfAny(charArrayOf('（', '(', ' ', '·'))
    return if (cut > 0) t.substring(0, cut).trim() else t
}

/** 从卦例本读取最近一条未删除的卦例（供小组件渲染已占态）。 */
fun widgetLatestCase(): WidgetCaseSnapshot? {
    val live = RecStore.load()
    val latest = live.lastOrNull() ?: return null
    val gua = latest["gua"].orEmpty().trim()
    val parts = gua.split("·", " ", "\u3000", "，", ",").map { it.trim() }.filter { it.isNotEmpty() }
    val g1 = parts.getOrElse(0) { "" }
    val g2 = parts.getOrElse(1) { "" }
    val g3 = parts.getOrElse(2) { g1 }
    if (g3.isEmpty()) return null
    val zi = (latest["zi"]?.toIntOrNull() ?: 1).coerceIn(1, 12)
    return WidgetCaseSnapshot(
        id = latest["id"].orEmpty(),
        q = latest["q"].orEmpty().trim(),
        gua = gua,
        g1 = g1,
        g2 = g2,
        g3 = g3,
        zi = zi,
        ziName = widgetZhiName(zi),
        cat = cleanWidgetCat(latest["cat"].orEmpty()),
        quickBrief = cleanWidgetBrief(latest["duanci"].orEmpty(), maxChars = 36),
        stamp = latest["t"].orEmpty().trim(),
        jxGrade = widgetGradeOfPalace(g3),
    )
}

/** 当前 App 选中的皮肤 key（未加载时直接读持久化）。 */
fun widgetCurrentSkin(): String {
    val k = Platform.get?.invoke("K_SKIN")
    return if (k != null && SKINS.any { it.key == k }) k else Skin.cur
}

/** 小组件原地点击换肤印点时，把新皮肤同步回正在运行的主 App 状态。 */
fun widgetSyncSkinFromHost(key: String) {
    if (SKINS.any { it.key == key } && Skin.cur != key) {
        Skin.apply(key)
    }
}
