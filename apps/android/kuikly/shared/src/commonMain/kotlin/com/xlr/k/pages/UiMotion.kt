package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MonotonicFrameClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import com.tencent.kuikly.compose.animation.AnimatedVisibility
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.CubicBezierEasing
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.expandVertically
import com.tencent.kuikly.compose.animation.fadeIn
import com.tencent.kuikly.compose.animation.fadeOut
import com.tencent.kuikly.compose.animation.shrinkVertically
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clipToBounds
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.animation.core.Easing
import com.tencent.kuikly.compose.animation.core.tween
import kotlinx.coroutines.delay
import kotlin.coroutines.coroutineContext
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.time.TimeSource

/* ★ 动画口径：**一律非线性**。
   所有位移/缩放/透明度/尺寸过渡都走下面这几条缓动曲线，⛔ 不用 LinearEasing、⛔ 不做 1:1 线性插值。
   出场类（进场、升起、落位）用 OUT；收起类用 IN；带回弹的用 BACK。 */
internal val KY_EASE_OUT = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
/* ★ 需要「慢慢起、慢慢收」的一段（卡片撑开 + 键盘收起这两条要严丝合缝地叠在一起），
   用 ease-in-out。起手轻 ⇒ 两条动画之间的半帧错位在画面上看不出来。 */
internal val KY_EASE_IO = CubicBezierEasing(0.4f, 0f, 0.2f, 1f)
internal val KY_EASE_IN = CubicBezierEasing(0.4f, 0f, 1f, 1f)
internal val KY_EASE_BACK = CubicBezierEasing(0.34f, 1.3f, 0.5f, 1f)

/** 宿主在启动、前后台切换和系统减弱动效选项改变时同步。用户自己的雾气档位保持原值。 */
object UiMotion {
    internal var reduced by mutableStateOf(false)
        private set
    internal var active by mutableStateOf(true)
        private set

    fun update(reduced: Boolean, active: Boolean) {
        this.reduced = reduced
        this.active = active
    }
}

/** 屏幕掉帧时跳到时间轴上的对应位置。最后一次一定送达终点，供调用方落实全部里程碑。 */
internal suspend fun playUiTimeline(durationMs: Float, frame: (Float) -> Unit) {
    val hasClock = coroutineContext[MonotonicFrameClock] != null
    val start = TimeSource.Monotonic.markNow()
    while (!UiMotion.reduced) {
        if (hasClock) withFrameNanos { } else delay(16)
        val elapsed = start.elapsedNow().inWholeMilliseconds.toFloat()
        if (elapsed >= durationMs) break
        frame(elapsed)
    }
    frame(durationMs)
}

/** 三页横轨。拖动和落位都写同一个可见坐标，原生卡、顶栏和页面读取的永远是同一帧。 */
internal class PageTrack {
    var x by mutableStateOf(0f)
        private set
    var settling by mutableStateOf(false)
        private set
    private var dragging = false
    private var rawX = 0f
    private var gesture by mutableStateOf(0)
    private var lastWidth = 0f

    fun beginDrag() {
        rawX = x
        dragging = true
        settling = false
        gesture++
    }

    fun dragBy(delta: Float, width: Float, density: Float, unlocked: Boolean) {
        rawX += delta
        val bounded = rawX.coerceIn(if (unlocked) -2f * width else 0f, 0f)
        val over = rawX - bounded
        // 对本次手势累计的越界距离施加一次阻尼，避免每帧重复压缩，反向时也不会突然跳回。
        x = bounded + over * 0.36f / (1f + abs(over) / (150f * density))
    }

    fun endDrag() {
        if (!dragging) return
        dragging = false
        gesture++
    }

    @Composable
    fun settleTo(index: Int, width: Float, easing: Easing) {
        val id = gesture
        val reduced = UiMotion.reduced
        LaunchedEffect(index, width, id, reduced) {
            if (dragging || width <= 0f) return@LaunchedEffect
            val resized = lastWidth != width
            lastWidth = width
            val target = -index * width
            val distance = abs(target - x)
            if (!reduced && !resized && distance >= 1f) {
                settling = true
                val ms = (160 + 140 * (distance / width).coerceAtMost(1f)).roundToInt()
                Animatable(x).animateTo(target, tween(ms, easing = easing)) {
                    if (id == gesture) x = value
                }
            }
            if (id == gesture) {
                x = target
                settling = false
            }
        }
    }
}

/** 只让承载页面的这一层订阅逐帧位移。保留 Kuikly 需要的组合期读值。 */
@Composable
internal fun PageTrack.PageLayer(offset: Float, y: Float = 0f, content: @Composable () -> Unit) {
    val tx = x + offset
    Box(Modifier.fillMaxSize().graphicsLayer { translationX = tx; translationY = y }) {
        content()
    }
}

/** 箭头与内容从同一行开始转动和展开，折回途中仍可反向。 */
@Composable
internal fun Modifier.disclosureRotation(open: Boolean): Modifier {
    val angle by animateFloatAsState(
        if (open) 90f else 0f,
        tween(if (UiMotion.reduced) 0 else 190, easing = KY_EASE_OUT),
    )
    return graphicsLayer { rotationZ = angle }
}

@Composable
internal fun EvidenceSection(open: Boolean, nested: Boolean = false, content: @Composable () -> Unit) {
    if (UiMotion.reduced) {
        if (open) content()
        return
    }
    // Kuikly 先排版完整内容，需在表头下面再裁切一次，防止文字在展开时穿过表头。
    Box(Modifier.fillMaxWidth().clipToBounds()) {
        AnimatedVisibility(
            visible = open,
            enter = expandVertically(
                animationSpec = tween(if (nested) 220 else 280, easing = KY_EASE_OUT),
                expandFrom = Alignment.Top,
            ) + fadeIn(tween(if (nested) 160 else 200)),
            exit = shrinkVertically(
                animationSpec = tween(if (nested) 180 else 220, easing = KY_EASE_IN),
                shrinkTowards = Alignment.Top,
            ) + fadeOut(tween(if (nested) 120 else 160)),
        ) { content() }
    }
}
