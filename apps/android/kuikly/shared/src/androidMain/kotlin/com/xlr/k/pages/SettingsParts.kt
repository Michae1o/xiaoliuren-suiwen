package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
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
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.foundation.text.BasicTextField
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.draw.clipToBounds
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.SolidColor
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.text.TextStyle
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.ui.unit.sp
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.lazy.LazyColumn
import com.tencent.kuikly.compose.foundation.lazy.LazyListState
import com.tencent.kuikly.compose.foundation.lazy.rememberLazyListState
import com.tencent.kuikly.compose.foundation.selection.toggleable
import com.tencent.kuikly.compose.ui.geometry.CornerRadius
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.geometry.Size
import com.tencent.kuikly.compose.ui.graphics.Path
import com.tencent.kuikly.compose.ui.graphics.StrokeJoin
import com.tencent.kuikly.compose.ui.graphics.StrokeCap
import com.tencent.kuikly.compose.ui.graphics.drawscope.Stroke
import com.tencent.kuikly.compose.ui.semantics.Role
import com.tencent.kuikly.compose.ui.semantics.contentDescription
import com.tencent.kuikly.compose.ui.semantics.clearAndSetSemantics
import com.tencent.kuikly.compose.ui.semantics.onClick
import com.tencent.kuikly.compose.ui.semantics.role
import com.tencent.kuikly.compose.ui.semantics.semantics
import com.tencent.kuikly.compose.ui.text.style.TextAlign

@Composable
internal fun SettingsOverlay() {
    var mounted by remember { mutableStateOf(false) }
    val p = remember { Animatable(0f) }
    val reduced = UiMotion.reduced
    LaunchedEffect(Session.settingsOpen, reduced) {
        if (Session.settingsOpen) {
            mounted = true
            if (reduced) p.snapTo(1f) else p.animateTo(1f, tween(300, easing = KY_EASE_OUT))
        } else {
            if (mounted && !reduced) p.animateTo(0f, tween(220, easing = KY_EASE_IO))
            else p.snapTo(0f)
            mounted = false
        }
    }
    if (!mounted) return

    // 只滑动当前窗口的高度，避免从 2412dp 外开始，或收起才几帧就看不见。
    val sheetProgress = p.value
    val page = Session.settingsPage
    val homeScroll = rememberLazyListState()
    // 详情退场时保留当前页，结束后再卸载。列表滚动位置保存在这一层。
    var detail by remember { mutableStateOf(page) }
    val slide = remember { Animatable(if (page == SettingsPage.HOME) 0f else 1f) }
    LaunchedEffect(page, reduced) {
        val opening = page != SettingsPage.HOME
        if (opening) detail = page
        val target = if (opening) 1f else 0f
        if (reduced) slide.snapTo(target)
        else if (slide.value != target) slide.animateTo(target, tween(240, easing = KY_EASE_OUT))
        if (!opening) detail = SettingsPage.HOME
    }
    val progress = slide.value
    Box(
        Modifier.fillMaxSize().clipToBounds()
            .graphicsLayer { translationY = size.height * (1f - sheetProgress) }
            .background(KY_BG).tapSwallow(),
    ) {
        // 沿用首页的雾景和宣纸纹理。整页只有一个承载面，不在每一行绘制折光。
        androidx.compose.runtime.key(Skin.cur) { SkinFogBackdrop(Skin.cur, preview = true) }
        SettingsScreen(page) {
            val home = if (detail == SettingsPage.HOME) Modifier else Modifier.clearAndSetSemantics { }
            Box(Modifier.fillMaxSize().then(home).graphicsLayer { translationX = -size.width * progress }) {
                SettingsHome(homeScroll)
            }
            if (detail != SettingsPage.HOME) {
                Box(Modifier.fillMaxSize()
                    .graphicsLayer { translationX = size.width * (1f - progress) }
                    .tapSwallow()) {
                    when (detail) {
                        SettingsPage.THEME -> SkinPage()
                        SettingsPage.MOTION -> MotionPage()
                        SettingsPage.MODEL -> LlmPage()
                        SettingsPage.BACKUP -> DataPage(cleanup = false)
                        SettingsPage.CLEANUP -> DataPage(cleanup = true)
                        SettingsPage.FAQ -> FaqPage()
                        SettingsPage.CONTACT -> ContactPage()
                        SettingsPage.ABOUT -> AboutPage()
                        SettingsPage.HOME -> Unit
                    }
                }
            }
        }
        if ((progress > 0f && progress < 1f) || !Session.settingsOpen) {
            Box(Modifier.fillMaxSize().tapSwallow())
        }
    }
}

