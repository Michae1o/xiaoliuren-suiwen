package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.Image
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.BoxWithConstraints
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.offset
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.shape.CircleShape
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.drawBehind
import com.tencent.kuikly.compose.ui.graphics.Brush
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.layout.onGloballyPositioned
import com.tencent.kuikly.compose.ui.platform.LocalDensity
import com.tencent.kuikly.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/* 开屏（手机版）。抄 apps/mobile-web/src/data/splashCore.js 的**手机那一支**

     display:none !important（legacy.css L3336-3337）。现在开屏＝竖轴 + 标题 + 副题 + 分隔线 +
     箴言 + 三条提示 + 一枚 58dp 液态玻璃圆按钮 + 「点击进入」。

   三层时间轴（早期版本逐段照抄，全部是**非线性**曲线）：
     ① 入场：按钮 slUp（0.7s / 延迟 .5s，opacity 0→1 + 上移 8px），之后 slBreath（4.2s 一循环，±3px）
     ② 飞行 720ms，5 段关键帧，**每段一条自己的 cubic-bezier**（WAAPI 里 easing 属于「该帧起始的那一段」）：
        0→.13  ease-out            translate(0,0)      → translate(0,3)      scale(1,1)  → (1.07,.93)
        .13→.42 cubic(.1,.9,.2,1)  → translate(dx*.08,-rise) scale(.97,1.04)
        .42→.83 cubic(.45,0,.88,.52) → translate(dx,floorY)  scale(.95,1.09)
        .83→.92 cubic(.35,0,.9,.45)  → translate(dx,floorY)  scale(1.18,.82)   ← 撞底压扁
        .92→1   cubic(.2,.8,.3,1)    → translate(dx,floorY-bounce) scale(1,1)  ← 反弹
     ③ 形变 620ms（早期版本 d2=620，不是 430）：
        width/height  cubic(.2,.75,.25,1)
        border-radius cubic(.4,.05,.2,1)
        transform     cubic(.2,.72,.24,1)
        同时 .26s 内把「主题色实心」褪成**和输入卡同一套玻璃面**

   早期版本的「小球从大球里剥离、飞去当提交键」这一段（seed，860→1340ms）这版还没做。 */

private const val MS_MOTION = 720f
private const val MS_MORPH = 620f      /* 早期版本 var d2 = 620（不是 430） */
private const val MS_SEED = 480f       /* 剥离小球横滑：860 → 1340 */
private const val T_END = 1620f        /* 开屏层撤掉的时刻 */

/** 按钮在根坐标里的基准位置（px） */
private class Base(val x: Float, val y: Float, val w: Float)

/** 一个关键帧：进度 / 横向位移比例（乘 dx）/ 纵向位移（px，绝对值）/ 两个缩放 */
private class Kf(val at: Float, val fx: Float, val ty: Float, val sx: Float, val sy: Float)

/** 各段缓动（对应早期版本关键帧上的 easing；第 0 段是 CSS 的 ease-out） */
private val SEG = listOf(
    floatArrayOf(0f, 0f, 0.58f, 1f),      /* ease-out */
    floatArrayOf(0.1f, 0.9f, 0.2f, 1f),
    floatArrayOf(0.45f, 0f, 0.88f, 0.52f),
    floatArrayOf(0.35f, 0f, 0.9f, 0.45f),
    floatArrayOf(0.2f, 0.8f, 0.3f, 1f),
)

/** CSS cubic-bezier：先解 x(u)=t，再取 y(u) */
private fun bezier(b: FloatArray, t: Float): Float {
    val x1 = b[0]
    val y1 = b[1]
    val x2 = b[2]
    val y2 = b[3]
    val tt = t.coerceIn(0f, 1f)
    var u = tt
    for (i in 0 until 7) {
        val x = 3f * (1 - u) * (1 - u) * u * x1 + 3f * (1 - u) * u * u * x2 + u * u * u
        val d = 3f * (1 - u) * (1 - u) * x1 + 6f * (1 - u) * u * (x2 - x1) + 3f * u * u * (1 - x2)
        if (kotlin.math.abs(d) < 1e-5f) break
        u = (u - (x - tt) / d).coerceIn(0f, 1f)
    }
    return 3f * (1 - u) * (1 - u) * u * y1 + 3f * (1 - u) * u * u * y2 + u * u * u
}

