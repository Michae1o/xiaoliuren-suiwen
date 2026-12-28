package com.xlr.k.pages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Composable
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.draw.drawBehind
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.Brush
import com.tencent.kuikly.compose.ui.graphics.drawscope.DrawScope
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.ui.graphics.Color

/* 皮肤九套 + 日夜

   真源 = 手机端网页版 `apps/mobile-web/src/styles/legacy.css` L681-816 的
   `html[data-skin="…"]` 变量块，一套一套逐字抄过来；名字与副标题照
   `apps/mobile-web/src/data/skinsCore.js` 的 SKINS 表。

   日夜口径也照旧（`src/data/globals.js` 的 toggleDayNight）：
     · 早期版本**不是**给每套皮肤做一份深色值，而是「切到夜＝切到深色那套皮肤」——
       DARKSKIN = { hei:1, mg:1 }；点亮时回到上一次的浅色皮肤（localStorage `xlr-skin-prevlight`）。
     · 顶栏那颗太阳/月亮按钮就是干这个的（早期版本 #btnDN）。
   ⇒ K 端同样：`toggleDayNight()` 在 {hei, mg} 与「上一次浅色皮肤」之间来回，⛔ 不去改每套皮肤的值。 */

class SkinDef(
    val key: String,
    val name: String,
    val tag: String,
    val dark: Boolean,
    val bg: Color,
    val surface: Color,
    val surface2: Color,
    val ink: Color,
    val dim: Color,
    val dim2: Color,
    val line: Color,
    val line2: Color,
    val accent: Color,
    val onAccent: Color,
    val accentBg: Color,
    val accentBg2: Color,
    val accentLine: Color,
    val jyc: Color,
    val ok: Color,
    val warn: Color,
    val bad: Color,
)

private fun c(hex: Long): Color = Color(0xFF000000L or hex)
private fun rgba(r: Int, g: Int, b: Int, a: Float): Color = Color(r / 255f, g / 255f, b / 255f, a)

/** 八套皮肤（顺序照早期版本菜单：黑白 / 黑夜 / 梦幻 / 宣纸 / 青瓷 / 豆沙 / 敦煌 / 莫高窟）
 *  ★ `bru` 整条下架（桌面端 11-06 已删，两端重新对齐）。
 *    存量用户存的是 `bru` 也不要紧：load()/apply() 都按 SKINS 白名单校验，认不出就回落黑白。 */
