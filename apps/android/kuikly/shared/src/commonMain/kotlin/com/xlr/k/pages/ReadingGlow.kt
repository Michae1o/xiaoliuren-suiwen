package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.LinearEasing
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.coil3.rememberAsyncImagePainter
import com.tencent.kuikly.compose.foundation.Image
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.layout.ContentScale
import kotlin.random.Random

/** 每次模型解卦建立一份。换词可以点亮，但不能熄灭或再次触发入场。 */
internal class ReadingGlow(initialRoll: Float = Random.nextFloat()) {
    var golden by mutableStateOf(initialRoll < 0.15f)
        private set
    var entered = false
        private set

    fun nextPhrase(roll: Float = Random.nextFloat()): Boolean {
        if (golden || roll >= 0.06f) return false
        golden = true
        return true
    }

    fun beginEntrance(): Boolean {
        if (!golden || entered) return false
        entered = true
        return true
    }
}

internal fun goldMistAlpha(t: Float): Float = when {
    t < 0.14f -> t / 0.14f * 0.34f
    t < 0.55f -> 0.34f - (t - 0.14f) / 0.41f * 0.12f
    else -> 0.22f
}

/** 金雾位于候语和流式正文共用的底层，离屏重建时直接保留稳定亮度。 */
@Composable
internal fun ReadingMist(glow: ReadingGlow, visible: Boolean, modifier: Modifier, onLight: () -> Unit) {
    val moving = visible && UiMotion.active && !UiMotion.reduced
    val mist = remember(glow) { Animatable(if (glow.entered || !moving) 1f else 0f) }
    LaunchedEffect(glow, moving) {
        if (glow.beginEntrance() && moving) {
            onLight()
            mist.animateTo(1f, tween(950, easing = LinearEasing))
        } else {
            mist.snapTo(1f)
        }
    }
    // Kuikly 要在组合期间订阅动画进度，单在 graphicsLayer 回调中读取可能漏帧。
    val t = if (moving) mist.value else 1f
    Image(
        painter = rememberAsyncImagePainter("assets://common/fog/xlr-gold-mist.png"),
        contentDescription = null,
        contentScale = ContentScale.FillBounds,
        modifier = modifier.graphicsLayer {
            alpha = goldMistAlpha(t)
            scaleX = 0.92f + t * 0.14f
            scaleY = 0.92f + t * 0.14f
            translationX = (-4f + t * 10f) * density
        },
    )
}
