package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.gestures.detectHorizontalDragGestures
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
import com.tencent.kuikly.compose.ui.layout.onGloballyPositioned
import com.tencent.kuikly.compose.ui.layout.positionInParent
import com.tencent.kuikly.compose.ui.layout.positionInRoot
import com.tencent.kuikly.compose.ui.input.pointer.pointerInput
import com.tencent.kuikly.compose.ui.platform.LocalDensity
import com.tencent.kuikly.compose.ui.text.TextStyle
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.ui.unit.sp
import kotlinx.coroutines.launch

/* 设置（旧 apps/mobile-web/src/components/SettingsScreen.jsx）
   早期版本是一页式：左栏点哪一栏、右栏 scrollIntoView 滚到那一段。
   ★ 口径（第二次改）：**顶上横排几个栏位，点到哪个就切哪个**，
     要丝滑过渡，**不要总览页**。所以这里是「顶栏 tab + 内容切换」，六个栏各自一份内容。 */

internal data class SetPage(val k: String, val n: String)

internal val SET_PAGES = listOf(
    SetPage("llm", "大模型"),
    SetPage("skin", "外观"),
    SetPage("data", "数据"),
    SetPage("about", "关于"),
    SetPage("faq", "常见问题"),
    SetPage("note", "说明"),
)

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
            Session.settingsSwiping = false
        }
    }
    if (!mounted) return

    // 只滑动当前窗口的高度，避免从 2412dp 外开始，或收起才几帧就看不见。
    val sheetProgress = p.value
    val tabDp = with(LocalDensity.current) { 1.dp.toPx() }

    /* 选中的栏（挂在 Session 上：局部 remember 在这层壳里写完不触发重组） */
    val tab = Session.settingsTab
    val tabIdx = SET_PAGES.indexOfFirst { it.k == tab }.coerceAtLeast(0)
    var previousTab by remember { mutableStateOf(tabIdx) }
    var direction by remember { mutableStateOf(0f) }
    var tabW by remember { mutableStateOf(0f) }
    val barX = remember { Animatable(0f) }
    val barW = remember { Animatable(0f) }

    /* 手指按着 / 正在收尾：这段时间内容 alpha 恒为 1（跟手滑动不该看着像在淡出） */
    var swiping by remember { mutableStateOf(false) }
    /* 同步给雾层：拖动期间它整层不挂（设置页不透明，雾看不见，白合成 9 层全屏大图） */
    LaunchedEffect(swiping) { Session.settingsSwiping = swiping }

    /* 点击顶栏按标签所在方向轻推，首次打开只随整页进场。
       滑动切栏不走这条路（那是下面那条跟手轨道）。 */
    val cp = remember { Animatable(1f) }
    /* 这一次切栏是不是滑动划出来的（是 ⇒ 画面已经在正中，别再淡一次，否则会闪一下） */
    var fromSwipe by remember { mutableStateOf(false) }
    LaunchedEffect(tab, reduced) {
        direction = tabIdx.compareTo(previousTab).toFloat()
        previousTab = tabIdx
        if (fromSwipe || reduced || direction == 0f) {
            fromSwipe = false
            cp.snapTo(1f)
            swiping = false
        } else {
            cp.snapTo(0f)
            cp.animateTo(1f, tween(220, easing = KY_EASE_OUT))
        }
    }
    /* 横滑跟手：内容整个跟着手指走，松手再过阈值翻页（边界有阻尼，收尾 easeOut）。
       ：「设置页滑动为什么不能做成跟手的非线性滑动？可以吧，否则现在这样滑的时候毫无反馈」。 */
    var swDx by remember { mutableStateOf(0f) }
    var contentW by remember { mutableStateOf(0f) }
    /* 屏外邻栏（提前挂好，见下面三格轨道的注释） */
    var warmL by remember { mutableStateOf<String?>(null) }
    var warmR by remember { mutableStateOf<String?>(null) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var glideJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }

    /* ---- 左边缘右滑 = 退出设置，任何一栏都行 ----
       ⚠ detectHorizontalDragGestures 这个重载的 onDragStart 不带坐标，
         起手点取第一帧触点位置；用一个 edgeFirst 标记，每轮手势开头记一次。 */
    var edgeDx by remember { mutableStateOf(0f) }
    var edgeFirst by remember { mutableStateOf(true) }
    var edgeStartX by remember { mutableStateOf(0f) }
    var fromEdge by remember { mutableStateOf(false) }
    val edgeBandPx = with(LocalDensity.current) { 26.dp.toPx() }
    val edgeClosePx = with(LocalDensity.current) { 84.dp.toPx() }
    /* 轻扫判定：原生手势「快划一下就该翻页」，Kuikly 不给 velocity，自己差分攒一个。
       ⚠ change.uptimeMillis 是毫秒；amount 是像素 ⇒ 单位 px/s。 */
    var lastMs by remember { mutableStateOf(0L) }
    var swipeVel by remember { mutableStateOf(0f) }
    fun glideEdge(target: Float, dur: Int, then: () -> Unit) {
        glideJob?.cancel()
        glideJob = scope.launch {
            val a = Animatable(edgeDx)
            a.animateTo(target, tween(if (UiMotion.reduced) 0 else dur, easing = KY_EASE_OUT)) { edgeDx = value }
            edgeDx = target
            then()
        }
    }

    /* 收尾动画：跟帧走。⛔ 别再手搓 `delay(16)` 循环 —— 它和渲染帧不对齐，
       越拖越散，本身就会一阵一阵的。 */
    fun glideTo(from: Float, target: Float, dur: Int, then: suspend () -> Unit) {
        glideJob?.cancel()
        val job = scope.launch {
            swDx = from
            val a = Animatable(from)
            a.animateTo(target, tween(if (UiMotion.reduced) 0 else dur, easing = KY_EASE_OUT)) { swDx = value }
            swDx = target
            then()
        }
        glideJob = job
    }

    /* 邻栏预挂：每次切栏后隔一拍再挂（别跟淡入/换主体抢同一帧）。
       ⚠ ：「下一页进来一部分的时候会卡一下」——那是新栏**第一次组合**
       挡了一帧。提前把左右邻栏挂在屏外一格，滑的时候它已经画好了，翻过去是现成的。
       ⚠ 这里**不要先置 null**：滑动切栏刚用完邻栏，立刻清掉会让居中那格在换主体前消失一帧
         ⇒ 屏幕上闪一下上一页（报的就是这个）。直接覆盖成新邻栏即可。 */
    LaunchedEffect(tab) {
        kotlinx.coroutines.delay(340)
        val i = SET_PAGES.indexOfFirst { it.k == tab }
        warmL = SET_PAGES.getOrNull(i - 1)?.k
        warmR = SET_PAGES.getOrNull(i + 1)?.k
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            /* 边缘右滑时整层跟着手指右移（跟手，不是松手才动） */
            .graphicsLayer {
                translationY = size.height * (1f - sheetProgress)
                translationX = edgeDx
            }
            .background(KY_BG)
            /* 点空白收键盘（设置页里填 Key 之后要能收；）。
               子控件（输入框/按钮）自己的点击先吃掉，落到这里的只有真空白区。 */
            .tapSwallow { dismissIme() }
    ) {
        Spacer(modifier = Modifier.height(SystemBarSpace.top.dp))
        /* 早期版本 `.sethead`（legacy.css）：**一行** flex，gap 14、padding 13/22、底下一条细线 ——
           [← 返回 胶囊] [设置] ── [版本号] */
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(46.dp)
                .padding(horizontal = 22.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .height(44.dp)
                    .pressSpring(scale = 0.95f, haptic = true) { Session.settingsOpen = false }
                    .padding(vertical = 7.dp)
                    .glassMaterial(RoundedCornerShape(999.dp), control = true)
                    .padding(horizontal = 13.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text_(text = "← 返回", fontSize = 13f, lineHeight = 18f, color = KY_INK)
            }
            Spacer(modifier = Modifier.width(14.dp))
            Text_(
                text = "设置",
                fontSize = 15f,
                lineHeight = 22f,
                weight = 600,
                letterSpacing = 1.5f,
                color = KY_INK,
            )
            Spacer(modifier = Modifier.weight(1f))
            Text_(
                text = "v" + (Platform.version ?: "0.1"),
                fontSize = 11f,
                lineHeight = 18f,
                letterSpacing = 0.66f,
                color = KY_DIM2,
            )
        }
        Box(modifier = Modifier.fillMaxWidth().height(1.dp).background(KY_LINE))
        /* 顶栏 tab：一行六格，选中项下面一条强调色细条（滑过去） */
        Column(modifier = Modifier.fillMaxWidth()) {
            /* ⚠ 指示条位置**别用坐标反推**：Kuikly 里 positionInRoot/positionInParent 拿到的是相对
               各自父容器的值，Row 的 8dp 内边距一掺进来就整体偏 7dp（「线段是歪的，
               没和上面的字对齐」，实测中心差 21px ≈ 7dp）。
               改成：六格等宽（weight 1f，行内不留边距）⇒ 第 i 格的中心 = 行宽/6*(i+0.5)，
               指示条宽取**文字实测宽**、按这个中心摆，天然压在字下方。 */
            var rowW by remember { mutableStateOf(0f) }
            val tabFont = if (rowW > 0f && rowW / tabDp < 342f) 12f else 13f
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .onGloballyPositioned { rowW = it.size.width.toFloat() }
            ) {
                SET_PAGES.forEach { pg ->
                    val on = pg.k == tab
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(44.dp)
                            .pressSpring(scale = 0.96f, haptic = !on) {
                                if (!on) {
                                    glideJob?.cancel()
                                    swDx = 0f
                                    swiping = false
                                    fromSwipe = false
                                    Session.settingsTab = pg.k
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text_(
                            text = pg.n,
                            fontSize = tabFont,
                            lineHeight = 20f,
                            weight = if (on) 500 else 400,
                            color = if (on) KY_INK else KY_DIM,
                            maxLines = 1,
                            modifier = Modifier.onGloballyPositioned {
                                if (pg.k == tab) tabW = it.size.width.toFloat()
                            },
                        )
                    }
                }
            }
            /* 指示条：第 i 格中心 − 文字半宽 ⇒ 压在这格文字正下方。
               ★
                 ⇒ 不做「当帧瞬移」，也不做原来那 280ms 慢悠悠：**短时长 + 强 ease-out**
                    （KY_EASE_OUT = cubic-bezier(.22,1,.36,1)：起手就把大部分路走完，尾巴轻轻收住），
                    看上去是被手带过去、拖一下停稳，而不是「等页面切完才慢慢挪」。 */
            LaunchedEffect(tabIdx, rowW, tabW, reduced) {
                if (rowW > 0f && tabW > 0f) {
                    val cell = rowW / SET_PAGES.size.toFloat()
                    val tx = cell * tabIdx + (cell - tabW) / 2f
                    /* ⚠ 两段动画**同时起**：原来先等宽度那 160ms 走完，位置才出发 ⇒ 看着就是「线段慢半拍」。
                       宽度和位移并发，位移从第一帧就在动，再靠 ease-out 的强起手把大部分路走完。 */
                    if (reduced || barW.value <= 0f) {
                        barW.snapTo(tabW)
                        barX.snapTo(tx)
                    } else {
                        launch { barW.animateTo(tabW, tween(150, easing = KY_EASE_OUT)) }
                        barX.animateTo(tx, tween(190, easing = KY_EASE_OUT))
                    }
                }
            }
            /* 下划线指示条 */
            val underlineX = barX.value
            Box(
                modifier = Modifier
                    .height(2.dp)
                    .width((barW.value / tabDp).dp)
                    .graphicsLayer { translationX = underlineX }
                    .background(KY_ACCENT)
            )
        }
        Box(modifier = Modifier.fillMaxWidth().height(1.dp).background(KY_LINE))
        /* 三格轨道：[上一栏][当前栏][下一栏]。邻栏（warmL/warmR）提前挂在屏外一格，
           手指一拖它已经画好了 —— 翻过去是现成的，不会现场组合、也就不会卡那一帧。 */
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(bottom = if (Platform.imeVisible) 0.dp else SystemBarSpace.bottom.dp)
                .clipToBounds()
                .onGloballyPositioned { contentW = it.size.width.toFloat() }
        ) {
            warmL?.let { k ->
                key(k) {
                    Box(modifier = Modifier.fillMaxSize().graphicsLayer { translationX = swDx - contentW }) {
                        SetPageBody(k)
                    }
                }
            }
            warmR?.let { k ->
                key(k) {
                    Box(modifier = Modifier.fillMaxSize().graphicsLayer { translationX = swDx + contentW }) {
                        SetPageBody(k)
                    }
                }
            }
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        /* 滑动期间不淡（跟手滑看着像淡出很怪）；点 tab 才走 cp 的淡入 */
                        alpha = if (swiping) 1f else cp.value
                        translationX = (1f - cp.value) * 14f * density * direction + swDx
                    }
                    /* 左右滑切栏（）：**跟手** —— 内容整个跟着手指走；
                       拖过头有阻尼压着（越拖越沉），松手过 22% 宽就翻栏，邻栏跟着一起滑到正中。
                       竖向滚动不受影响（只吃横向手势）。 */
                    .pointerInput(tab, contentW) {
                        detectHorizontalDragGestures(
                            onDragStart = {
                                glideJob?.cancel()
                                /* 新手势开始：起手点还没记，边缘态复位 */
                                edgeFirst = true
                                fromEdge = false
                                lastMs = 0L
                                swipeVel = 0f
                                swiping = true
                            },
                            onDragEnd = {
                                /* ---- 边缘右滑收尾：过阈值就滑出去关掉，否则回弹 ----
                                   ⚠ 判断用 edgeDx 而不是 fromEdge：fromEdge 在手指往回微动
                                     （amount <= 0）时会被置 false，但位移已经发生了。
                                     按标志判 ⇒ 松手走正常切栏分支、edgeDx 没人清零 ⇒ 卡在半路。 */
                                if (edgeDx > 0f) {
                                    if (edgeDx > edgeClosePx) {
                                        glideEdge(contentW.coerceAtLeast(edgeClosePx * 4f), 180) {
                                            /* 画面已经滑到屏外 ⇒ 跳过退场动画直接卸载。
                                               原来是「先归零再关」：归零那一帧页面回到原位，
                                               接着又播 200ms 下移动画 ⇒ 看到一帧完整设置页。
                                               ⚠ p.snapTo 是 suspend，而这个收尾 lambda 是普通函数类型
                                                 ⇒ 包一层 launch。 */
                                            scope.launch {
                                                p.snapTo(0f)
                                                mounted = false
                                                edgeDx = 0f
                                                fromEdge = false
                                                swiping = false
                                                Session.settingsOpen = false
                                            }
                                        }
                                    } else {
                                        glideEdge(0f, 200) {
                                            edgeDx = 0f
                                            fromEdge = false
                                            swiping = false
                                        }
                                    }
                                    return@detectHorizontalDragGestures
                                }
                                val th = contentW * 0.15f
                                /* 轻扫也能翻：速度够快 + 至少有 10px 位移（防止纯抖动误判） */
                                val fast = kotlin.math.abs(swipeVel) > 900f && kotlin.math.abs(swDx) > 10f
                                if (contentW > 0f && (kotlin.math.abs(swDx) > th || fast)) {
                                    val dir = if (swDx < 0f) 1 else -1   /* +1 = 往左拖 ⇒ 下一栏 */
                                    val i = SET_PAGES.indexOfFirst { it.k == tab }
                                    val j = i + dir
                                    if (j in SET_PAGES.indices) {
                                        /* 分两拍，别压在同一帧：
                                           ① 先滑到邻栏正中（此刻主体在屏外一格）；
                                           ② 到位后**先换主体**（新栏在屏外开始组合，看不见），
                                              等两三帧组合完，再把轨道归位。
                                           ⛔ 原来「换主体 + 归位」同拍 ⇒ 新栏组合那一帧会闪一下上一页
                                              （「切到下一页之后会直接闪一下上一页才恢复」）。 */
                                        glideTo(swDx, -dir * contentW, 200) {
                                            fromSwipe = true
                                            Session.settingsTab = SET_PAGES[j].k
                                            if (!UiMotion.reduced) kotlinx.coroutines.delay(48)
                                            swDx = 0f
                                        }
                                    } else {
                                        glideTo(swDx, 0f, 220) { swiping = false }
                                    }
                                } else {
                                    glideTo(swDx, 0f, 220) { swiping = false }
                                }
                            },
                            onDragCancel = {
                                if (edgeDx > 0f) {
                                    glideEdge(0f, 200) {
                                        edgeDx = 0f
                                        fromEdge = false
                                        swiping = false
                                    }
                                } else {
                                    glideTo(swDx, 0f, 220) { swiping = false }
                                }
                            },
                            onHorizontalDrag = { change, amount ->
                                /* 攒速度（px/s）：轻扫判定用 */
                                val tNow = change.uptimeMillis
                                if (lastMs > 0L && tNow > lastMs) {
                                    val inst = amount * 1000f / (tNow - lastMs).toFloat()
                                    swipeVel = swipeVel * 0.6f + inst * 0.4f
                                }
                                lastMs = tNow
                                /* 第一次移动定起手点：落在左边缘 ⇒ 这轮是「退出设置」而不是切栏 */
                                if (edgeFirst) {
                                    edgeFirst = false
                                    edgeStartX = change.position.x
                                    fromEdge = edgeDx > 0f || (edgeStartX <= edgeBandPx && amount > 0f)
                                }
                                if (fromEdge) {
                                    // 从边缘拉开后可以原路推回，全程只移动设置层，不再误切下一栏。
                                    edgeDx = (edgeDx + amount).coerceIn(0f, contentW.coerceAtLeast(edgeClosePx))
                                    return@detectHorizontalDragGestures
                                }
                                if (contentW <= 0f) return@detectHorizontalDragGestures
                                val next = swDx + amount
                                /* 到头（第一栏再往右 / 最后一栏再往左）按阻尼折算，最多让出 18% 宽 */
                                val i = SET_PAGES.indexOfFirst { it.k == tab }
                                val atStart = i <= 0 && next > 0f
                                val atEnd = i >= SET_PAGES.size - 1 && next < 0f
                                swDx = if (atStart || atEnd) {
                                    val lim = contentW * 0.18f
                                    val s = if (next < 0f) -1f else 1f
                                    s * lim * (1f - 1f / (1f + kotlin.math.abs(next) / (lim * 2.2f)))
                                } else next
                            },
                        )
                    }
            ) {
                key(tab) { SetPageBody(tab) }
            }
        }
    }
}