internal val SKINS: List<SkinDef> = listOf(
    /* 黑白 —— 只有黑白灰，一个色相都不要（默认皮肤） */
    SkinDef(
        "bw", "黑白", "浅 · 无色相", false,
        bg = c(0xEFEFEF), surface = c(0xFFFFFF), surface2 = c(0xECECEE),
        ink = c(0x0B0B0C), dim = c(0x3F3F46), dim2 = c(0x6A6A72),
        line = rgba(11, 11, 12, 0.13f), line2 = rgba(11, 11, 12, 0.30f),
        accent = c(0x0F1013), onAccent = c(0xFFFEFA),
        accentBg = rgba(15, 16, 19, 0.06f), accentBg2 = rgba(15, 16, 19, 0.12f),
        accentLine = rgba(15, 16, 19, 0.26f),
        jyc = c(0x0B0B0C), ok = c(0x0B0B0C), warn = c(0x5F5F66), bad = c(0x7A7A82),
    ),
    /* 黑夜 —— 黑白那套的深底反相 */
    SkinDef(
        "hei", "黑夜", "深 · 无色相", true,
        bg = c(0x131316), surface = c(0x1C1C21), surface2 = c(0x26262C),
        ink = c(0xEDEDF1), dim = c(0xC2C2CB), dim2 = c(0x9D9DA8),
        line = rgba(237, 237, 241, 0.14f), line2 = rgba(237, 237, 241, 0.28f),
        accent = c(0xE8E8EC), onAccent = c(0x131316),
        accentBg = rgba(232, 232, 236, 0.10f), accentBg2 = rgba(232, 232, 236, 0.20f),
        accentLine = rgba(232, 232, 236, 0.32f),
        jyc = c(0xEDEDF1), ok = c(0xF2F2F5), warn = c(0xA9A9B3), bad = c(0x8B8B95),
    ),
    /* 梦幻：月白底，雾粉 / 薰衣草紫 / 浅蓝。功能状态色不参与背景染色。 */
    SkinDef(
        "glass", "梦幻", "浅 · 流光", false,
        bg = c(0xF7F5FB), surface = rgba(255, 255, 255, 0.60f), surface2 = rgba(255, 255, 255, 0.36f),
        ink = c(0x151A24), dim = c(0x454C5E), dim2 = c(0x6B7385),
        line = rgba(255, 255, 255, 0.66f), line2 = rgba(21, 26, 36, 0.16f),
        accent = c(0x7766AE), onAccent = c(0xFFFEFA),
        accentBg = rgba(119, 102, 174, 0.08f), accentBg2 = rgba(119, 102, 174, 0.14f),
        accentLine = rgba(119, 102, 174, 0.28f),
        jyc = c(0x8B6B0B), ok = c(0x10735A), warn = c(0x8A6A12), bad = c(0xB03A34),
    ),
    /* 宣纸 */
    SkinDef(
        "xuan", "宣纸", "浅 · 朱砂", false,
        bg = c(0xF5F3EE), surface = c(0xFDFBF7), surface2 = c(0xEFECE5),
        ink = c(0x1B1A17), dim = c(0x615D55), dim2 = c(0x74706B),
        line = rgba(27, 26, 23, 0.13f), line2 = rgba(27, 26, 23, 0.26f),
        accent = c(0x9C3B28), onAccent = c(0xFFFEFA),
        accentBg = rgba(156, 59, 40, 0.07f), accentBg2 = rgba(156, 59, 40, 0.14f),
        accentLine = rgba(156, 59, 40, 0.30f),
        jyc = c(0x1A778A), ok = c(0x3D6748), warn = c(0x7D6120), bad = c(0x8F3325),
    ),
    /* 青瓷 */
    SkinDef(
        "qing", "青瓷", "浅 · 靛青", false,
        bg = c(0xEEF2F1), surface = c(0xF8FBFA), surface2 = c(0xE3EAE8),
        ink = c(0x15201E), dim = c(0x4D615E), dim2 = c(0x6B7C79),
        line = rgba(21, 32, 30, 0.13f), line2 = rgba(21, 32, 30, 0.26f),
        accent = c(0x2F6F6B), onAccent = c(0xFFFEFA),
        accentBg = rgba(47, 111, 107, 0.08f), accentBg2 = rgba(47, 111, 107, 0.16f),
        accentLine = rgba(47, 111, 107, 0.32f),
        jyc = c(0xB24B52), ok = c(0x2F6F6B), warn = c(0x8A6D1F), bad = c(0xA8433A),
    ),
    /* 豆沙 */
    SkinDef(
        "dou", "豆沙", "浅 · 陶土", false,
        bg = c(0xF6F1EA), surface = c(0xFFFCF8), surface2 = c(0xECE4D9),
        ink = c(0x2A2320), dim = c(0x6B5C53), dim2 = c(0x84766C),
        line = rgba(42, 35, 32, 0.13f), line2 = rgba(42, 35, 32, 0.26f),
        accent = c(0xA8543C), onAccent = c(0xFFFEFA),
        accentBg = rgba(168, 84, 60, 0.08f), accentBg2 = rgba(168, 84, 60, 0.16f),
        accentLine = rgba(168, 84, 60, 0.32f),
        jyc = c(0x2E778B), ok = c(0x5D6B47), warn = c(0x8A6A24), bad = c(0xA8433A),
    ),
    /* 敦煌：暖粉白壁面，赭红主色，石绿 / 石青呼应（界面转译色）。 */
    SkinDef(
        "dh", "敦煌", "浅 · 壁上丹青", false,
        bg = c(0xF5EEE8), surface = c(0xFCF7F2), surface2 = c(0xEADDD3),
        ink = c(0x342922), dim = c(0x6E5B50), dim2 = c(0x817064),
        line = rgba(58, 42, 28, 0.15f), line2 = rgba(58, 42, 28, 0.30f),
        accent = c(0x914F40), onAccent = c(0xFFFEFA),
        accentBg = rgba(145, 79, 64, 0.07f), accentBg2 = rgba(145, 79, 64, 0.15f),
        accentLine = rgba(145, 79, 64, 0.34f),
        jyc = c(0x3C647B), ok = c(0x467568), warn = c(0x86672E), bad = c(0xA8322B),
    ),
    /* 莫高窟：回到原版提灯入窟（暖褐壁 + 金 + 群青）。
       仅略提次级文字明度，保留最初的配色关系。 */
    SkinDef(
        "mg", "莫高窟", "深 · 提灯入窟", true,
        bg = c(0x2A1A12), surface = c(0x3A2A1E), surface2 = c(0x4A3422),
        ink = c(0xF2E6D0), dim = c(0xC8B496), dim2 = c(0xAF997A),
        line = rgba(242, 230, 208, 0.14f), line2 = rgba(242, 230, 208, 0.28f),
        accent = c(0xE5B751), onAccent = c(0x131316),
        accentBg = rgba(229, 183, 81, 0.10f), accentBg2 = rgba(229, 183, 81, 0.20f),
        accentLine = rgba(229, 183, 81, 0.38f),
        jyc = c(0x87A3E4), ok = c(0x57C3C2), warn = c(0xE5B751), bad = c(0xC0554A),
    ),
)

