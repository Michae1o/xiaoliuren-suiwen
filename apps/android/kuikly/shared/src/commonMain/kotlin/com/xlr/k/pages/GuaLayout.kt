package com.xlr.k.pages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.drawscope.DrawScope
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** 宿主统一以 dp/pt 传入安全区。顶栏保留原有留白，键盘单独处理。 */
object SystemBarSpace {
    internal var top by mutableStateOf(46f)
        private set
    internal var bottom by mutableStateOf(0f)
        private set

    fun update(top: Float, bottom: Float) {
        this.top = maxOf(46f, top)
        this.bottom = maxOf(0f, bottom)
    }
}

/** 贰页和起卦动画使用同一套 dp 几何。圆环落在盘心，窄屏先收侧边留白再缩圆。 */
internal class GuaLayout(width: Float, val height: Float) {
    val compact = height < 720f
    val side = ((width - 292f) / 2f).coerceIn(16f, 44f)
    val top = maxOf(if (compact) 98f else 115f, SystemBarSpace.top + 52f)
    val bottom = maxOf(if (compact) 24f else 71f, SystemBarSpace.bottom)
    val readingBottom = maxOf(36f, SystemBarSpace.bottom)
    val readingWidth = (width - 2f * side - 36f).coerceAtLeast(0f)
    val ringInset = 13f
    val diameter = minOf((width - 2f * side).coerceAtLeast(0f), (height - 382f).coerceIn(224f, 292f))
    val centerY = top + ringInset + diameter / 2f
}

/** 只在短中文标题最后一行刚好剩一个字时收一点字号，正文与可复制文字保持原样。 */
internal fun readingTitleSize(text: String, width: Float, size: Float): Float {
    if (size != 30f || width <= 0f || text.length !in 5..18) return size
    if (text.any { it !in '\u3400'..'\u9fff' && it !in "，。！？、" }) return size
    val spacing = 1f
    val count = (width / (size + spacing)).toInt()
    if (count < 4 || text.length % count != 1) return size
    val fit = (width - 2f) / (count + 1) - spacing
    return if (fit >= 26f) fit else size
}

/** 宫名之间的虚线。角度与宫位共用十二点起点，避开小字和放大后的落宫圆。 */
internal fun DrawScope.drawRingLinks(landIndex: Int, ink: Color) {
    val radius = size.width * (104f / 292f)
    val center = size.width / 2f
    fun point(degrees: Float): Offset {
        val angle = degrees * (PI / 180)
        return Offset(center + radius * cos(angle).toFloat(), center + radius * sin(angle).toFloat())
    }
    // 16° 留出约 28dp。落宫圆半径 37dp，弹起后约 40dp，24° 留出约 43dp。
    fun gap(index: Int) = if (index % 6 == landIndex) 24f else 16f
    repeat(6) { i ->
        val start = i * 60f - 90f + gap(i)
        val sweep = 60f - gap(i) - gap(i + 1)
        val count = if (sweep < 24f) 3 else 4
        val step = sweep / (count * 2 - 1)
        repeat(count) { j ->
            val a = start + 2 * j * step
            drawLine(ink, point(a), point(a + step), strokeWidth = size.width * .004f)
        }
    }
}