@Composable
private fun SettingsScreen(page: SettingsPage, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().padding(top = SystemBarSpace.top.dp,
        bottom = if (Platform.imeVisible) 0.dp else SystemBarSpace.bottom.dp)) {
        Box(Modifier.fillMaxWidth().height(52.dp).padding(horizontal = 14.dp)) {
            val ink = KY_INK
            val shape = RoundedCornerShape(Skin.rPill)
            val back = {
                dismissIme()
                Session.backFromSettings()
            }
            Box(Modifier.align(Alignment.CenterStart).size(44.dp)
                .semantics { role = Role.Button; contentDescription = "返回"; onClick { back(); true } }
                .pressSpring(scale = .96f, haptic = true, onTap = back)
                .padding(4.dp).clip(shape)
                .background(glassFill).border(.7.dp, glassEdge, shape),
                contentAlignment = Alignment.Center) {
                Canvas(Modifier.size(14.dp)) {
                    val u = size.width / 14f
                    drawLine(ink, Offset(9.5f * u, 1.5f * u), Offset(4 * u, 7 * u), strokeWidth = 1.5f * u, cap = StrokeCap.Round)
                    drawLine(ink, Offset(4 * u, 7 * u), Offset(9.5f * u, 12.5f * u), strokeWidth = 1.5f * u, cap = StrokeCap.Round)
                }
            }
            Text_(page.title, Modifier.align(Alignment.Center), fontSize = 19f, lineHeight = 28f,
                weight = 500, letterSpacing = 1.8f, serif = true)
        }
        val sheet = RoundedCornerShape(Skin.rCard)
        Box(Modifier.fillMaxSize().padding(start = 14.dp, end = 14.dp, top = 7.dp, bottom = 14.dp)
            .clip(sheet).background(glassFill.copy(alpha = glassFill.alpha + .16f))
            .border(.7.dp, glassEdge.copy(alpha = glassEdge.alpha * .75f), sheet)) {
            content()
        }
    }
}

@Composable
private fun SettingsHome(scroll: LazyListState) {
    val fog = if (Skin.fogFrozen) "雾气已冻结" else when (Skin.fogLevel) {
        1 -> "轻柔流动"
        2 -> "实时流雾"
        else -> "静态雾景"
    }
    val model = remember(Session.settingsPage) {
        val cfg = LlmStore.load()
        if (LlmStore.missing(cfg).isEmpty()) cfg.model else "未配置"
    }
    LazyColumn(state = scroll, modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        item {
            SettingsGroup("偏好") {
                SettingsLink(SettingsPage.THEME, Skin.def.name)
                SettingsDivider()
                SettingsLink(SettingsPage.MOTION, fog + if (Platform.hapticsEnabled) " · 震动开" else " · 震动关")
            }
        }
        item {
            SettingsGroup("功能") {
                SettingsLink(SettingsPage.MODEL, model)
                SettingsDivider()
                val checked = Platform.recallSystemNotifications
                val change: (Boolean) -> Unit = { Platform.setRecallSystemNotifications?.invoke(it) }
                Row(
                    Modifier.fillMaxWidth().height(48.dp)
                        .toggleable(value = checked, role = Role.Switch, onValueChange = change)
                        .padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SettingsGlyph(null)
                    Spacer(Modifier.width(12.dp))
                    Text_("回观系统通知", modifier = Modifier.weight(1f), weight = 500)
                    GlassSwitch(checked = checked, confirmExternally = true, onChange = change)
                }
            }
        }
        item {
            SettingsGroup("数据") {
                SettingsLink(SettingsPage.BACKUP)
                SettingsDivider()
                SettingsLink(SettingsPage.CLEANUP)
            }
        }
        item {
            SettingsGroup("支持") {
                SettingsLink(SettingsPage.FAQ)
                SettingsDivider()
                SettingsLink(SettingsPage.CONTACT)
                SettingsDivider()
                SettingsLink(SettingsPage.ABOUT, Platform.version?.let { "v$it" }.orEmpty())
            }
            Spacer(Modifier.height(30.dp))
        }
    }
}