/** 深色那一侧（早期版本 DARKSKIN = {hei:1, mg:1}） */
private val DARK_SKINS = setOf("hei", "mg")

private const val KEY_SKIN = "K_SKIN"
private const val KEY_PREV_LIGHT = "K_SKIN_PREVLIGHT"
private const val KEY_FOG_LEVEL = "K_FOG_LEVEL"
private const val KEY_FOG_FROZEN = "K_FOG_FROZEN"

/** 宿主在创建 Kuikly 视图前调一次：把皮肤与雾开关从本地读回来。
 *  冷启动会闪一帧黑白。 */
fun preloadSkinForHost() {
    Skin.load()
    // 原生容器先接住当前皮肤，避免等到 Compose 第一次重组才从启动底色跳到页面色。
    val bg = Skin.def.bg
    Platform.setPageBg?.invoke(bg.red, bg.green, bg.blue)
}

private val SKIN_BY_KEY: Map<String, SkinDef> = SKINS.associateBy { it.key }

internal object Skin {
    /** 当前皮肤 key */
    var cur by mutableStateOf("bw")
        private set

    /** 当前皮肤定义（O(1) 缓存，随 cur 同步更新） */
    var def by mutableStateOf(SKINS[0])
        private set

    // 0: pre-generated still, 1: moving PNG, 2: realtime (where supported).
    var fogLevel by mutableStateOf(0)
        private set

    fun updateFogLevel(level: Int) {
        fogLevel = level.coerceIn(0, 2)
        Platform.put?.invoke(KEY_FOG_LEVEL, fogLevel.toString())
    }

    private var pngFrozen by mutableStateOf(false)
    private var realtimeFrozen by mutableStateOf(false)
    val fogFrozen: Boolean get() = isFogFrozen(fogLevel)

    fun isFogFrozen(level: Int): Boolean = when (level) {
        1 -> pngFrozen
        2 -> realtimeFrozen
        else -> false
    }

    fun toggleFogFrozen(level: Int) {
        if (level !in 1..2) return
        val frozen = !isFogFrozen(level)
        if (level == 1) pngFrozen = frozen else realtimeFrozen = frozen
        Platform.put?.invoke("${KEY_FOG_FROZEN}_$level", frozen.toString())
    }