/* 设置里的一栏（六选一）。三格轨道里当前栏与左右邻栏都调它 */
@Composable
private fun SetPageBody(k: String) {
    when (k) {
        "llm" -> LlmPage()
        "skin" -> SkinPage()
        "data" -> DataPage()
        "about" -> AboutPage()
        "faq" -> FaqPage()
        "note" -> NotePage()
    }
}

/* ---------------- 下面这些小件各栏共用 ---------------- */

@Composable
internal fun SetSecTitle(t: String, top: Int = 4) {
    Text_(
        text = t,
        fontSize = 12.5f,
        lineHeight = 20f,
        weight = 500,
        modifier = Modifier.padding(top = top.dp, bottom = 6.dp),
    )
}

@Composable
internal fun SetLead(t: String) {
    Text_(text = t, fontSize = 11.5f, lineHeight = 19f, color = KY_DIM2)
    Spacer(modifier = Modifier.height(12.dp))
}

@Composable
internal fun SetHint(t: String) {
    Text_(
        text = t,
        fontSize = 11f,
        lineHeight = 18f,
        color = KY_DIM2,
        modifier = Modifier.padding(top = 6.dp),
    )
}

@Composable
internal fun SetLabel(t: String) {
    Text_(
        text = t,
        fontSize = 11.5f,
        lineHeight = 18f,
        color = KY_DIM2,
        modifier = Modifier.padding(bottom = 5.dp),
    )
}