@Composable
internal fun SplashOverlay() {
    if (!Session.splashOn) return
    BoxWithConstraints(Modifier.fillMaxSize()) {
        SplashContent(constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
    }
}

@Composable
private fun SplashContent(screenW: Float, screenH: Float) {
    val dens = LocalDensity.current
    val scope = rememberCoroutineScope()
    val den = dens.density

    var t by remember { mutableStateOf(-1f) }        /* <0 = 还没点 */
    var base by remember { mutableStateOf<Base?>(null) }

    fun startEnter() {
        if (t >= 0f) return
        t = 0f
        scope.launch {
            playUiTimeline(T_END) { elapsed ->
                t = elapsed
                if (elapsed >= 920f) Session.cardReveal = true
                if (elapsed >= 990f) Session.chromeReveal = true
                if (elapsed >= 1346f) Session.cardShellOn = true
            }
            Session.splashOn = false
        }
    }

    val reduced = UiMotion.reduced
    val orbitA = remember { Animatable(if (reduced) 1f else 0f) }
    val brandA = remember { Animatable(if (reduced) 1f else 0f) }
    val brandY = remember { Animatable(if (reduced) 0f else 6f * den) }
    val mottoA = remember { Animatable(if (reduced) 1f else 0f) }
    val mottoY = remember { Animatable(if (reduced) 0f else 4f * den) }
    val enterA = remember { Animatable(if (reduced) 1f else 0f) }
    val enterY = remember { Animatable(if (reduced) 0f else 8f * den) }
    val breath = remember { Animatable(0f) }
    val waiting = t < 0f
    LaunchedEffect(reduced, waiting, UiMotion.active) {
        if (!waiting || reduced || !UiMotion.active) {
            orbitA.snapTo(1f)
            brandA.snapTo(1f)
            brandY.snapTo(0f)
            mottoA.snapTo(1f)
            mottoY.snapTo(0f)
            enterA.snapTo(1f)
            enterY.snapTo(0f)
            breath.snapTo(0f)
            return@LaunchedEffect
        }
        if (enterA.value < 1f) {
            launch { orbitA.animateTo(1f, tween(480, easing = KY_EASE_OUT)) }
            launch {
                delay(100)
                launch { brandA.animateTo(1f, tween(520, easing = KY_EASE_OUT)) }
                brandY.animateTo(0f, tween(520, easing = KY_EASE_OUT))
            }
            launch {
                delay(240)
                launch { mottoA.animateTo(1f, tween(480, easing = KY_EASE_OUT)) }
                mottoY.animateTo(0f, tween(480, easing = KY_EASE_OUT))
            }
            delay(420)
            launch { enterA.animateTo(1f, tween(640, easing = KY_EASE_OUT)) }
            enterY.animateTo(0f, tween(640, easing = KY_EASE_OUT))
        }
        delay(340)
        while (true) {
            breath.animateTo(-3f * den, tween(2100, easing = KY_EASE_OUT))
            breath.animateTo(0f, tween(2100, easing = KY_EASE_IN))
        }
    }

    val tapped = t >= 0f
    val enterOpacity = enterA.value
    val enterShift = enterY.value + breath.value
    val breathNorm = (-breath.value / (3f * den).coerceAtLeast(1f)).coerceIn(0f, 1f)
    val pm = if (!tapped) 0f else (t / MS_MOTION).coerceIn(0f, 1f)
    val mm = if (!tapped) 0f else ((t - MS_MOTION) / MS_MORPH).coerceIn(0f, 1f)

    val availableHeight = screenH / den
    val shortScreen = availableHeight < 700f
    // 大疏小密构图：上部留白承托品牌区，底部留白将 58dp 阵眼圆钮稳锁在屏高 58%~65% 安全抛物线带内
    val headRoom = if (shortScreen) {
        (availableHeight * 0.10f).coerceAtLeast(36f)
    } else {
        (availableHeight * 0.145f).coerceIn(84f, 136f)
    }
    val bottomRoom = if (shortScreen) {
        (availableHeight * 0.24f).coerceAtLeast(144f)
    } else {
        (availableHeight * 0.285f).coerceIn(188f, 256f)
    }
    // 阵眼圆钮视觉中心 Y：bottomRoom + 提示字高度(38dp) + 圆钮半径(29dp)
    val orbitCenterY = screenH - (bottomRoom + 67f) * den
    val rise = minOf(104f * den, screenH * 0.12f)
    val bounce = rise * 0.46f
    val card = Session.cardRect
    val b = base
    val bw = b?.w ?: (58f * den)
    val bx = b?.x ?: 0f
    val by = b?.y ?: 0f
    val cardW = card?.get(2) ?: bw
    val cardH = card?.get(3) ?: bw
    val cardX = card?.get(0) ?: bx
    val cardY = card?.get(1) ?: by
    val dx = (cardX + cardW / 2f) - (bx + bw / 2f)
    val floorY = screenH - bw - by

    /* ---- ① 飞行段：五段关键帧，各用各的贝塞尔 ---- */
    var mx = 0f
    var my = 0f
    var msx = 1f
    var msy = 1f
    if (tapped) {
        val kfs = listOf(
            Kf(0.00f, 0f, 0f, 1f, 1f),
            Kf(0.13f, 0f, 3f * den, 1.07f, 0.93f),
            Kf(0.42f, 0.08f, -rise, 0.97f, 1.04f),
            Kf(0.83f, 1f, floorY, 0.95f, 1.09f),
            Kf(0.92f, 1f, floorY, 1.18f, 0.82f),
            Kf(1.00f, 1f, floorY - bounce, 1f, 1f),
        )
        var i = 0
        while (i < kfs.size - 2 && pm > kfs[i + 1].at) i++
        val a = kfs[i]
        val c = kfs[i + 1]
        val span = (c.at - a.at).coerceAtLeast(0.0001f)
        val k = bezier(SEG[i.coerceAtMost(SEG.size - 1)], (pm - a.at) / span)
        mx = (a.fx + (c.fx - a.fx) * k) * dx
        my = a.ty + (c.ty - a.ty) * k
        msx = a.sx + (c.sx - a.sx) * k
        msy = a.sy + (c.sy - a.sy) * k
    }

    /* ---- ② 形变段：宽高 / 位移 / 圆角 各走各的曲线（早期版本三条 transition 分开写） ---- */
    val eW = bezier(floatArrayOf(0.2f, 0.75f, 0.25f, 1f), mm)
    val eT = bezier(floatArrayOf(0.2f, 0.72f, 0.24f, 1f), mm)
    val eR = bezier(floatArrayOf(0.4f, 0.05f, 0.2f, 1f), mm)
    val wPx = bw + (cardW - bw) * eW
    val hPx = bw + (cardH - bw) * eW
    val rPx = (bw / 2f) + (24f * den - bw / 2f) * eR
    val leftPx = (bx + mx) + (cardX - (bx + mx)) * eT
    val topPx = (by + my) + (cardY - (by + my)) * eT
    /* 主题色 → 卡的玻璃面：0.26s，不能延后（早期版本注释提过，延后就是一块实心黑框）。
       用 ease-out（别用 ease-in）：先快速褪淡，别让它在飞行末尾还读成一块黑 */
    val glassMix = if (!tapped) 0f else bezier(floatArrayOf(0.2f, 0.85f, 0.25f, 1f), (t - MS_MOTION).coerceAtLeast(0f) / 260f)

    val textA = if (!tapped) 1f else (1f - (t - 150f).coerceAtLeast(0f) / 260f).coerceIn(0f, 1f)
    /* 720ms 起开屏层自己的底色渐隐（旧 #xlrSplash{transition:background .42s ease}）。
       早期版本是 .42s，这里放长到 560ms 并用 ease-out——`.42s ease` 在中段掉得很快，观感像"啪"一下没了 */
    val layerA = if (!tapped) 1f else
        (1f - bezier(floatArrayOf(0.2f, 0.75f, 0.25f, 1f), (t - MS_MOTION).coerceAtLeast(0f) / 560f)).coerceIn(0f, 1f)
    val arrowA = if (!tapped) 1f else (1f - t / 220f).coerceIn(0f, 1f)
    val haloExitE = if (!tapped) 0f else bezier(floatArrayOf(0.22f, 1f, 0.36f, 1f), (t / 220f).coerceIn(0f, 1f))

    val bg = Skin.def.bg

    Box(modifier = Modifier.fillMaxSize()
        /* ★ 开屏整层吃掉点击，防止穿透到下层输入框弹出键盘；子控件圆钮先命中、照旧可用。 */
        .tapSwallow { }
    ) {
        /* 只是「底色」这一层跟着 layerA 渐隐；飞的那块和文字各自管自己的透明度 */
        Box(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer { alpha = layerA }
                .background(bg)
                .drawBehind {
                    /* 以阵眼星图中心铺一层极淡氛围微光，打破纯色平板感 */
                    val glowAlpha = (if (Skin.dark) 0.11f else 0.065f) * orbitA.value
                    if (glowAlpha > 0.002f) {
                        softGlow(
                            size.width * 0.5f,
                            orbitCenterY,
                            size.width * 0.72f,
                            KY_ACCENT,
                            glowAlpha,
                            24,
                        )
                    }
                }
        )
        /* 背景星点：固定种子、静态，只作气氛；跟着底色一起淡出 */
        StarField(
            alphaProvider = { layerA * orbitA.value * 0.85f },
            dot = if (Skin.dark) Color(1f, 1f, 1f) else Skin.def.ink,
            accent = Skin.def.accent,
        )

        /* 开屏的「画」：二十八宿破框放大居中锚定在阵眼圆钮视觉重心；
           只在没点之前挂载 —— 点下去整层卸载，避免飞行动画掉帧 */
        if (!tapped) {
            SplashOrbit(screenW, screenH, orbitCenterY, orbitA.value)
            /* 上部文字区背后的极柔底色羽化，确保星宿转过上沿时标题依然锐利 */
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height((availableHeight * 0.44f).dp)
                    .background(
                        Brush.verticalGradient(
                            0f to bg.copy(alpha = 0.86f),
                            0.65f to bg.copy(alpha = 0.42f),
                            1f to bg.copy(alpha = 0f),
                        )
                    )
            )
        }
        Column(
            modifier = Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(modifier = Modifier.height(headRoom.dp))
            /* 上部品牌区：渐隐天轴线 + 星点 + 光学居中标题 + 克制副题 */
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.graphicsLayer {
                    alpha = brandA.value * textA
                    translationY = brandY.value
                },
            ) {
                Box(
                    modifier = Modifier
                        .width(1.dp)
                        .height(26.dp)
                        .background(
                            Brush.verticalGradient(
                                0f to Color.Transparent,
                                1f to KY_ACCENT_LINE,
                            )
                        )
                )
                Box(
                    modifier = Modifier
                        .padding(top = 1.dp)
                        .size(3.5.dp)
                        .background(KY_ACCENT, CircleShape)
                )
                Text_(
                    text = "道家小六壬",
                    fontSize = 36f,
                    lineHeight = 48f,
                    letterSpacing = 10.5f,
                    serif = true,
                    color = KY_INK,
                    /* 末字自带一个字距留白，左补半个字距实现光学居中 */
                    modifier = Modifier.padding(start = 5.25.dp, top = 18.dp),
                )
                Text_(
                    text = "基于邵一尘老师 · 道家小六壬所作",
                    fontSize = 11.5f,
                    lineHeight = 19f,
                    letterSpacing = 1.2f,
                    serif = true,
                    color = KY_DIM2,
                    modifier = Modifier.padding(top = 10.dp).graphicsLayer { alpha = 0.82f },
                )
            }
            /* 短渐隐分隔线 + 品牌收束箴言（方案 A：三条操作说明移出开屏） */
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.graphicsLayer {
                    alpha = mottoA.value * textA
                    translationY = mottoY.value
                },
            ) {
                Box(
                    modifier = Modifier
                        .padding(top = 20.dp)
                        .width(34.dp)
                        .height(1.dp)
                        .background(
                            Brush.horizontalGradient(
                                0f to Color.Transparent,
                                0.5f to KY_ACCENT_LINE,
                                1f to Color.Transparent,
                            )
                        )
                )
                Text_(
                    text = "无事不卦 · 心动即卦 · 一事不二卦",
                    fontSize = 14.5f,
                    lineHeight = 24f,
                    letterSpacing = 2.4f,
                    serif = true,
                    color = KY_INK,
                    modifier = Modifier.padding(start = 1.2.dp, top = 16.dp),
                )
            }

            Spacer(modifier = Modifier.weight(1f))

            /* 阵眼交互区：78dp 容器居中承载外围同心呼吸星轨环 + 58dp 液态玻璃玄珠圆钮 */
            Box(modifier = Modifier.size(78.dp), contentAlignment = Alignment.Center) {
                /* 外围星轨环与极淡聚光：待机时随圆钮轻呼吸，点击瞬间 220ms 向外扩散淡出 */
                if (!tapped || t <= 220f) {
                    val haloAlpha = if (!tapped) {
                        enterOpacity * (0.65f + 0.35f * breathNorm)
                    } else {
                        (1f - haloExitE).coerceIn(0f, 1f)
                    }
                    val haloScale = if (!tapped) {
                        (0.92f + 0.08f * enterOpacity) * (1f + 0.045f * breathNorm)
                    } else {
                        1f + 0.40f * haloExitE
                    }
                    val haloShiftY = if (!tapped) enterShift else 0f
                    Box(
                        modifier = Modifier
                            .size(78.dp)
                            .graphicsLayer {
                                alpha = haloAlpha
                                translationY = haloShiftY
                                scaleX = haloScale
                                scaleY = haloScale
                            }
                            .drawBehind {
                                softGlow(
                                    size.width / 2f,
                                    size.height / 2f,
                                    size.width * 0.62f,
                                    KY_ACCENT,
                                    if (Skin.dark) 0.16f else 0.10f,
                                    12,
                                )
                            }
                            .border(
                                0.85.dp,
                                KY_ACCENT.copy(alpha = if (Skin.dark) 0.26f else 0.22f),
                                CircleShape,
                            )
                    )
                }

                if (t <= MS_MOTION) {
                    Box(
                        modifier = Modifier
                            .size(58.dp)
                            .graphicsLayer {
                                alpha = enterOpacity
                                translationY = enterShift + my
                                translationX = mx
                                scaleX = msx
                                scaleY = msy
                            }
                            .onGloballyPositioned {
                                if (!tapped) {
                                    val p = it.localToRoot(com.tencent.kuikly.compose.ui.geometry.Offset.Zero)
                                    base = Base(p.x, p.y, it.size.width.toFloat())
                                }
                            }
                            .tapNoIndication { startEnter() },
                        contentAlignment = Alignment.Center,
                    ) {
                        /* 面：通透液态玻璃 → 点下去瞬切主题色，形变时再褪回玻璃 */
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .drawBehind {
                                    if (!tapped && !Skin.dark) {
                                        /* 浅底垫一层极淡暗晕，让玻璃边缘立得住 */
                                        softGlow(size.width / 2f, size.height * 0.56f, size.width * 0.72f, Color(0f, 0f, 0f), 0.10f, 10)
                                    }
                                }
                                .background(
                                    if (tapped) KY_ACCENT else veil(0f),
                                    CircleShape,
                                )
                        )
                        if (!tapped) {
                            Box(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .background(
                                        Brush.linearGradient(
                                            listOf(veil(0.58f), veil(0.22f))
                                        ),
                                        CircleShape,
                                    )
                            )
                            /* 顶部柔和反光高光层 */
                            Box(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .background(
                                        Brush.verticalGradient(
                                            0f to Color(1f, 1f, 1f, if (Skin.dark) 0.18f else 0.65f),
                                            0.42f to Color.Transparent,
                                        ),
                                        CircleShape,
                                    )
                            )
                        }
                        /* 去掉双层硬实线，保留单层精致外描边 */
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .border(
                                    Skin.borderW,
                                    if (Skin.dark) Color(1f, 1f, 1f, 0.28f) else Color(1f, 1f, 1f, 0.85f),
                                    CircleShape,
                                )
                        )
                        if (arrowA > 0f) {
                            Box(modifier = Modifier.graphicsLayer { alpha = arrowA }) {
                                ArrowGlyph(if (tapped) Skin.def.onAccent else KY_INK)
                            }
                        }
                    }
                }
            }

            /* 去掉生硬左右 40dp 实线，改为极克制宽字距纯字提示 */
            Box(
                modifier = Modifier
                    .padding(top = 10.dp)
                    .height(18.dp)
                    .graphicsLayer {
                        alpha = if (tapped) 0f else enterOpacity * textA
                        translationY = enterY.value
                    },
                contentAlignment = Alignment.Center,
            ) {
                Text_(
                    text = "点击进入",
                    fontSize = 11.5f,
                    lineHeight = 18f,
                    letterSpacing = 4.2f,
                    serif = true,
                    color = KY_DIM2,
                    modifier = Modifier.padding(start = 4.2.dp),
                )
            }

            Spacer(modifier = Modifier.height(bottomRoom.dp))
        }

        /* 形变段：同一块东西从天上长到输入卡的位置。底层主题色按 glassMix 褪掉，
           上面盖一层和输入卡同样的玻璃面（白 .22→.14 + 白边 .55），落地那刻正好接上真卡 */
        if (tapped && t > MS_MOTION && t < 1526f) {
            val blockA = (1f - (t - 1346f).coerceAtLeast(0f) / 180f).coerceIn(0f, 1f)
            Box(
                modifier = Modifier
                    .offset(x = with(dens) { leftPx.toDp() }, y = with(dens) { topPx.toDp() })
                    .size(width = with(dens) { wPx.toDp() }, height = with(dens) { hPx.toDp() })
                    .graphicsLayer { alpha = blockA }
                    .background(
                        KY_ACCENT.copy(alpha = (1f - glassMix).coerceIn(0f, 1f)),
                        RoundedCornerShape(with(dens) { rPx.toDp() }),
                    )
            ) {
                /* 这一层必须和输入卡长得一模一样（面 .22→.14 + 白边 .55 + 同一份柔光），
                   否则 1346ms 那一下「球隐去、卡显现」就会闪：位置尺寸相同但明暗不同 */
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .drawBehind {
                            softGlow(size.width * 0.12f, -size.height * 0.08f, size.width * 1.1f, KY_GLOW, 0.52f, 32)
                        }
                        .background(
                            Brush.linearGradient(
                                listOf(
                                    Color(1f, 1f, 1f, 0.22f * glassMix),
                                    Color(1f, 1f, 1f, 0.14f * glassMix),
                                )
                            ),
                            RoundedCornerShape(with(dens) { rPx.toDp() }),
                        )
                        .border(Skin.borderW, KY_CARD_LINE, RoundedCornerShape(with(dens) { rPx.toDp() }))
                )
            }
        }
        /* 剥离出来的小球（早期版本 seed，860ms 起）：从卡底边中点向右滑到提交键的位置，
           位移用「极慢起手」的 cubic-bezier(.62,.02,.28,1)，**透明度另走一条 ease-out**
           （早先提过：透明度若也走那条曲线，方框成形时小球还是全透明的，等于没淡入）。 */
        if (tapped && t >= 860f && t <= 1600f) {
            /* 与 YiParts.GoButton 真正的玻璃圆尺寸（36dp）完全一致；Session.sendRect 是外层 48dp 热区，
               按中心对齐换算左上角，保证落地时与真正提交按钮 1:1 完美重合。 */
            val seedW = 36f * den
            val p = ((t - 860f) / MS_SEED).coerceIn(0f, 1f)
            val eS = bezier(floatArrayOf(0.62f, 0.02f, 0.28f, 1f), p)
            val sTarget = Session.sendRect
            val txT = if (sTarget != null && sTarget.size >= 4) {
                sTarget[0] + (sTarget[2] - seedW) / 2f
            } else {
                cardX + cardW - seedW - 22f * den
            }
            val tyT = if (sTarget != null && sTarget.size >= 4) {
                sTarget[1] + (sTarget[3] - seedW) / 2f
            } else {
                cardY + cardH - seedW - 19f * den
            }
            val sx0 = cardX + cardW / 2f - seedW / 2f
            val sy0 = tyT
            val sLeft = sx0 + (txT - sx0) * eS
            val sTop = sy0 + (tyT - sy0) * eS
            val op0 = 1f
            var sOp = when {
                p < 0.18f -> op0 * 0.5f * (p / 0.18f)
                p < 0.55f -> op0 * 0.5f + op0 * 0.5f * ((p - 0.18f) / 0.37f)
                else -> op0
            }
            if (t > 1420f) sOp *= (1f - (t - 1420f) / 180f).coerceIn(0f, 1f)
            Box(
                modifier = Modifier
                    .offset(x = with(dens) { sLeft.toDp() }, y = with(dens) { sTop.toDp() })
                    .size(with(dens) { seedW.toDp() })
                    .graphicsLayer { alpha = sOp }
                    .drawBehind {
                        /* 浅底上白球边界会糊掉：底下垫一圈很淡的暗晕，边才立得住（早期版本靠投影） */
                        softGlow(size.width / 2f, size.height / 2f, size.width * 0.82f, Color(0f, 0f, 0f), 0.14f, 10)
                    }
                    .background(
                        Brush.linearGradient(listOf(veil(0.92f), veil(0.68f))),
                        CircleShape,
                    )
                    .border(Skin.borderW, KY_CARD_LINE, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                ArrowGlyph(KY_INK.copy(alpha = 0.72f))
            }
        }
    }
}