    fun fogPngPhase(skin: String): Float =
        Platform.get?.invoke("K_FOG_PHASE_$skin")?.toFloatOrNull()?.coerceIn(0f, 1f) ?: 0f

    fun saveFogPngPhase(skin: String, phase: Float) {
        Platform.put?.invoke("K_FOG_PHASE_$skin", phase.toString())
    }

    val dark: Boolean get() = def.dark

    /** 从本地读回来（App 启动时调一次） */
    fun load() {
        pngFrozen = Platform.get?.invoke("${KEY_FOG_FROZEN}_1") == "true"
        realtimeFrozen = Platform.get?.invoke("${KEY_FOG_FROZEN}_2") == "true"
        fogLevel = Platform.get?.invoke(KEY_FOG_LEVEL)?.toIntOrNull()?.coerceIn(0, 2) ?: 0
        val k = Platform.get?.invoke(KEY_SKIN)
        val found = if (k != null) SKIN_BY_KEY[k] else null
        if (found != null) {
            cur = found.key
            def = found
        }
        val p = Platform.get?.invoke(KEY_PREV_LIGHT)
        if (p != null && SKIN_BY_KEY.containsKey(p) && !DARK_SKINS.contains(p)) prevLight = p
    }

    private var prevLight by mutableStateOf("xuan")

    /** 换肤：点一下立刻生效，并记住 */
    fun apply(k: String) {
        val found = SKIN_BY_KEY[k] ?: return
        cur = found.key
        def = found
        if (!DARK_SKINS.contains(k)) prevLight = k
        Platform.put?.invoke(KEY_SKIN, k)
        if (!DARK_SKINS.contains(k)) Platform.put?.invoke(KEY_PREV_LIGHT, k)
    }

    /** 顶栏那颗太阳/月亮（早期版本 #btnDN / toggleDayNight）：
     *  当前是深色套 ⇒ 回到上次的浅色套；否则 ⇒ 切到黑夜 */
    fun toggleDayNight() {
        if (DARK_SKINS.contains(cur)) {
            var back = prevLight
            if (DARK_SKINS.contains(back)) back = "xuan"
            apply(back)
        } else {
            apply("hei")
        }
    }
}

/** 半透明白（卡片底 / 淡边）——改成「按皮肤表面色上色」：
 *  浅色皮肤＝那套的 surface（宣纸是暖白、敦煌是石膏白、梦幻本来就半透明），
 *  深色皮肤＝很淡的白，否则在深底上整块发白。
 *  所有 `Color(1f, 1f, 1f, a)` 都改走这里（22 处），边框另走 KY_CARD_LINE。 */
internal fun veil(a: Float): Color =
    if (Skin.dark) Color(1f, 1f, 1f, (a * 0.30f).coerceAtMost(0.24f))
    else Skin.def.surface.let { c -> Color(c.red, c.green, c.blue, a.coerceAtMost(1f)) }

/** 卡片 / 胶囊的描边：浅色皮肤是淡淡一道墨，深色皮肤是淡淡一道白（早期版本 --line2） */
internal val KY_CARD_LINE: Color get() = Skin.def.line2

/* ---------- 皮肤「造型」三件 ----------
   卡片/胶囊的圆角、描边粗细、字重都走参数，卡通换成「直角 + 2px 实黑边 + 700 字重」。
   ★ 卡通下架 ⇒ 三件只剩一套值。**留着属性名不删**：全仓 30 多处引用它，
     而且它们就是「以后再加一套造型皮肤」的入口，删掉只会让下次再散回各页面。
   只画不布局，改这里不会顶动任何控件位置。 */
internal val Skin.borderW: com.tencent.kuikly.compose.ui.unit.Dp
    get() = 1.dp

/** 大卡片的圆角（24 = 现在所有皮肤） */
internal val Skin.rCard: com.tencent.kuikly.compose.ui.unit.Dp
    get() = 24.dp

/** 胶囊/按钮的圆角（999 = 胶囊） */
internal val Skin.rPill: com.tencent.kuikly.compose.ui.unit.Dp
    get() = 999.dp