@Composable
internal fun SetField(value: String, onChange: (String) -> Unit, hint: String = "", ph: String = "", placeholderColor: Color = KY_DIM2) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(42.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(veil(0.55f))
            .border(Skin.borderW, KY_CARD_LINE, RoundedCornerShape(10.dp))
            .padding(horizontal = 12.dp, vertical = 9.dp)
    ) {
        /* 占位文字得自己画：Kuikly 的 BasicTextField 没有 placeholder 参数。
           ★ 此前报「输入框里的字显示不全」：框高固定 42 - 上下各 9 = 内容只有 24dp，
            占位字一换行就被 .clip() 切掉第二行（截图上是「复盘要用它」的「它」只露上半截）。
            口径＝任何时候都只显示一行 ⇒ 占位字 maxLines=1、输入本身 singleLine=true。 */
        if (value.isEmpty() && ph.isNotEmpty()) {
            Text_(
                text = ph,
                fontSize = 13f,
                lineHeight = 20f,
                color = placeholderColor,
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

/* 设置/记录里所有小按钮共用这一个：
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
            !enabled -> 0.06f
            primary -> 0f
            press -> if (danger) 0.75f else 0.22f
            else -> if (danger) 0.55f else 0.12f
        },
        tween(150, easing = KY_EASE_OUT)
    )
    val shape = RoundedCornerShape(Skin.rPill)
    val bru = Skin.cur == "bru"
    /* 卡通：实黑粗边（早期版本 .go/.tbtn 都是 2px 黑边 + 800 字重），其它皮肤维持原来的淡描边 */
    val lineColor = if (bru) Skin.def.ink else Color(base.red, base.green, base.blue, lineA)
    val fillColor = if (bru) Color(base.red, base.green, base.blue, if (fillA > 0f) fillA else 0f) else Color(base.red, base.green, base.blue, fillA)
    /* ★
       1.2dp 的 accent 描边（0.55，按下 0.85）+ accent 字 → 深浅皮肤都自带对比。 */
    val solidPrimary = primary && !bru
    Box(
        modifier = Modifier
            .height(if (small) 30.dp else 34.dp)
            .clip(shape)
            .then(
                when {
                    solidPrimary -> Modifier
                        .glassMaterial(shape, control = true, pressed = if (press && enabled) 1f else 0f)
                        .border(1.2.dp, Skin.def.accent.copy(alpha = if (press && enabled) 0.85f else 0.55f), shape)
                    danger || bru -> Modifier.background(fillColor).border(Skin.borderW, lineColor, shape)
                    else -> Modifier.glassMaterial(shape, control = true, pressed = if (press && enabled) 1f else 0f)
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
            weight = if (bru) 700 else 500,
            letterSpacing = 0.4f,
            color = when {
                !enabled -> KY_DIM
                primary -> if (bru) Skin.def.onAccent else Skin.def.accent
                danger -> KY_DANGER
                else -> KY_DIM
            },
        )
    }
}