@Composable
private fun SettingsGroup(title: String, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 8.dp)) {
        Text_(title, Modifier.padding(start = 4.dp, bottom = 5.dp), fontSize = 12.5f,
            lineHeight = 20f, color = KY_DIM, weight = 500, letterSpacing = 1.5f)
        content()
    }
}

@Composable
private fun SettingsDivider() {
    Box(Modifier.fillMaxWidth().padding(start = 36.dp).height(.5.dp)
        .background(KY_INK.copy(alpha = .075f)))
}

@Composable
private fun SettingsLink(page: SettingsPage, value: String = "") {
    Row(
        Modifier.fillMaxWidth().height(48.dp)
            .semantics(mergeDescendants = true) {
                role = Role.Button
                onClick { Session.selectSetting(page); true }
            }
            .pressSpring(scale = .985f, haptic = true) { Session.selectSetting(page) }
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SettingsGlyph(page)
        Spacer(Modifier.width(12.dp))
        Text_(page.title, fontSize = 15f, maxLines = 1)
        Spacer(Modifier.width(8.dp))
        Text_(value, modifier = Modifier.weight(1f), fontSize = 12f, color = KY_DIM,
            maxLines = 1, align = TextAlign.End)
        Spacer(Modifier.width(8.dp))
        val ink = KY_DIM2
        Canvas(Modifier.size(10.dp, 14.dp)) {
            val u = size.width / 10f
            for (y in listOf(2f, 12f)) drawLine(ink, Offset(2.5f * u, y * u), Offset(7.5f * u, 7f * u),
                strokeWidth = 1.5f * u, cap = StrokeCap.Round)
        }
    }
}

@Composable
internal fun SettingsMark(page: SettingsPage) {
    Box(Modifier.size(24.dp, 30.dp),
        contentAlignment = Alignment.Center) { SettingsGlyph(page) }
}