/** 文字/按钮的字重基准 */
internal val Skin.weightBoost: Int
    get() = 500

/** 卡片上的柔光：深色皮肤不能再用纯白（会糊成一块） */
internal val KY_GLOW: Color get() = if (Skin.dark) Color(1f, 1f, 1f, 0.10f) else Color.White

/* 统一柔边雾团背景：换肤时重建，避免旧纹理或动画状态残留。 */
@Composable
internal fun SkinBackdropLayer() {
    val skinKey = Skin.cur
    androidx.compose.runtime.key(skinKey) {
        SkinFogBackdrop(skinKey)
    }
}

/* 宣纸：极淡断续帘纹 + 短纤维 + 微小纸屑。固定种子，不随雾气移动。
 * 尺寸按 dp 换算，避免高密度屏上变成刮痕或横格纸。
 */
internal fun DrawScope.paperGrain(ink: Color, white: Color, w: Float, h: Float) {
    var seed = 0x5DEECE66DL
    fun rnd(): Float {
        seed = (seed * 6364136223846793005L + 1442695040888963407L) and 0x7FFFFFFFFFFFFFFFL
        // Positive 63-bit state: shift by 32 yields 31 bits spanning the entire [0,1) range.
        return ((seed ushr 32) and 0x7FFFFFFF).toFloat() / 2147483648f
    }
    val u = density
    val area = (w / u) * (h / u)

    // The laid impression stays faint and broken, without full-width ruled lines.
    var y = rnd() * 10f * u
    while (y < h) {
        var x = -rnd() * 45f * u
        while (x < w) {
            val length = (14f + rnd() * 40f) * u
            val yy = y + (rnd() - 0.5f) * 1.2f * u
            drawLine(ink.copy(alpha = 0.007f + rnd() * 0.006f),
                Offset(x, yy), Offset(x + length, yy + (rnd() - 0.5f) * 0.3f * u),
                strokeWidth = 0.24f * u)
            x += length + (5f + rnd() * 19f) * u
        }
        y += (9f + rnd() * 3f) * u
    }

    // Short, gently bent fibers, scattered over the full sheet instead of long scratches.
    repeat((area / 640f).toInt().coerceIn(150, 850)) {
        val x = rnd() * w
        val yy = rnd() * h
        val length = (2f + rnd() * 11f) * u
        val rise = (rnd() - 0.5f) * 5f * u
        val mid = Offset(x + length * 0.48f, yy + rise * 0.35f + (rnd() - 0.5f) * u)
        val color = ink.copy(alpha = 0.022f + rnd() * 0.024f)
        val width = (0.20f + rnd() * 0.16f) * u
        drawLine(color, Offset(x, yy), mid, strokeWidth = width)
        drawLine(color.copy(alpha = color.alpha * 0.65f), mid,
            Offset(x + length, yy + rise), strokeWidth = width * 0.75f)
    }

    // Small inclusions add a soft paper tooth; no large dark speckles.
    repeat((area / 185f).toInt().coerceIn(500, 2600)) {
        drawCircle(ink.copy(alpha = 0.024f + rnd() * 0.030f),
            radius = (0.16f + rnd() * 0.25f) * u,
            center = Offset(rnd() * w, rnd() * h))
    }
    // Pale fibers and flecks break up dark specks into a paper surface.
    repeat((area / 320f).toInt().coerceIn(300, 1800)) {
        drawCircle(white.copy(alpha = 0.16f + rnd() * 0.18f),
            radius = (0.20f + rnd() * 0.28f) * u,
            center = Offset(rnd() * w, rnd() * h))
    }
    repeat((area / 1600f).toInt().coerceIn(80, 350)) {
        val x = rnd() * w
        val yy = rnd() * h
        drawLine(white.copy(alpha = 0.06f + rnd() * 0.04f),
            Offset(x, yy), Offset(x + (2f + rnd() * 7f) * u, yy + (rnd() - 0.5f) * 2f * u),
            strokeWidth = (0.20f + rnd() * 0.16f) * u)
    }
}

