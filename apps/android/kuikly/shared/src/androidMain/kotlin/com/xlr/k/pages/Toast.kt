package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.spring
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.unit.dp

/* 全局小提示：导出/导入/复制完浮出来一句话，1.8 秒自己淡走。
   不拦截底层点击（移除全屏 tapNoIndication 遮罩），胶囊底色自适应当前皮肤并带弹性微缩进出。 */
@Composable
internal fun AppToast() {
    val msg = Session.toast
    if (msg.isEmpty()) return
    val a = androidx.compose.runtime.remember { Animatable(0f) }

    val reduced = UiMotion.reduced
    LaunchedEffect(msg, reduced) {
        if (reduced) a.snapTo(1f)
        else a.animateTo(1f, spring(dampingRatio = 0.88f, stiffness = 480f))
        kotlinx.coroutines.delay(1800)
        a.animateTo(0f, tween(220, easing = KY_EASE_IN))
        if (Session.toast == msg) Session.toast = ""
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(start = 28.dp, end = 28.dp, bottom = 96.dp),
        contentAlignment = Alignment.BottomCenter,
    ) {
        val v = a.value
        val sc = if (reduced) 1f else 0.94f + 0.06f * v
        val pill = RoundedCornerShape(999.dp)
        Box(
            modifier = Modifier
                .graphicsLayer {
                    alpha = v.coerceIn(0f, 1f)
                    translationY = if (reduced) 0f else (1f - v) * 12f * density
                    scaleX = sc
                    scaleY = sc
                }
                .clip(pill)
                .glassMaterial(pill, popup = true)
                .padding(horizontal = 17.dp, vertical = 10.dp),
        ) {
            Text_(text = msg, fontSize = 12.5f, lineHeight = 19f, color = KY_INK, align = com.tencent.kuikly.compose.ui.text.style.TextAlign.Center)
        }
    }
}
