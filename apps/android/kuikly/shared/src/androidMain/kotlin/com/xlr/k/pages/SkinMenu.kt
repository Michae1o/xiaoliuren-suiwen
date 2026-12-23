package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.FastOutSlowInEasing
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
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
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.unit.dp
import kotlinx.coroutines.delay

/* 皮肤菜单浮层（旧实现：外壳 `.skinmenu`，贴在皮肤按钮下方 8px、right 0、min-width 210px、
   面=--surface、边=--line2、当前项=--accent-bg2 + 强调色）

   而不是进入设置的外观页面」⇒ 顶栏那颗按钮现在只开这个浮层；设置里的「外观」还在，但不抢这个按钮。

   早期版本结构：
     .skinmenu .sh   「主题」小标题（10px / letterspacing .2em / dim2）
     .skinmenu button  [色块 12px] 名字（flex 1） [副标题 10px dim2]
     button[aria-current=true]  底 accent-bg2、字 accent */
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
            delay(180)
            mounted = false
        }
    }
    if (!mounted) return

    val a by animateFloatAsState(if (shown) 1f else 0f, tween(180, easing = FastOutSlowInEasing))
    val dy by animateFloatAsState(if (shown) 0f else -7f, tween(200, easing = KY_EASE_OUT))
    val sc by animateFloatAsState(if (shown) 1f else 0.94f, tween(200, easing = KY_EASE_OUT))
    val aNow = a
    val dyNow = dy
    val scNow = sc

    Box(modifier = Modifier.fillMaxSize()) {
        /* 只接收外部点击，不压暗页面，方便直接比较换肤效果。 */
        Box(
            modifier = Modifier
                .fillMaxSize()
                .tapSwallow { Session.skinMenuOpen = false }
        )
        /* 浮层本体：贴顶栏下沿、靠右 16dp、212dp 宽 */
        val menuShape = RoundedCornerShape(16.dp)
        Column(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(top = 94.dp, end = 16.dp)
                .width(212.dp)
                .graphicsLayer {
                    alpha = aNow
                    translationY = dyNow * density
                    scaleX = scNow
                    scaleY = scNow
                }
                .clip(menuShape)
                .glassMaterial(menuShape, popup = true)
                .padding(6.dp)
        ) {
            Text_(
                text = "主题",
                fontSize = 10f,
                lineHeight = 17f,
                color = KY_DIM2,
                modifier = Modifier.padding(start = 10.dp, top = 8.dp, bottom = 6.dp),
            )
            SKINS.forEach { d ->
                val on = d.key == Skin.cur
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (on) KY_ACCENT_BG2 else com.tencent.kuikly.compose.ui.graphics.Color(0f, 0f, 0f, 0f))
                        .pressSpring(scale = 0.97f, haptic = true) {
                            Skin.apply(d.key)
                            Session.skinMenuOpen = false
                        }
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    /* 小样：迷你卡（底 / 卡 / 主色三件），不是一颗死方块 */
                    SkinSwatch(d)
                    Spacer(modifier = Modifier.width(10.dp))
                    Text_(
                        text = d.name,
                        fontSize = 13f,
                        lineHeight = 20f,
                        weight = if (on) 600 else 400,
                        color = if (on) KY_ACCENT else KY_INK,
                        modifier = Modifier.weight(1f),
                    )
                    Text_(text = d.tag, fontSize = 10f, lineHeight = 17f, color = KY_DIM2)
                }
            }
            Spacer(modifier = Modifier.height(4.dp))
        }
    }
}