private fun DrawScope.backdropGlow(
    fx: Float,
    fy: Float,
    r: Float,
    c: Color,
    a: Float,
    invert: Boolean = false,
) {
    val cx = size.width * fx
    val cy = size.height * fy
    if (!invert) {
        /* 一团柔光 = 一道朝画面中央扫过去的线性渐变（见 softGlow 头注） */
        softGlow(cx, cy, r, c, a, 40)
    } else {
        /* 暗角：上下各压一道，中间不动（旧的同心圆写法同样会被 8bit 归零，改成竖向渐变） */
        drawRect(
            Brush.verticalGradient(
                colorStops = arrayOf(
                    0f to c.copy(alpha = a),
                    0.38f to c.copy(alpha = 0f),
                    0.62f to c.copy(alpha = 0f),
                    1f to c.copy(alpha = a),
                )
            )
        )
    }
}

/** 颜色混色（CSS color-mix 的近似）：t=0 取 a，t=1 取 b */
private fun mixc(a: Color, b: Color, t: Float): Color = Color(
    a.red + (b.red - a.red) * t,
    a.green + (b.green - a.green) * t,
    a.blue + (b.blue - a.blue) * t,
    a.alpha + (b.alpha - a.alpha) * t,
)

/* 皮肤釉面色片（供设置→外观列表使用）：斜向双色微釉圆角方片，告别靶心圆点。 */
@Composable
internal fun SkinSwatch(d: SkinDef, w: com.tencent.kuikly.compose.ui.unit.Dp = 18.dp, h: com.tencent.kuikly.compose.ui.unit.Dp = 22.dp) {
    val dSize = minOf(w, h)
    val tileShape = RoundedCornerShape(6.dp)
    Box(
        modifier = Modifier
            .size(dSize)
            .clip(tileShape)
            .background(
                Brush.linearGradient(
                    listOf(d.surface, d.bg, mixc(d.bg, d.accent, if (d.dark) 0.55f else 0.42f))
                ),
                tileShape,
            )
            .border(0.75.dp, d.line2.copy(alpha = if (d.dark) 0.35f else 0.42f), tileShape),
    )
}

/** Porter-Duff source-over 混色：把带透明度的前景色叠到底色上，便于收进单次 Brush 渐变。 */
private fun over(fg: Color, bg: Color): Color {
    val fa = fg.alpha.coerceIn(0f, 1f)
    val ba = bg.alpha.coerceIn(0f, 1f)
    val outA = fa + ba * (1f - fa)
    if (outA <= 0.0001f) return Color.Transparent
    return Color(
        red = (fg.red * fa + bg.red * ba * (1f - fa)) / outA,
        green = (fg.green * fa + bg.green * ba * (1f - fa)) / outA,
        blue = (fg.blue * fa + bg.blue * ba * (1f - fa)) / outA,
        alpha = outA,
    )
}

/* 液态玻璃光学材质：单次 Brush.verticalGradient 承托通透玻璃本体与极窄液面高光唇
   （避开 Kuikly 叠加多个 .background() 导致底层丢失的渲染坑），
   板面中部保持清透平整（不发乳白、不发灰），高光集中在顶缘与晶体细边。 */
internal val glassFill: Color get() {
    val d = Skin.def
    val a = when (Skin.cur) {
        "glass" -> 0.18f
        "bw" -> 0.22f
        "hei" -> 0.34f
        "mg" -> 0.38f
        "xuan" -> 0.26f
        "qing" -> 0.24f
        "dou" -> 0.26f
        "dh" -> 0.26f
        else -> 0.26f
    }
    return d.surface.copy(alpha = a)
}

internal val glassEdge: Color get() = when {
    Skin.cur == "hei" -> Color.White.copy(alpha = 0.24f)
    Skin.cur == "mg" -> Skin.def.ink.copy(alpha = 0.26f)
    Skin.cur == "glass" -> Color.White.copy(alpha = 0.90f)
    Skin.cur == "bw" -> Color.White.copy(alpha = 0.84f)
    Skin.dark -> Skin.def.ink.copy(alpha = 0.24f)
    else -> Color.White.copy(alpha = 0.86f)
}

