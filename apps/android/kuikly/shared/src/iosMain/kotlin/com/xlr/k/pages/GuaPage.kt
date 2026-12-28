package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.CubicBezierEasing
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.BoxWithConstraints
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.offset
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.lazy.LazyColumn
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.text.style.TextAlign
import com.tencent.kuikly.compose.ui.unit.dp
import com.xlr.k.judge.Cast
import com.xlr.k.judge.Context
import kotlin.math.cos
import kotlin.math.sin

/* 贰页 · 掌诀圆盘与落卦信息。 */
internal val KY_ACCENT: Color get() = Skin.def.accent

private val GONG = listOf(
    Triple("大安", "水", ""),
    Triple("留连", "土", "地"),
    Triple("速喜", "火", ""),
    Triple("赤口", "金", ""),
    Triple("小吉", "木", "人"),
    Triple("空亡", "土", "天"),
)

@Composable
internal fun GuaContent(onNext: () -> Unit, active: Boolean, onBack: () -> Unit = {}) {
    val ctx = Session.ctx
    val cast = Session.cast
    /* 没起卦（比如刚点过「新开一卦」）也给一句人话，别留一片空白 ——
       起「起过一卦就随便切页」，所以这两页真会被翻到没卦的状态。 */
    if (ctx == null || cast == null) {
        NoGuaHint(onBack = onBack)
        return
    }
    // 优先保留原来的 292dp 圆盘和留白。小屏用同一尺寸计算虚线、宫位和落宫圆。
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val layout = remember(maxWidth, maxHeight, SystemBarSpace.top, SystemBarSpace.bottom) {
            GuaLayout(maxWidth.value, maxHeight.value)
        }
        LazyColumn(
            modifier = Modifier.fillMaxSize()
                .padding(horizontal = layout.side.dp)
                .padding(top = layout.top.dp, bottom = layout.bottom.dp)
        ) {
            item {
                GuaCard(ctx, cast, active, layout, onNext)
            }
        }
    }
}

@Composable
private fun GuaCard(ctx: Context, cast: Cast, active: Boolean, layout: GuaLayout, onNext: () -> Unit) {
    val compact = layout.compact
    val shape = RoundedCornerShape(Skin.rCard)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .glassMaterial(shape)
            .padding(top = layout.ringInset.dp, bottom = 7.dp)
    ) {
        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            /* ringIn：0.72s，透明度 0→1，缩放 .94→1，阻尼曲线 */
            var shown by remember(Session.castSeq) { mutableStateOf(UiMotion.reduced || !active) }
            LaunchedEffect(Session.castSeq) { shown = true }
            val p by animateFloatAsState(
                targetValue = if (shown) 1f else 0f,
                animationSpec = tween(if (UiMotion.reduced) 0 else 720, easing = KY_EASE_OUT),
            )
            Box(
                modifier = Modifier.graphicsLayer {
                    alpha = p
                    scaleX = 0.94f + 0.06f * p
                    scaleY = 0.94f + 0.06f * p
                }
            ) {
                WalkRing(landIndex = cast.gi[2], gi = cast.gi, active = active, box = layout.diameter)
            }
        }
        Spacer(modifier = Modifier.height(if (compact) 9.dp else 16.dp))
        Box(modifier = Modifier.fillMaxWidth().height(1.dp).background(KY_LINE))
        Column(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = if (compact) 14.dp else 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            GuaInfo(ctx, cast)
        }
        Spacer(modifier = Modifier.height(if (compact) 12.dp else 24.dp))
        Box(modifier = Modifier.padding(horizontal = 15.dp)) {
            PrimaryButton("看断辞 · 结果 →", onNext)
        }
    }
}