// 设置用线描图标，颜色取当前皮肤。通知开关在首页直接操作，无需进入子页。
@Composable
private fun SettingsGlyph(page: SettingsPage?) {
    if (page == SettingsPage.THEME) {
        Box(Modifier.size(20.dp), contentAlignment = Alignment.Center) { SkinGlyph() }
        return
    }
    val ink = KY_ACCENT
    Canvas(Modifier.size(20.dp)) {
        val u = size.width / 20f
        val w = 1.45f * u
        fun point(x: Float, y: Float) = Offset(x * u, y * u)
        fun line(x: Float, y: Float, x2: Float, y2: Float) =
            drawLine(ink, point(x, y), point(x2, y2), strokeWidth = w, cap = StrokeCap.Round)
        fun arc(x: Float, y: Float, span: Float, start: Float, sweep: Float) =
            drawArc(ink, start, sweep, false, point(x, y), Size(span * u, span * u), style = Stroke(w, cap = StrokeCap.Round))
        when (page) {
            SettingsPage.MOTION -> {
                line(3f, 9f, 3f, 11f)
                line(6.5f, 5f, 6.5f, 15f)
                line(10f, 2f, 10f, 18f)
                line(13.5f, 6f, 13.5f, 14f)
                line(17f, 8f, 17f, 12f)
            }
            SettingsPage.MODEL -> {
                val path = Path().apply {
                    moveTo(8 * u, 4 * u)
                    quadraticBezierTo(8 * u, 11 * u, 15 * u, 11 * u)
                    quadraticBezierTo(8 * u, 11 * u, 8 * u, 18 * u)
                    quadraticBezierTo(8 * u, 11 * u, 1 * u, 11 * u)
                    quadraticBezierTo(8 * u, 11 * u, 8 * u, 4 * u)
                    close()
                }
                drawPath(path, ink, style = Stroke(w, join = StrokeJoin.Round))
                line(13f, 4f, 17f, 4f)
                line(15f, 2f, 15f, 6f)
            }
            null -> {
                arc(5f, 3.5f, 10f, 180f, 180f)
                line(5f, 8.5f, 3.5f, 14f)
                line(15f, 8.5f, 16.5f, 14f)
                line(3.5f, 14f, 16.5f, 14f)
                arc(8f, 13f, 4f, 24f, 132f)
                line(10f, 2f, 10f, 3f)
            }
            SettingsPage.BACKUP -> {
                arc(3f, 3f, 14f, 15f, 150f)
                arc(3f, 3f, 14f, 195f, 150f)
                line(3.25f, 12f, 3.25f, 16f)
                line(3.25f, 12f, 7f, 12f)
                line(16.75f, 8f, 16.75f, 4f)
                line(16.75f, 8f, 13f, 8f)
            }
            SettingsPage.CLEANUP -> {
                drawRoundRect(ink, point(2f, 4f), Size(16 * u, 12 * u), CornerRadius(2 * u), style = Stroke(w))
                line(2f, 11f, 18f, 11f)
                line(5f, 13.5f, 7f, 13.5f)
                drawCircle(ink, u, point(15f, 13.5f))
            }
            SettingsPage.FAQ, SettingsPage.ABOUT -> {
                drawCircle(ink, 8 * u, point(10f, 10f), style = Stroke(w))
                if (page == SettingsPage.FAQ) {
                    arc(7.6f, 5.6f, 4.8f, 190f, 254f)
                    line(10f, 10.4f, 10f, 11.5f)
                    drawCircle(ink, u, point(10f, 14.5f))
                } else {
                    drawCircle(ink, u, point(10f, 6f))
                    line(10f, 9f, 10f, 14f)
                }
            }
            SettingsPage.CONTACT -> {
                drawRoundRect(ink, point(2f, 3f), Size(16 * u, 12 * u), CornerRadius(5 * u), style = Stroke(w))
                line(7f, 15f, 5f, 18f)
                line(5f, 18f, 10f, 15f)
                line(6.5f, 9f, 13.5f, 9f)
            }
            else -> Unit
        }
    }
}

/* ---------------- 下面这些小件各栏共用 ---------------- */

@Composable
internal fun SetSecTitle(t: String, top: Int = 4) {
    Text_(t, fontSize = 15.5f, lineHeight = 24f, weight = 500, letterSpacing = 1.2f, serif = true,
        modifier = Modifier.padding(top = top.dp, bottom = 10.dp))
}

@Composable
internal fun SetHint(t: String) {
    Text_(t, fontSize = 13f, lineHeight = 20f, color = KY_DIM, modifier = Modifier.padding(top = 6.dp))
}

@Composable
internal fun SetLabel(t: String) {
    Text_(t, fontSize = 13f, lineHeight = 20f, weight = 500, modifier = Modifier.padding(bottom = 8.dp))
}

internal val settingsWarning: Color
    get() = when (Skin.cur) {
        "bw", "hei" -> KY_INK
        "mg" -> Color(0xFFFFADA0)
        else -> KY_DANGER
    }

// 设置使用均匀的低透明度面和分隔线，保留皮肤底色。
internal val settingsLine: Color get() = KY_INK.copy(alpha = if (Skin.dark) .15f else .11f)
internal val settingsFill: Color get() = veil(if (Skin.dark) .18f else .42f)