/* ---------------- 开屏水墨 + 金线 ----------------

   参考图：顶部一团「水墨晕染圆」（边缘像毛笔在宣纸上洇开），上面压几根香槟金细线和节点，
   正中一条竖线落下来接标题。Kuikly 没有径向渐变、也没有模糊，所以墨团只能用「很多根细弧线 + 很多颗点」
   叠出洇开的层次：
     · 160 道同心细弧（1px 描边），透明度按到圆心的距离做钟形分布 ⇒ 一圈厚薄不均的墨环
     · 900 颗点洒在这条环带上（半径 0.55R~1.12R），越靠外越淡 ⇒ 边缘的毛糙、洇散
     · 200 根短的径向笔触 ⇒ 毛笔扫过的丝
   全部用固定种子的伪随机：每次重绘一模一样，不会闪。
   金线：一根竖线穿过圆、三颗节点（圆/菱形）、下面一道浅弧 —— 就是参考图里那种「罗盘/星图」的味道。 */
@Composable
private fun SplashArt(alphaProvider: () -> Float) {
    val dens = LocalDensity.current.density
    val swPx = (if (Platform.screenW > 0) Platform.screenW else 1080).toFloat()
    val shPx = (if (Platform.screenH > 0) Platform.screenH else 2400).toFloat()
    /* 开屏的「画」= 为每套皮肤各画的一张星图（out-ref\星图各态，1254×1254 方形、透明底）。
       按 Skin.cur 取 splash-stars-<key>.png。★九张图原来的内容占画布 83%~93% 不等（卡通最满、豆沙最空），
       直接同尺寸摆出来大小会差一截 ⇒ 打包时已统一归一化：内容最长边 = 1130/1254、内容底边落在 1206/1254。
       这里按「画布宽 = 0.74 屏宽、内容底边压到 0.90 屏高」摆，九套视觉大小/落点一致。 */
    val artW = swPx * 0.74f
    val artH = artW
    val leftPx = (swPx - artW) / 2f
    val topPx = shPx * 0.90f - artW * (1206f / 1254f)
    Box(
        modifier = Modifier
            .fillMaxSize()
            /* alpha 在 layer 里读：淡出只更新这一层的属性，不重新走绘制 */
            .graphicsLayer { alpha = alphaProvider() * 0.9f },
    ) {
        Image(
            painter = com.tencent.kuikly.compose.coil3.rememberAsyncImagePainter("assets://splash-stars-${Skin.cur}.png"),
            contentDescription = null,
            modifier = Modifier
                .offset(x = (leftPx / dens).dp, y = (topPx / dens).dp)
                .size((artW / dens).dp, (artH / dens).dp),
        )
    }
}