private data class GlassOptical(
    val topSpec: Float,      // 极窄顶缘高光唇
    val sideRim: Float,      // 左缘折光
    val bottomDepth: Float,  // 下缘厚度阴影
    val causticTint: Float,  // 右缘微弱色散
)

private fun glassOpticalFor(skinKey: String): GlassOptical = when (skinKey) {
    "bw" -> GlassOptical(0.28f, 0.12f, 0.03f, 0.0f)
    "hei" -> GlassOptical(0.11f, 0.05f, 0.08f, 0.02f)
    "glass" -> GlassOptical(0.36f, 0.14f, 0.03f, 0.05f)
    "mg" -> GlassOptical(0.12f, 0.06f, 0.09f, 0.04f)
    "qing" -> GlassOptical(0.32f, 0.13f, 0.03f, 0.04f)
    else -> GlassOptical(0.32f, 0.13f, 0.03f, 0.04f)
}

private class GlassSpec(
    val brush: Brush,
    val borderColor: Color,
    val borderWidth: com.tencent.kuikly.compose.ui.unit.Dp,
)

private val glassSpecCache = HashMap<Long, GlassSpec>(64)

private fun buildGlassSpec(
    skinKey: String,
    d: SkinDef,
    dark: Boolean,
    drawer: Boolean,
    pressed: Float,
    control: Boolean,
    primary: Boolean,
    popup: Boolean,
    pill: Boolean,
    track: Boolean,
    tint: Color?,
): GlassSpec {
    val p = pressed.coerceIn(0f, 1f)
    val rim = if (dark) d.ink else Color.White
    val opt = glassOpticalFor(skinKey)

    if (drawer) {
        val frost = d.surface.copy(alpha = if (dark) 0.80f else 0.82f)
        val topSheen = over(rim.copy(alpha = if (dark) 0.08f else 0.34f), frost)
        val botShade = over(d.ink.copy(alpha = if (dark) 0.08f else 0.025f), frost)
        val edgeColor = if (dark) rim.copy(alpha = 0.24f) else Color.White.copy(alpha = 0.86f)
        return GlassSpec(
            brush = Brush.verticalGradient(0.00f to topSheen, 0.12f to frost, 0.88f to frost, 1.00f to botShade),
            borderColor = edgeColor,
            borderWidth = 0.9.dp,
        )
    }

    if (popup) {
        val base = d.surface.copy(alpha = 1f)
        val topLip = over(rim.copy(alpha = if (dark) 0.14f else 0.78f), base)
        val foot = over(d.ink.copy(alpha = if (dark) 0.10f else 0.04f), base)
        return GlassSpec(
            brush = Brush.verticalGradient(0.00f to topLip, 0.07f to base, 0.92f to base, 1.00f to foot),
            borderColor = glassEdge,
            borderWidth = 0.8.dp,
        )
    }

    if (track) {
        val base = if (dark) {
            d.surface2.copy(alpha = 0.34f)
        } else {
            d.surface.copy(alpha = if (skinKey == "glass") 0.18f else 0.22f)
        }
        val topShade = over(d.ink.copy(alpha = if (dark) 0.12f else 0.035f), base)
        val botRim = over(rim.copy(alpha = if (dark) 0.06f else 0.36f), base)
        val borderCol = if (dark) rim.copy(alpha = 0.16f) else glassEdge.copy(alpha = 0.75f)
        return GlassSpec(
            brush = Brush.verticalGradient(0.00f to topShade, 0.16f to base, 0.86f to base, 1.00f to botRim),
            borderColor = borderCol,
            borderWidth = 0.75.dp,
        )
    }

    if (pill) {
        val pillBase = if (dark) {
            over(rim.copy(alpha = 0.13f), d.surface.copy(alpha = 0.64f))
        } else {
            Color.White.copy(alpha = if (skinKey == "glass") 0.56f else 0.66f)
        }
        val tinted = if (tint != null) over(tint, pillBase) else pillBase
        val topLip = over(rim.copy(alpha = if (dark) 0.18f else 0.88f), tinted)
        val lower = over(d.ink.copy(alpha = if (dark) 0.08f else 0.03f), tinted)
        val pillBorder = if (dark) rim.copy(alpha = 0.24f) else Color.White.copy(alpha = 0.92f)
        return GlassSpec(
            brush = Brush.verticalGradient(0.00f to topLip, 0.14f to tinted, 0.86f to tinted, 1.00f to lower),
            borderColor = pillBorder,
            borderWidth = 0.75.dp,
        )
    }

    val monochrome = skinKey == "bw" || skinKey == "hei"
    val fill = glassFill
    val rawFace = when {
        primary -> {
            val baseGlass = if (dark) {
                over(rim.copy(alpha = 0.10f), d.surface.copy(alpha = 0.34f))
            } else {
                Color.White.copy(alpha = if (skinKey == "glass") 0.20f else 0.24f)
            }
            if (monochrome) baseGlass else over(d.accent.copy(alpha = if (dark) 0.12f else 0.065f), baseGlass)
        }
        control -> {
            if (dark) d.surface.copy(alpha = 0.24f)
            else Color.White.copy(alpha = if (skinKey == "glass") 0.13f else 0.16f)
        }
        else -> fill
    }
    var face = if (tint != null) over(tint, rawFace) else rawFace
    if (p > 0.001f) {
        val pressWash = if (primary) rim.copy(alpha = if (dark) 0.10f * p else 0.18f * p) else d.accent.copy(alpha = 0.08f * p)
        face = over(pressWash, face)
    }

    val topGlowA = ((if (primary) opt.topSpec * 1.25f else opt.topSpec) + 0.08f * p).coerceAtMost(0.55f)
    val botShadowA = opt.bottomDepth
    val topColor = over(rim.copy(alpha = topGlowA), face)
    val footColor = over(d.ink.copy(alpha = botShadowA), face)

    val borderCol = when {
        primary -> if (dark) rim.copy(alpha = 0.36f) else Color.White.copy(alpha = 0.96f)
        tint != null -> over(tint.copy(alpha = (tint.alpha * 1.4f).coerceAtMost(0.40f)), glassEdge)
        else -> glassEdge
    }
    val borderW = when {
        primary -> 1.1.dp
        control -> 0.85.dp
        else -> 0.9.dp
    }
    return GlassSpec(
        brush = Brush.verticalGradient(0.00f to topColor, 0.14f to face, 0.88f to face, 1.00f to footColor),
        borderColor = borderCol,
        borderWidth = borderW,
    )
}

internal fun Modifier.glassMaterial(
    shape: com.tencent.kuikly.compose.ui.graphics.Shape,
    drawer: Boolean = false,
    pressed: Float = 0f,
    control: Boolean = false,
    primary: Boolean = false,
    popup: Boolean = false,
    pill: Boolean = false,
    track: Boolean = false,
    tint: Color? = null,
): Modifier {
    val skinKey = Skin.cur
    val d = Skin.def
    val dark = d.dark
    val spec = if (pressed <= 0.001f && tint == null) {
        val bits = (if (drawer) 1L else 0L) or
            (if (control) 2L else 0L) or
            (if (primary) 4L else 0L) or
            (if (popup) 8L else 0L) or
            (if (pill) 16L else 0L) or
            (if (track) 32L else 0L)
        val key = (skinKey.hashCode().toLong() shl 8) or bits
        glassSpecCache.getOrPut(key) {
            buildGlassSpec(skinKey, d, dark, drawer, 0f, control, primary, popup, pill, track, null)
        }
    } else {
        buildGlassSpec(skinKey, d, dark, drawer, pressed, control, primary, popup, pill, track, tint)
    }
    return clip(shape)
        .background(spec.brush, shape)
        .border(spec.borderWidth, spec.borderColor, shape)
}