/* 掌诀圆环 */
@Composable
private fun WalkRing(landIndex: Int, gi: List<Int>, active: Boolean, box: Float) {
    val instant = UiMotion.reduced || !active
    var n by remember(Session.castSeq) { mutableStateOf(if (instant) 3 else 0) }
    LaunchedEffect(Session.castSeq, instant) {
        if (instant) n = 3
        if (n == 3) return@LaunchedEffect
        kotlinx.coroutines.delay(760)
        n = 1
        kotlinx.coroutines.delay(230)
        n = 2
        kotlinx.coroutines.delay(230)
        n = 3
    }
    val pop by animateFloatAsState(
        targetValue = if (n >= 3) 1f else 0f,
        animationSpec = tween(if (instant) 0 else 260, easing = CubicBezierEasing(0.34f, 1.18f, 0.5f, 1f)),
    )
    val landIn by animateFloatAsState(
        targetValue = if (n >= 3) 1f else 0f,
        animationSpec = tween(if (instant) 0 else 240, easing = KY_EASE_OUT),
    )
    val r = box * (104f / 292f)
    val cell = box * (74f / 292f)
    val ringInk = KY_INK.copy(alpha = if (Skin.dark) 0.24f else 0.15f)
    val center = box / 2f
    Box(modifier = Modifier.size(box.dp)) {
        Canvas(modifier = Modifier.fillMaxSize()) { drawRingLinks(landIndex, ringInk) }
        GONG.forEachIndexed { i, g ->
            val ang = (i * 60.0 - 90.0) * 3.14159265 / 180.0
            val left = center + cos(ang).toFloat() * r - cell / 2f
            val top = center + sin(ang).toFloat() * r - cell / 2f
            val isLand = i == landIndex
            Box(
                modifier = Modifier
                    .offset(x = left.dp, y = top.dp)
                    .size(cell.dp)
                    .graphicsLayer {
                        if (isLand) {
                            val s = 1f + 0.08f * pop
                            scaleX = s
                            scaleY = s
                        }
                    }
                    .clip(RoundedCornerShape(999.dp))
                    .background(if (isLand) KY_ACCENT_BG2.copy(alpha = KY_ACCENT_BG2.alpha * landIn) else Color.Transparent)
                    .border(
                        width = if (isLand) 1.dp else 0.dp,
                        color = if (isLand) KY_ACCENT_LINE else Color.Transparent,
                        shape = RoundedCornerShape(999.dp),
                    ),
                contentAlignment = Alignment.Center,
            ) {
                // 角色标记独立定位。天、地、人依次出现时，宫名保持在圆心，重宫也不挤动。
                val roles = gi.take(n).mapIndexedNotNull { index, palace ->
                    if (palace != i) null else when (index) { 0 -> "天"; 1 -> "地"; else -> "人" }
                }
                if (roles.isNotEmpty()) {
                    Text_(
                        text = roles.joinToString("·"),
                        fontSize = 9f, lineHeight = 12f, color = KY_ACCENT,
                        modifier = Modifier.offset(y = (-16).dp).graphicsLayer { alpha = 0.72f + 0.28f * landIn },
                    )
                }
                Text_(
                    text = g.first,
                    fontSize = 15f,
                    lineHeight = 17f,
                    serif = true,
                    weight = if (isLand) 600 else 400,
                    color = if (isLand) KY_ACCENT else KY_INK,
                )
            }
        }
        /* 中心那一行 */
        Column(
            modifier = Modifier.align(Alignment.Center).width((r * 1.2f).dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text_(text = "天 · 地 · 人", fontSize = 9.5f, lineHeight = 12f, letterSpacing = 1.9f, color = KY_DIM2)
        }
    }
}

@Composable
private fun GuaInfo(ctx: Context, cast: Cast) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            cast.g.take(3).forEachIndexed { index, palace ->
                if (index > 0) {
                    Text_(text = "·", fontSize = 14f, lineHeight = 29f,
                        modifier = Modifier.padding(horizontal = 8.dp), color = KY_DIM2)
                }
                Text_(text = palace, fontSize = 21f, lineHeight = 31f, serif = true,
                    letterSpacing = 2.2f, color = KY_DIM, maxLines = 1)
            }
            Text_(text = cast.ziName + "时", fontSize = 12.5f, lineHeight = 24f,
                modifier = Modifier.padding(start = 10.dp), color = KY_DIM, maxLines = 1)
        }
        /* .q：整行居中，12.5 / 1.75 */
        Text_(
            text = ctx.q,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp).padding(top = 12.dp),
            fontSize = 12.5f,
            lineHeight = 21.9f,
            color = KY_DIM,
            align = TextAlign.Center,
        )
        /* 「落宫 小吉」那条宽胶囊也删了（图一红框）：圆盘上落宫本来就高亮着，
           这条只是把同一个信息再说一遍，白占一整行高度。 */
        /* 五行 / 体用 / 事类 三颗胶囊**删掉了**（「红框位置的信息可以隐藏了或者删了，
           因为占位置，还会在一些手机里把下面的『看断辞 · 结果』按钮顶到下面」）。
           体用与五行在叁页断辞里本来就有正文，这里不再重复占高度。 */
    }
}

