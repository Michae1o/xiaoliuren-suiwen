package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.FastOutSlowInEasing
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.spring
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.Arrangement
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.Brush
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.StrokeCap
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.unit.dp
import kotlinx.coroutines.delay

/* 皮肤菜单浮层：2×4 东方意象微缩色卡画廊（每张卡直接呈现对应皮肤的真实底色与雾光层次） */
@Composable
internal fun SkinMenuOverlay() {
    val open = Session.skinMenuOpen
    var mounted by remember { mutableStateOf(open) }
    var shown by remember { mutableStateOf(false) }

    LaunchedEffect(open) {
        if (open) {
            mounted = true
            delay(16)
            shown = true
        } else if (mounted) {
            shown = false
            delay(190)
            mounted = false
        }
    }
    if (!mounted) return

    val a by animateFloatAsState(if (shown) 1f else 0f, tween(170, easing = FastOutSlowInEasing))
    val dy by animateFloatAsState(
        targetValue = if (shown) 0f else -8f,
        animationSpec = spring(dampingRatio = 0.84f, stiffness = 460f),
    )
    val sc by animateFloatAsState(
        targetValue = if (shown) 1f else 0.93f,
        animationSpec = spring(dampingRatio = 0.84f, stiffness = 460f),
    )
    val aNow = a
    val dyNow = dy
    val scNow = sc

    Box(modifier = Modifier.fillMaxSize()) {
        /* 仅吃外部点击以收起浮层，不压暗背景，便于直接对比换肤后的真实观感。 */
        Box(
            modifier = Modifier
                .fillMaxSize()
                .tapSwallow { Session.skinMenuOpen = false }
        )
        val menuShape = RoundedCornerShape(22.dp)
        Column(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(top = 94.dp, end = 16.dp)
                .width(276.dp)
                .graphicsLayer {
                    alpha = aNow
                    translationY = dyNow * density
                    scaleX = scNow
                    scaleY = scNow
                }
                .glassMaterial(menuShape, popup = true)
                .tapSwallow { }
                .padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 12.dp)
        ) {
            Text_(
                text = "主题",
                fontSize = 14f,
                lineHeight = 20f,
                weight = 500,
                serif = true,
                letterSpacing = 1.2f,
                color = KY_INK,
                modifier = Modifier.padding(start = 4.dp, bottom = 10.dp),
            )
            val pairs = SKINS.chunked(2)
            pairs.forEachIndexed { rowIdx, rowSkins ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(9.dp),
                ) {
                    rowSkins.forEach { d ->
                        SkinGalleryCard(
                            d = d,
                            selected = d.key == Skin.cur,
                            modifier = Modifier.weight(1f),
                            onPick = {
                                Skin.apply(d.key)
                                Session.skinMenuOpen = false
                            },
                        )
                    }
                    if (rowSkins.size == 1) {
                        Spacer(modifier = Modifier.weight(1f))
                    }
                }
                if (rowIdx + 1 < pairs.size) {
                    Spacer(modifier = Modifier.height(9.dp))
                }
            }
        }
    }
}

private fun skinCardColors(d: SkinDef): List<Color> = when (d.key) {
    "bw" -> listOf(Color(0xFFFFFFFF), Color(0xFFECECEF), Color(0xFFDCDCE2))
    "hei" -> listOf(Color(0xFF282930), Color(0xFF191A20), Color(0xFF101116))
    "glass" -> listOf(Color(0xFFFCF0F8), Color(0xFFECE6FB), Color(0xFFE0EEFC))
    "xuan" -> listOf(Color(0xFFFEFDF9), Color(0xFFF4EFE3), Color(0xFFE8DFCE))
    "qing" -> listOf(Color(0xFFF2F8F7), Color(0xFFDCEAE7), Color(0xFFC5DBD6))
    "dou" -> listOf(Color(0xFFF9F2EC), Color(0xFFE9D2C8), Color(0xFFD9B7AA))
    "dh" -> listOf(Color(0xFFFCF6EE), Color(0xFFF2E2D2), Color(0xFFE5CBB7))
    "mg" -> listOf(Color(0xFF332015), Color(0xFF4B2F1B), Color(0xFF6B4323))
    else -> listOf(d.surface, d.bg, d.surface2)
}

@Composable
private fun SkinGalleryCard(
    d: SkinDef,
    selected: Boolean,
    modifier: Modifier,
    onPick: () -> Unit,
) {
    val cardShape = RoundedCornerShape(14.dp)
    val gradColors = skinCardColors(d)
    val titleColor = when (d.key) {
        "bw", "hei", "xuan" -> d.ink
        "mg" -> Color(0xFFF2D492)
        else -> d.accent
    }
    val subColor = if (d.dark) d.dim.copy(alpha = 0.82f) else d.dim.copy(alpha = 0.78f)
    val borderColor = when {
        selected -> d.accent.copy(alpha = if (d.dark) 0.92f else 0.78f)
        d.dark -> Color.White.copy(alpha = 0.16f)
        else -> d.line.copy(alpha = 0.72f)
    }
    val borderWidth = if (selected) 1.5.dp else 0.75.dp

    Box(
        modifier = modifier
            .height(66.dp)
            .clip(cardShape)
            .background(Brush.linearGradient(gradColors), cardShape)
            .border(borderWidth, borderColor, cardShape)
            .pressSpring(scale = 0.95f, haptic = true) { onPick() },
    ) {
        Column(
            modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Text_(
                text = d.name,
                fontSize = 15f,
                lineHeight = 20f,
                weight = 600,
                serif = true,
                letterSpacing = 0.6f,
                color = titleColor,
                maxLines = 1,
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text_(
                text = d.tag,
                fontSize = 10f,
                lineHeight = 14f,
                color = subColor,
                maxLines = 1,
            )
        }
        if (selected) {
            Canvas(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 7.dp, end = 8.dp)
                    .size(11.dp)
            ) {
                val stroke = 1.65f * density
                val p1 = Offset(size.width * 0.14f, size.height * 0.54f)
                val p2 = Offset(size.width * 0.42f, size.height * 0.80f)
                val p3 = Offset(size.width * 0.88f, size.height * 0.22f)
                drawLine(titleColor, p1, p2, strokeWidth = stroke, cap = StrokeCap.Round)
                drawLine(titleColor, p2, p3, strokeWidth = stroke, cap = StrokeCap.Round)
            }
        }
    }
}