// 以当前皮肤的底色和薄边区分层级，不叠加高光带。
internal val settingsEdge: Color get() = glassEdge.copy(alpha = if (Skin.dark) .13f else .60f)

@Composable
internal fun DetailPanel(
    modifier: Modifier = Modifier,
    inset: Int = 16,
    content: @Composable () -> Unit,
) {
    val shape = RoundedCornerShape(14.dp)
    Column(modifier.fillMaxWidth().clip(shape).background(settingsFill)
        .border(.7.dp, settingsEdge, shape).padding(inset.dp)) {
        content()
    }
}

@Composable
internal fun DetailButton(
    label: String,
    modifier: Modifier = Modifier,
    primary: Boolean = false,
    enabled: Boolean = true,
    danger: Boolean = false,
    small: Boolean = false,
    onClick: () -> Unit,
) {
    val tint = when {
        !enabled -> KY_DIM.copy(alpha = .60f)
        danger -> settingsWarning
        primary || small -> KY_ACCENT
        else -> KY_INK
    }
    val shape = RoundedCornerShape(Skin.rPill)
    val fill = when {
        !enabled -> KY_INK.copy(alpha = .035f)
        danger -> settingsWarning.copy(alpha = .075f)
        primary -> KY_ACCENT_BG2
        else -> veil(if (Skin.dark) .26f else .57f)
    }
    val rim = when {
        !enabled -> settingsLine
        danger || primary -> tint.copy(alpha = .34f)
        else -> settingsEdge
    }
    val tap: () -> Unit = {
        if (enabled) {
            Platform.haptic?.invoke(if (danger) 1 else 0)
            onClick()
        }
    }
    Box(modifier.height(44.dp)
        .semantics(mergeDescendants = true) {
            role = Role.Button
            if (enabled) onClick { tap(); true }
        }
        .pressSpring(scale = if (enabled) .96f else 1f, onTap = tap)
        .padding(vertical = if (small) 5.dp else 2.dp)
        .clip(shape).background(fill)
        .border(.8.dp, rim, shape)
        .padding(horizontal = if (small) 11.dp else 13.dp),
        contentAlignment = Alignment.Center) {
        Text_(label, fontSize = if (small) 12.5f else 13.5f, lineHeight = 19f, weight = if (primary) 600 else 500,
            letterSpacing = .4f, color = tint, maxLines = 1)
    }
}

@Composable
internal fun SetField(value: String, onChange: (String) -> Unit, hint: String = "", ph: String = "") {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(46.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(veil(if (Skin.dark) .18f else .5f))
            .border(.75.dp, settingsLine, RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp, vertical = 11.dp)
    ) {
        /* 占位文字得自己画：Kuikly 的 BasicTextField 没有 placeholder 参数。
            占位字一换行就被 .clip() 切掉第二行（截图上是「复盘要用它」的「它」只露上半截）。
            口径＝任何时候都只显示一行 ⇒ 占位字 maxLines=1、输入本身 singleLine=true。 */
        if (value.isEmpty() && ph.isNotEmpty()) {
            Text_(
                text = ph,
                fontSize = 13f,
                lineHeight = 20f,
                color = KY_DIM2,
                maxLines = 1,
                modifier = Modifier.padding(start = 1.dp),
            )
        }
        BasicTextField(
            value = value,
            onValueChange = onChange,
            modifier = Modifier.fillMaxWidth(),
            textStyle = TextStyle(fontSize = 13f.sp, lineHeight = 20f.sp, color = KY_INK),
            cursorBrush = SolidColor(KY_INK),
            singleLine = true,
        )
    }
    if (hint.isNotEmpty()) SetHint(hint)
}