/* .chips .tag：高 31 的圆角胶囊，底透明、边 1px --line，标签灰、值墨色 600 */
@Composable
private fun Chip(tag: String, value: String) {
    Row(
        modifier = Modifier
            .height(31.dp)
            .clip(RoundedCornerShape(999.dp))
            .glassMaterial(RoundedCornerShape(999.dp), control = true)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text_(text = tag, fontSize = 12f, lineHeight = 31f, color = KY_DIM2)
        Spacer(modifier = Modifier.width(7.dp))
        Text_(text = value, fontSize = 12f, lineHeight = 31f, weight = 500)
    }
}

/* .vnext button：满宽、最小 58 高、实心 accent、字色用底色、圆角 999、18/600 字距 .24em */
@Composable
private fun PrimaryButton(label: String, onClick: () -> Unit) {
    val reduced = UiMotion.reduced
    val rise = remember(Session.castSeq) { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Session.castSeq, reduced) {
        if (reduced) rise.snapTo(1f) else rise.animateTo(1f, tween(300, easing = KY_EASE_OUT))
    }
    val riseNow = rise.value
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(58.dp)
            .graphicsLayer {
                alpha = riseNow
                translationY = (1f - riseNow) * 10f * density
            }
            .pressSpring(scale = 0.97f, haptic = true) { onClick() }
            .clip(RoundedCornerShape(999.dp))
            .glassMaterial(RoundedCornerShape(999.dp), control = true, primary = true),
        contentAlignment = Alignment.Center,
    ) {
        Text_(
            text = label,
            fontSize = 18f,
            lineHeight = 22f,
            weight = 500,
            letterSpacing = 4.32f,
            color = KY_PRIMARY_LABEL,
        )
    }
}

/* 还没起卦时的空态（贰/叁页共用）。
   ⛔ 别留一片空白：一句话 + 一颗回壹页的胶囊。 */
@Composable
internal fun NoGuaHint(onBack: () -> Unit) {
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text_(text = "还没起卦", fontSize = 15f, lineHeight = 24f, color = KY_DIM2)
            Spacer(modifier = Modifier.height(8.dp))
            Text_(
                text = "回壹页把所问写清楚，起一卦就有这一页了",
                fontSize = 12.5f,
                lineHeight = 20f,
                color = KY_DIM2,
            )
            Spacer(modifier = Modifier.height(20.dp))
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .glassMaterial(RoundedCornerShape(999.dp), control = true)
                    .pressSpring(scale = 0.96f, haptic = true) { onBack() }
                    .padding(horizontal = 18.dp, vertical = 9.dp),
            ) {
                Text_(text = "去问卦", fontSize = 13f, lineHeight = 20f, color = KY_INK)
            }
        }
    }
}