/* 开屏背景的星点：固定种子的伪随机（每次重绘一模一样，不会闪），150 颗，
   白为主、约两成香槟金；透明度压得很低，只铺气氛，不跟文字抢。
   跟着底色一起淡出（alphaProvider 传 layerA）。 */
@Composable
private fun StarField(alphaProvider: () -> Float, dot: Color, accent: Color) {
    Canvas(modifier = Modifier.fillMaxSize().graphicsLayer { alpha = alphaProvider() }) {
        var s = 0x5EED20261031L
        repeat(150) {
            s = s * 6364136223846793005L + 1442695040888963407L
            val x = ((s ushr 40) and 0x3FFF).toFloat() / 16383f * size.width
            s = s * 6364136223846793005L + 1442695040888963407L
            val y = ((s ushr 40) and 0x3FFF).toFloat() / 16383f * size.height
            s = s * 6364136223846793005L + 1442695040888963407L
            val t = ((s ushr 40) and 0x3FFF).toFloat() / 16383f
            val radius = 0.5f + t * 1.2f
            val alpha = 0.07f + t * 0.28f
            if (t > 0.82f) {
                drawCircle(accent.copy(alpha = alpha), radius, Offset(x, y))
            } else {
                drawCircle(dot.copy(alpha = alpha * 0.75f), radius, Offset(x, y))
            }
        }
    }
}