/* 记录和复盘页使用的按钮：
   · 形状＝整圆胶囊（不是小圆角方块），高度 34 / 紧凑 30；
   · 次按钮**不铺底色**，只留 1px 极淡描边 + 深灰字 —— 原来「白 .55 底 + 白 .8 边」在浅底上是一块糊的灰；
   · 主按钮＝墨色实心 + 米白字，无描边（描边和底同时上就是「三件套」，最显廉价）；
   · 破坏性动作（danger）＝只把**字与描边**换成朱砂，不铺红底；
   · 按下：缩到 0.965 + 底浮一点点、描边加深，130~150ms 走 KY_EASE_OUT（口径：动画一律非线性）。 */
@Composable
internal fun SetBtn(
    label: String,
    primary: Boolean = false,
    enabled: Boolean = true,
    danger: Boolean = false,
    small: Boolean = false,
    modifier: Modifier = Modifier,
    keepDisabledDangerOutline: Boolean = false,
    onClick: () -> Unit,
) {
    var press by remember { mutableStateOf(false) }
    val sc by animateFloatAsState(
        if (press && enabled) 0.965f else 1f,
        tween(130, easing = KY_EASE_OUT)
    )
    val base = if (primary) KY_ACCENT else if (danger) KY_DANGER else KY_INK
    val fillA by animateFloatAsState(
        when {
            !enabled -> 0f
            primary -> 1f
            press -> if (danger) 0.09f else 0.06f
            else -> 0f
        },
        tween(150, easing = KY_EASE_OUT)
    )
    val lineA by animateFloatAsState(
        when {
            !enabled -> if (danger && keepDisabledDangerOutline) 0.29f else 0.06f
            primary -> 0f
            press -> if (danger) 0.75f else 0.22f
            else -> if (danger) 0.55f else 0.12f
        },
        tween(150, easing = KY_EASE_OUT)
    )
    val shape = RoundedCornerShape(Skin.rPill)
    /* 卡通那套「实黑粗边 + 700 字重 + 实心 accent」随 2026-11-09 下架一起没了：
       现在所有皮肤都走淡描边 + 玻璃面。 */
    val lineColor = Color(base.red, base.green, base.blue, lineA)
    val fillColor = Color(base.red, base.green, base.blue, fillA)
    /* ★
       1.2dp 的 accent 描边（0.55，按下 0.85）+ accent 字 → 深浅皮肤都自带对比。 */
    val solidPrimary = primary
    Box(
        modifier = modifier
            .height(if (small) 30.dp else 34.dp)
            .clip(shape)
            .then(
                when {
                    solidPrimary -> Modifier
                        .glassMaterial(shape, control = true, primary = false,
                            pressed = if (press && enabled) 1f else 0f)
                        .border(1.2.dp, Skin.def.accent.copy(alpha = if (press && enabled) 0.85f else 0.55f), shape)
                    danger -> Modifier
                        .glassMaterial(shape, control = true, primary = false,
                            pressed = if (press && enabled) 1f else 0f,
                            tint = if (enabled) KY_DANGER.copy(alpha = if (press) 0.14f else 0.06f) else null)
                        .border(0.9.dp, lineColor, shape)
                    else -> Modifier.glassMaterial(shape, control = true, primary = false,
                        pressed = if (press && enabled) 1f else 0f)
                }
            )
            .tapPressable(
                onPress = { p -> press = p && enabled },
                onTap = {
                    if (enabled) {
                        Platform.haptic?.invoke(if (danger) 1 else 0)
                        onClick()
                    }
                },
            )
            .padding(horizontal = if (small) 12.dp else 15.dp)
            .graphicsLayer {
                scaleX = sc
                scaleY = sc
                alpha = if (enabled) 1f else 0.8f
            },
        contentAlignment = Alignment.Center,
    ) {
        Text_(
            text = label,
            fontSize = if (small) 11.5f else 12.5f,
            lineHeight = if (small) 18f else 20f,
            weight = 500,
            letterSpacing = 0.4f,
            color = when {
                !enabled -> KY_DIM
                primary -> Skin.def.accent
                danger -> KY_DANGER
                else -> KY_DIM
            },
        )
    }
}
