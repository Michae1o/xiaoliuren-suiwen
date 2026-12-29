package com.xlr.k.widget

import com.xlr.k.pages.widgetLunarShort
import com.xlr.k.pages.widgetZhiName
import com.xlr.k.pages.widgetZiOfHour
import java.util.Calendar

internal data class WidgetShichenClock(
    val lunarShort: String,
    val zi: Int,
    val ziName: String,
    val alias: String,
    val hourRange: String,
    val quietLine: String,
)

/**
 * 当下天时计算（恪守「不疑不占，占了才有」：只推当下时辰与农历，绝不预排落宫）。
 */
internal object WidgetClock {
    private val aliasPools: Array<Array<String>> = arrayOf(
        arrayOf("夜半", "子夜", "夜分", "中夜", "未旦", "宵分"),
        arrayOf("鸡鸣", "荒鸡"),
        arrayOf("平旦", "平明", "旦明", "黎明", "早旦", "日旦", "昧旦", "早晨", "早朝", "昧爽", "旦日", "旦时"),
        arrayOf("日出", "日上", "日生", "日始", "日晞", "旭日", "破晓"),
        arrayOf("食时", "早食", "宴食", "蚤食"),
        arrayOf("隅中", "日禺", "禺中"),
        arrayOf("日中", "日正", "日午", "日高", "正午", "亭午", "日当午"),
        arrayOf("日昳", "日昃", "日仄", "日侧", "日跌", "日斜"),
        arrayOf("晡时", "馎时", "日馎", "日稷", "夕食"),
        arrayOf("日入", "日没", "日沉", "日西", "日落", "日逝", "日晏", "日旰", "日晦", "傍晚"),
        arrayOf("黄昏", "日夕", "日末", "日暮", "日晚", "日闇", "日堕", "日曛", "曛黄"),
        arrayOf("人定", "定昏", "夤夜"),
    )

    private val quietLines: Array<String> = arrayOf(
        "六宫在侧，静候一问。",
        "疑而不决，卦以决疑。",
        "心诚则灵，心静则明。",
        "天地不语，静听起落。",
        "机发于心，动于毫芒。",
        "卦不空起，问过便放下。",
        "凝神定虑，不过求个心安。",
        "当下即是局，无事且静观。",
        "起一念，动一机，问便问了。",
        "事有前因，动念方成占。",
        "不疑不占，心定自明。",
        "夜深六宫静，有疑再相问。",
    )

    private val hourRanges: Array<String> = arrayOf(
        "23:00 - 01:00", "01:00 - 03:00", "03:00 - 05:00", "05:00 - 07:00",
        "07:00 - 09:00", "09:00 - 11:00", "11:00 - 13:00", "13:00 - 15:00",
        "15:00 - 17:00", "17:00 - 19:00", "19:00 - 21:00", "21:00 - 23:00",
    )

    private val boundaryHours = intArrayOf(0, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23)

    private fun shichenAlias(zi: Int, y: Int, m: Int, d: Int): String {
        val pool = aliasPools[(zi - 1).coerceIn(0, 11)]
        if (pool.size <= 1) return pool.firstOrNull().orEmpty()
        var h = ((y.toLong() * 10000L + m.toLong() * 100L + d.toLong()) * 31L + zi.toLong()).toULong()
        h = h xor (h shr 30)
        h *= 0xbf58476d1ce4e5b9UL
        h = h xor (h shr 27)
        h *= 0x94d049bb133111ebUL
        h = h xor (h shr 31)
        val count = (pool.size - 1).toULong()
        val idx = (h % count).toInt() + 1
        return pool[idx]
    }

    fun now(cal: Calendar = Calendar.getInstance()): WidgetShichenClock {
        val y = cal.get(Calendar.YEAR)
        val m = cal.get(Calendar.MONTH) + 1
        val d = cal.get(Calendar.DAY_OF_MONTH)
        val hour = cal.get(Calendar.HOUR_OF_DAY)
        val zi = widgetZiOfHour(hour).coerceIn(1, 12)
        return WidgetShichenClock(
            lunarShort = widgetLunarShort(y, m, d),
            zi = zi,
            ziName = widgetZhiName(zi),
            alias = shichenAlias(zi, y, m, d),
            hourRange = hourRanges[zi - 1],
            quietLine = quietLines[zi - 1],
        )
    }

    /** 下一个时辰交界（01/03/../23 时）或零点换日（00:00:01）的毫秒时间戳。 */
    fun nextBoundaryMillis(nowMillis: Long = System.currentTimeMillis()): Long {
        val base = Calendar.getInstance().apply {
            timeInMillis = nowMillis
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 1)
            set(Calendar.MILLISECOND, 0)
        }
        for (dayOffset in 0..2) {
            val dayCal = (base.clone() as Calendar).apply {
                if (dayOffset > 0) add(Calendar.DAY_OF_MONTH, dayOffset)
            }
            for (h in boundaryHours) {
                dayCal.set(Calendar.HOUR_OF_DAY, h)
                val t = dayCal.timeInMillis
                if (t > nowMillis + 1500L) return t
            }
        }
        return nowMillis + 2 * 60 * 60 * 1000L
    }
}
