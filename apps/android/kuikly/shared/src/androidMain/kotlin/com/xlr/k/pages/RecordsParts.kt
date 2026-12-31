package com.xlr.k.pages


import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.spring
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.gestures.awaitEachGesture
import com.tencent.kuikly.compose.foundation.gestures.awaitFirstDown
import com.tencent.kuikly.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import com.tencent.kuikly.compose.foundation.gestures.detectHorizontalDragGestures
import com.tencent.kuikly.compose.foundation.gestures.horizontalDrag
import com.tencent.kuikly.compose.foundation.gestures.detectTapGestures
import com.tencent.kuikly.compose.foundation.layout.Arrangement
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxHeight
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.offset
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.lazy.LazyColumn
import com.tencent.kuikly.compose.foundation.lazy.rememberLazyListState
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.foundation.shape.CircleShape
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.text.BasicTextField
import com.tencent.kuikly.compose.ui.semantics.Role
import com.tencent.kuikly.compose.ui.semantics.onClick
import com.tencent.kuikly.compose.ui.semantics.role
import com.tencent.kuikly.compose.ui.semantics.semantics
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.draw.clipToBounds
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.Path
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.drawscope.Stroke
import com.tencent.kuikly.compose.ui.unit.Dp
import com.tencent.kuikly.compose.ui.graphics.SolidColor
import com.tencent.kuikly.compose.ui.graphics.StrokeCap
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.input.pointer.pointerInput
import com.tencent.kuikly.compose.ui.layout.onGloballyPositioned
import com.tencent.kuikly.compose.ui.platform.LocalDensity
import com.tencent.kuikly.compose.ui.text.TextStyle
import com.tencent.kuikly.compose.ui.text.style.TextAlign
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.ui.unit.sp
import com.xlr.k.judge.Rec
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.datetime.toLocalDateTime

/* 记录（旧 apps/mobile-web/src/components/Records.jsx + 2026-10-28 参照图）
   左侧抽屉：搜索框 → 页签「卦例 / 准则」→ 按天分组列表（所问 · ⋮）→ 回收站胶囊 → 设置。
   · 点一条 = 打开**详情**（早期版本 `Detail`：‹ 返回列表 / 所问 / 背景 / 起卦 / 当时的断辞 / 准不准·实际情况）
   · ⋮ = 贴行浮出菜单（早期版本 sheetActs：看这一卦 / 应验 / 没应验 / 删）
   · 列表左右滑切页；删除保留在 ⋮ / 长按菜单内
   ⚠ 还没搬：复制断辞、接着问、复盘（标「没应验」→ 模型说错在哪 → 写入准则）、准则列表、导出导入。 */

/** 记录抽屉的开关缓动（点开/点关走这里；手指拖时由手势直接写 Session.recProg，跟手）。
 *  非线性：开 = easeOutCubic（起手就给出去大半），关 = easeInCubic（先慢后快收回）。 */
internal object RecDrawer {
    private var job: kotlinx.coroutines.Job? = null
    var trashOpen by mutableStateOf(false)
        private set
    var selecting by mutableStateOf(false)
        private set
    var selectedIds by mutableStateOf(setOf<String>())
        private set

    fun enterSelect(initialId: String? = null) {
        selecting = true
        selectedIds = if (initialId.isNullOrBlank()) emptySet() else setOf(initialId)
    }

    fun exitSelect() {
        selecting = false
        selectedIds = emptySet()
    }

    fun toggleSelect(id: String) {
        if (id.isBlank()) return
        selectedIds = if (id in selectedIds) selectedIds - id else selectedIds + id
    }

    fun setSelected(ids: Set<String>) {
        selectedIds = ids
    }

    fun openTrash() {
        exitSelect()
        trashOpen = true
    }

    fun leaveTrash() {
        trashOpen = false
    }

    fun handleTrashBack(): Boolean {
        if (selecting) {
            exitSelect()
            return true
        }
        if (!trashOpen) return false
        leaveTrash()
        return true
    }

    fun anim(scope: kotlinx.coroutines.CoroutineScope, target: Float) {
        job?.cancel()
        if (target > 0.5f && Session.recProg < 0.05f) {
            /* 从 0 打开（点顶栏菜单图标那条路）：先抓当前首页做毛玻璃模糊底，再震动并展开 */
            Platform.captureDrawerBackdrop?.invoke()
            Platform.haptic?.invoke(2)
        }
        if (target > 0.5f) Session.recordsOpen = true
        job = scope.launch {
            val from = Session.recProg
            if (UiMotion.reduced || kotlin.math.abs(target - from) < 0.002f) {
                Session.recProg = target
                Session.recordsOpen = target > 0.5f
                if (target <= 0.5f) {
                    exitSelect()
                    leaveTrash()
                }
                return@launch
            }
            val spec = if (target > from) {
                spring(dampingRatio = 0.88f, stiffness = 360f, visibilityThreshold = 0.001f)
            } else {
                spring(dampingRatio = 1.0f, stiffness = 460f, visibilityThreshold = 0.001f)
            }
            val a = Animatable(from)
            a.animateTo(target, spec) {
                if (!Session.recDragging) {
                    Session.recProg = value.coerceIn(0f, 1f)
                }
            }
            if (!Session.recDragging) {
                Session.recProg = target
                Session.recordsOpen = target > 0.5f
                if (target <= 0.5f) {
                    exitSelect()
                    leaveTrash()
                }
            }
        }
    }

    var pendingDetailId by mutableStateOf("")

    fun open(scope: kotlinx.coroutines.CoroutineScope) = anim(scope, 1f)
    fun close(scope: kotlinx.coroutines.CoroutineScope) = anim(scope, 0f)
}

@Composable
internal fun RecordsOverlay() {
    val active by remember {
        androidx.compose.runtime.derivedStateOf { Session.recordsOpen || Session.recProg > 0.001f }
    }
    var blurToken by remember { mutableStateOf(0) }
    LaunchedEffect(active) {
        Platform.drawerOwnsIme = active
        if (active) {
            if (Session.recProg < 0.08f) {
                Platform.captureDrawerBackdrop?.invoke()
            }
            blurToken++
        }
    }
    if (!active) return
    RecordsOverlayContent(blurToken = blurToken)
}

/** 薄壳 1：只订阅 Session.recProg 画遮暗层，避免抽屉滑行每帧重组内部列表。 */
@Composable
private fun DrawerBackdropShell(onClose: () -> Unit) {
    val recProgSafe = Session.recProg.coerceIn(0f, 1f)
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0.07f, 0.06f, 0.05f, (0.10f * recProgSafe).coerceIn(0f, 1f)))
            .tapSwallow { onClose() }
    )
}

/** 薄壳 2：只订阅 Session.recProg 负责抽屉面板平移动画，底层铺全版本毛玻璃模糊图 + 半透晶面，content 滑行期间零重组。 */
@Composable
private fun com.tencent.kuikly.compose.foundation.layout.BoxScope.DrawerSlideShell(
    panelW: Float,
    blurToken: Int,
    onPanelWidth: (Float) -> Unit,
    onTapPanel: () -> Unit,
    content: @Composable com.tencent.kuikly.compose.foundation.layout.BoxScope.() -> Unit,
) {
    val recProgSafe = Session.recProg.coerceIn(0f, 1f)
    val drawerShape = RoundedCornerShape(topEnd = 26.dp, bottomEnd = 26.dp)
    Box(
        modifier = Modifier
            .fillMaxWidth(0.82f)
            .fillMaxHeight()
            .align(Alignment.CenterStart)
            .onGloballyPositioned { onPanelWidth(it.size.width.toFloat()) }
            .graphicsLayer { translationX = -panelW * (1f - recProgSafe) }
            .clip(drawerShape)
            /* ⚠ 面板自己吃掉空白处的点击：否则会穿透到后面那层（点了就关抽屉/跳回主界面）。 */
            .tapSwallow { onTapPanel() },
    ) {
        DrawerBlurBackdrop(token = blurToken)
        Box(modifier = Modifier.fillMaxSize().glassMaterial(drawerShape, drawer = true))
        Box(modifier = Modifier.fillMaxSize(), content = content)
    }
}

@Composable
private fun RecordsOverlayContent(blurToken: Int) {

    var ver by remember { mutableStateOf(0) }
    var settledPage by remember { mutableStateOf(0) }
    var pagerPosition by remember { mutableStateOf(0f) }
    var pagerSettling by remember { mutableStateOf(false) }
    var pagerJob by remember { mutableStateOf<Job?>(null) }
    val pagerAnimation = remember { Animatable(0f) }
    // Kuikly requires the animated value to be read in composition, not only in graphicsLayer.
    val pageFrame = if (pagerSettling) pagerAnimation.value else pagerPosition
    var q by remember { mutableStateOf("") }
    var detailId by remember { mutableStateOf("") }
    /* 准则详情（跟记录一样：列表只出关键句，点进去看结论/依据/来源） */
    var ruleId by remember { mutableStateOf("") }
    val trashOpen = RecDrawer.trashOpen
    val selecting = RecDrawer.selecting
    val selectedIds = RecDrawer.selectedIds
    val caseList = rememberLazyListState()
    val ruleList = rememberLazyListState()
    var menuId by remember { mutableStateOf("") }
    var removingRecId by remember { mutableStateOf("") }
    var menuX by remember { mutableStateOf(0f) }      /* 锚点（根坐标 px） */
    var menuY by remember { mutableStateOf(0f) }
    var menuDots by remember { mutableStateOf(false) } /* true = 从 ⋮ 打开，菜单右沿对齐它 */
    var canvasW by remember { mutableStateOf(0f) }
    var canvasH by remember { mutableStateOf(0f) }
    var panelW by remember { mutableStateOf(0f) }
    val dens = LocalDensity.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val reducedMotion = UiMotion.reduced
    val easedTrash by animateFloatAsState(
        targetValue = if (trashOpen) 1f else 0f,
        animationSpec = tween(if (reducedMotion) 0 else 244, easing = KY_EASE_OUT),
    )
    val trashFrame = if (reducedMotion) { if (trashOpen) 1f else 0f } else easedTrash
    val trashMoving = if (trashOpen) trashFrame < .999f else trashFrame > .001f
    val drawerWidth = panelW
    val skipPagerAnimation by rememberUpdatedState(reducedMotion)

    fun settlePage(page: Int, fromTap: Boolean = false) {
        val from = if (pagerSettling) pagerAnimation.value else pagerPosition
        pagerJob?.cancel()
        menuId = ""
        if (fromTap && page != settledPage) Platform.haptic?.invoke(0)
        if (page != 0 && RecDrawer.selecting) RecDrawer.exitSelect()
        pagerPosition = from
        fun commit() {
            val previousPage = settledPage
            settledPage = page
            pagerPosition = page.toFloat()
            if (page != previousPage) {
                if (page == 0) ruleId = "" else detailId = ""
            }
            pagerSettling = false
        }
        if (skipPagerAnimation || panelW <= 0f || kotlin.math.abs(from - page) < 0.001f) {
            commit()
            return
        }
        pagerJob = scope.launch {
            pagerAnimation.snapTo(from)
            pagerSettling = true
            pagerAnimation.animateTo(
                page.toFloat(),
                spring(dampingRatio = 0.84f, stiffness = 420f, visibilityThreshold = 0.002f),
            )
            commit()
        }
    }

    val (all, dead) = remember(ver, Session.recordsOpen, RecStore.caseRevision) {
        val (live, deleted) = RecStore.loadRaw().partition { it["deleted"].isNullOrEmpty() }
        live.asReversed() to deleted
    }
    val rules = remember(ver, Session.recordsOpen, RecStore.ruleRevision) { RecStore.loadRules() }
    val rows = remember(all, q) {
        val keyword = q.trim()
        if (keyword.isEmpty()) all else all.filter { r ->
            ((r["q"] ?: "") + (r["duanci"] ?: "")).contains(keyword, ignoreCase = true)
        }
    }
    LaunchedEffect(Session.recordsOpen, RecDrawer.pendingDetailId, all) {
        val target = RecDrawer.pendingDetailId
        if (Session.recordsOpen && target.isNotEmpty()) {
            RecDrawer.pendingDetailId = ""
            if (settledPage != 0) settlePage(0, fromTap = false)
            detailId = if (all.any { it["id"] == target }) target else all.firstOrNull()?.get("id").orEmpty()
        }
    }
    LaunchedEffect(all, selecting) {
        if (selecting) {
            val valid = all.mapNotNull { it["id"]?.takeIf { s -> s.isNotBlank() } }.toSet()
            val kept = selectedIds.intersect(valid)
            if (kept.size != selectedIds.size) RecDrawer.setSelected(kept)
            if (all.isEmpty()) RecDrawer.exitSelect()
        }
    }
    val detail = if (detailId.isBlank()) null else rows.firstOrNull { it["id"] == detailId }
    val ruleDetail = if (ruleId.isBlank()) null else rules.firstOrNull { it["id"] == ruleId }
    val inDetail = detail != null || ruleDetail != null
    var lastDetail by remember { mutableStateOf<Rec?>(null) }
    var lastRuleDetail by remember { mutableStateOf<Rec?>(null) }
    if (detail != null) {
        lastDetail = detail
        lastRuleDetail = null
    } else if (ruleDetail != null) {
        lastRuleDetail = ruleDetail
        lastDetail = null
    }
    val easedDetail by animateFloatAsState(
        targetValue = if (inDetail) 1f else 0f,
        animationSpec = if (reducedMotion) tween(0) else spring(dampingRatio = 0.92f, stiffness = 380f, visibilityThreshold = 0.002f),
    )
    val detailFrame = (if (reducedMotion) { if (inDetail) 1f else 0f } else easedDetail).coerceIn(0f, 1f)
    val detailVisible = inDetail || detailFrame > 0.002f
    val shownDetail = detail ?: if (detailVisible) lastDetail else null
    val shownRule = ruleDetail ?: if (detailVisible && shownDetail == null) lastRuleDetail else null
    val canPageByGesture by rememberUpdatedState(
        !trashOpen && !trashMoving && !selecting && !RecallScreen.open && !CardSelection.active && menuId.isEmpty() &&
            !detailVisible && (pagerSettling || !inDetail),
    )

    LaunchedEffect(caseList.isScrollInProgress, ruleList.isScrollInProgress) {
        if (caseList.isScrollInProgress || ruleList.isScrollInProgress) {
            dismissIme()
        }
    }

    Box(modifier = Modifier.fillMaxSize().onGloballyPositioned {
        canvasW = it.size.width.toFloat()
        canvasH = it.size.height.toFloat()
    }) {
        /* 右边露出主界面那条：点一下收抽屉并收起键盘 */
        DrawerBackdropShell(
            onClose = {
                dismissIme()
                RecDrawer.close(scope)
            },
        )
        DrawerSlideShell(
            panelW = panelW,
            blurToken = blurToken,
            onPanelWidth = { w -> if (kotlin.math.abs(w - panelW) > 0.5f) panelW = w },
            onTapPanel = {
                menuId = ""
                dismissIme()
            },
        ) {
            val drawerImeTargetDp = with(dens) {
                if (Platform.imeVisible) Platform.imePadPx.toFloat().toDp().value else 0f
            }
            val drawerImeDp by animateFloatAsState(
                targetValue = drawerImeTargetDp,
                animationSpec = tween(if (reducedMotion) 0 else 220, easing = KY_EASE_IO),
            )
            // 输入法高度已经包含底栏，取两者中更大的一个，避免重复抬升。
            val bottom = maxOf(SystemBarSpace.bottom, drawerImeDp)
            Box(modifier = Modifier.fillMaxSize().padding(bottom = bottom.dp).clipToBounds()) {
                Column(
                    modifier = Modifier.fillMaxSize().graphicsLayer {
                        translationX = -trashFrame * drawerWidth - detailFrame * drawerWidth * 0.24f
                        alpha = (if (trashFrame >= 1f || detailFrame >= 0.999f) 0f else (1f - 0.35f * detailFrame)).coerceIn(0f, 1f)
                    },
                ) {
                    /* 搜索框 */
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = (SystemBarSpace.top + 10f).dp, bottom = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                            val searchShape = RoundedCornerShape(22.dp)
                            Row(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(44.dp)
                                    .clip(searchShape)
                                    .background(KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f), searchShape)
                                    .border(0.6.dp, KY_LINE.copy(alpha = KY_LINE.alpha * 0.70f), searchShape)
                                    .padding(start = 15.dp, end = if (q.isEmpty()) 15.dp else 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                SearchGlyph()
                                Spacer(modifier = Modifier.width(9.dp))
                                Box(modifier = Modifier.weight(1f).height(22.dp)) {
                                    if (q.isEmpty()) {
                                        Text_(text = "搜索卦例内容…", fontSize = 15f, lineHeight = 22f, color = KY_DIM2)
                                    }
                                    BasicTextField(
                                        value = q,
                                        onValueChange = { q = it },
                                        enabled = !detailVisible && !trashOpen,
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth(),
                                        textStyle = TextStyle(fontSize = 15f.sp, lineHeight = 22f.sp, color = KY_INK),
                                        cursorBrush = SolidColor(KY_INK),
                                    )
                                }
                                if (q.isNotEmpty()) {
                                    Box(
                                        modifier = Modifier
                                            .size(36.dp)
                                            .clip(CircleShape)
                                            .tapNoIndication { q = "" },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        RecordDrawerGlyph("close")
                                    }
                                }
                            }
                        }
                    val frame = pageFrame
                    val viewport = panelW
                    Column(
                        modifier = Modifier.weight(1f).fillMaxWidth().pointerInput(Unit) {
                            // Claim only a horizontal swipe on the list/tab region. A vertical list scroll,
                            // long-press menu or native text selection keeps its original priority.
                            awaitEachGesture {
                                val down = awaitFirstDown(requireUnconsumed = false)
                                if (!canPageByGesture || panelW <= 0f) return@awaitEachGesture
                                var overSlop = 0f
                                val start = awaitHorizontalTouchSlopOrCancellation(down.id) { change, over ->
                                    if (canPageByGesture) {
                                        overSlop = over
                                        change.consume()
                                    }
                                } ?: return@awaitEachGesture
                                val w = panelW
                                val origin = if (pagerSettling) pagerAnimation.value else pagerPosition
                                pagerJob?.cancel()
                                pagerSettling = false
                                menuId = ""
                                val firstDx = if (start.id == down.id) start.position.x - down.position.x else overSlop
                                // Include the first move after slop recognition; thereafter each pixel maps
                                // to exactly one pixel of content travel until the physical end of the track.
                                var totalDx = firstDx
                                pagerPosition = (origin - totalDx / w).coerceIn(0f, 1f)
                                var lastMs = start.uptimeMillis
                                var velocity = if (lastMs > down.uptimeMillis) {
                                    firstDx * 1000f / (lastMs - down.uptimeMillis)
                                } else 0f
                                val completed = horizontalDrag(start.id) { change ->
                                    val delta = change.position.x - change.previousPosition.x
                                    val nextMs = change.uptimeMillis
                                    if (nextMs > lastMs) {
                                        val speed = delta * 1000f / (nextMs - lastMs)
                                        velocity = velocity * .45f + speed * .55f
                                    }
                                    lastMs = nextMs
                                    totalDx += delta
                                    pagerPosition = (origin - totalDx / w).coerceIn(0f, 1f)
                                    change.consume()
                                }
                                if (!completed) {
                                    settlePage(settledPage)
                                } else {
                                    val minimumFling = 600.dp.toPx()
                                    val minimumDistance = 14.dp.toPx()
                                    val upMs = currentEvent.changes.maxOfOrNull { it.uptimeMillis } ?: lastMs
                                    val fling = upMs - lastMs <= 110L && kotlin.math.abs(velocity) > minimumFling &&
                                        kotlin.math.abs(totalDx) > minimumDistance && velocity * totalDx > 0f
                                    val shift = pagerPosition - origin
                                    val next = when {
                                        kotlin.math.abs(shift) > .24f || fling -> if (totalDx < 0f) 1 else 0
                                        else -> if (origin >= .5f) 1 else 0
                                    }
                                    settlePage(next)
                                }
                            }
                        },
                    ) {
                        RecordPagerTabs(
                            ruleCount = rules.size,
                            position = frame,
                            onTab = { page -> settlePage(page, fromTap = true) },
                        )
                        Spacer(modifier = Modifier.height(10.dp))
                        Box(modifier = Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
                            Box(
                                modifier = Modifier.fillMaxSize().graphicsLayer {
                                    translationX = -frame * viewport
                                    alpha = if (viewport > 0f || settledPage == 0) 1f else 0f
                                },
                            ) {
                                when {
                                    rows.isEmpty() && q.isBlank() -> DrawerEmpty(
                                        "还没有卦例", "起卦后，卦例会自动记在这里。"
                                    )
                                    rows.isEmpty() -> DrawerEmpty(
                                        "没找到匹配的卦例", "换个关键词，或查看全部卦例。", "清除搜索"
                                    ) { q = "" }

                                    else -> LazyColumn(state = caseList, modifier = Modifier.fillMaxSize()) {
                                        var lastDay: String? = null
                                        var headerIdx = 0
                                        rows.forEachIndexed { index, r ->
                                            val id = r["id"].orEmpty()
                                            val day = (r["t"] ?: "").take(10)
                                            val nextSameDay = index + 1 < rows.size && (rows[index + 1]["t"] ?: "").take(10) == day
                                            if (day != lastDay) {
                                                lastDay = day
                                                val isFirstHeader = headerIdx == 0
                                                headerIdx++
                                                item(key = "d-$index-$day") {
                                                    DayHeader(
                                                        day = day,
                                                        isFirst = isFirstHeader,
                                                        showSelectEntry = isFirstHeader,
                                                        selecting = selecting,
                                                        onToggleSelect = {
                                                            Platform.haptic?.invoke(1)
                                                            if (selecting) RecDrawer.exitSelect() else RecDrawer.enterSelect()
                                                        },
                                                    )
                                                }
                                            }
                                            item(key = "r-" + id.ifBlank { "missing-$index" }) {
                                                val isRemoving = id.isNotBlank() && removingRecId == id
                                                val exitP by animateFloatAsState(
                                                    targetValue = if (isRemoving) 1f else 0f,
                                                    animationSpec = tween(if (reducedMotion) 0 else 210, easing = KY_EASE_OUT),
                                                )
                                                val exitNow = exitP
                                                Box(
                                                    modifier = Modifier.graphicsLayer {
                                                        alpha = 1f - exitNow
                                                        translationX = -26f * exitNow * density
                                                        scaleX = 1f - 0.04f * exitNow
                                                        scaleY = 1f - 0.04f * exitNow
                                                    }
                                                ) {
                                                    RecRow(
                                                        r = r,
                                                        selecting = selecting,
                                                        selected = id.isNotBlank() && id in selectedIds,
                                                        showDivider = nextSameDay,
                                                        onToggleSelect = {
                                                            if (id.isNotBlank()) {
                                                                Platform.haptic?.invoke(1)
                                                                RecDrawer.toggleSelect(id)
                                                            }
                                                        },
                                                        onOpen = { detailId = id },
                                                        onMenu = { mx, my, rx, ry, rw, rh ->
                                                            /* 长按记录：重档震动 + 原位浮起胶囊 + Android 12+ GPU 背景微模糊 + 原生菜单 */
                                                            Platform.haptic?.invoke(2)
                                                            val showPopup = Platform.showPopupMenu
                                                            if (showPopup != null) {
                                                                val hasModel = r["ans"] == "model"
                                                                val entries = buildList {
                                                                    add("看这一卦" to false)
                                                                    add("应验" to false)
                                                                    add("没应验" to false)
                                                                    if (hasModel) add("接着问" to false)
                                                                    add("复制断辞" to false)
                                                                    add("多选" to false)
                                                                    add("删除" to true)
                                                                }
                                                                val d = Skin.def
                                                                val bgCol = d.surface.copy(alpha = 0.97f).toArgbInt()
                                                                val inkCol = d.ink.toArgbInt()
                                                                val accentCol = d.accent.toArgbInt()
                                                                val dangerCol = KY_DANGER.toArgbInt()
                                                                val borderCol = (if (d.dark) d.ink.copy(alpha = 0.22f) else d.line2.copy(alpha = 0.55f)).toArgbInt()
                                                                val divCol = d.line.copy(alpha = d.line.alpha * 0.70f).toArgbInt()
                                                                showPopup(
                                                                    mx, my, rx, ry, rw, rh,
                                                                    recordQuestion(r), r["fb"] == "对",
                                                                    entries, bgCol, inkCol, accentCol, dangerCol, borderCol, divCol,
                                                                ) { idx ->
                                                                    val picked = entries.getOrNull(idx)?.first ?: return@showPopup
                                                                    when (picked) {
                                                                        "看这一卦", "接着问" -> detailId = id
                                                                        "应验" -> { RecStore.setFb(id, "对"); ver++ }
                                                                        "没应验" -> { RecStore.setFb(id, "错"); ver++ }
                                                                        "复制断辞" -> {
                                                                            val du = r["duanci"] ?: ""
                                                                            if (du.isNotEmpty()) Platform.copy?.invoke(plainDuanci(du))
                                                                            Session.say(if (du.isEmpty()) "这一卦没出过断辞。" else "断辞已复制。")
                                                                        }
                                                                        "多选" -> RecDrawer.enterSelect(id)
                                                                        "删除" -> {
                                                                            if (id.isEmpty()) return@showPopup
                                                                            if (reducedMotion) {
                                                                                RecStore.del(id); ver++
                                                                            } else {
                                                                                removingRecId = id
                                                                                scope.launch {
                                                                                    kotlinx.coroutines.delay(215)
                                                                                    RecStore.del(id)
                                                                                    removingRecId = ""
                                                                                    ver++
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        },
                                                    )
                                                }
                                            }
                                        }
                                        item { Spacer(modifier = Modifier.height(14.dp)) }
                                    }
                                }
                            }
                            Box(
                                modifier = Modifier.fillMaxSize().graphicsLayer {
                                    translationX = (1f - frame) * viewport
                                    alpha = if (viewport > 0f || settledPage == 1) 1f else 0f
                                },
                            ) {
                                    if (rules.isEmpty()) {
                                        DrawerEmpty("还没有准则", "只有你确认的复盘，才会写入准则。", "返回卦例") {
                                            settlePage(0, fromTap = true)
                                        }
                                    } else {
                                        /* 列表只出关键句（那条准则本身）——依据、来源都收进详情 */
                                        LazyColumn(state = ruleList, modifier = Modifier.fillMaxSize()) {
                                            item { Spacer(modifier = Modifier.height(6.dp)) }
                                            rules.forEachIndexed { idx, r ->
                                                val hasNext = idx + 1 < rules.size
                                                item(key = "rule-" + (r["id"] ?: idx.toString())) {
                                                    Column(modifier = Modifier.fillMaxWidth()) {
                                                        Column(
                                                            modifier = Modifier
                                                                .fillMaxWidth()
                                                                .padding(horizontal = 8.dp, vertical = 1.dp)
                                                                .recordRowPress(onTap = { ruleId = r["id"] ?: "" })
                                                                .padding(horizontal = 12.dp, vertical = 12.dp),
                                                        ) {
                                                            Text_(
                                                                text = r["rule"].orEmpty().ifBlank { "未填写准则" },
                                                                fontSize = 14.5f,
                                                                lineHeight = 22f,
                                                                weight = 500,
                                                                maxLines = 2,
                                                            )
                                                            Spacer(modifier = Modifier.height(5.dp))
                                                            val gua = r["gua"].orEmpty().trim()
                                                            val at = r["at"].orEmpty().trim()
                                                            val meta = buildString {
                                                                append("第 ")
                                                                append(idx + 1)
                                                                append(" 条")
                                                                if (gua.isNotEmpty()) {
                                                                    append(" · ")
                                                                    append(gua)
                                                                }
                                                                if (at.isNotEmpty()) {
                                                                    append(" · ")
                                                                    append(at)
                                                                }
                                                            }
                                                            Text_(
                                                                text = meta,
                                                                fontSize = 11f,
                                                                lineHeight = 16f,
                                                                color = KY_DIM2,
                                                                maxLines = 1,
                                                            )
                                                        }
                                                        if (hasNext) {
                                                            Box(
                                                                modifier = Modifier
                                                                    .fillMaxWidth()
                                                                    .padding(start = 20.dp, end = 18.dp)
                                                                    .height(0.5.dp)
                                                                    .background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.40f))
                                                            )
                                                        }
                                                    }
                                                }
                                            }
                                            item { Spacer(modifier = Modifier.height(14.dp)) }
                                        }
                                    }
                            }
                        }
                    }

                    /* 底栏：多选态切批量操作栏；平时为回收站胶囊 + 居中设置 */
                    if (!(settledPage == 0 && detail != null)) {
                        Column(
                            modifier = Modifier.fillMaxWidth().pointerInput(Unit) {
                                // The footer is outside the pager: only here is a left drag still
                                // the old close-drawer shortcut. System edge Back is untouched.
                                var start = 1f
                                var dx = 0f
                                detectHorizontalDragGestures(
                                    onDragStart = { start = Session.recProg; dx = 0f },
                                    onHorizontalDrag = { _, delta ->
                                        if (panelW <= 0f) return@detectHorizontalDragGestures
                                        dx += delta
                                        if (dx < 0f || Session.recDragging) {
                                            Session.recDragging = true
                                            Session.recProg = (start + dx / panelW).coerceIn(0f, 1f)
                                        }
                                    },
                                    onDragEnd = {
                                        if (Session.recDragging) {
                                            Session.recDragging = false
                                            if (Session.recProg < .68f) RecDrawer.close(scope) else RecDrawer.open(scope)
                                        }
                                    },
                                    onDragCancel = {
                                        if (Session.recDragging) {
                                            Session.recDragging = false
                                            RecDrawer.open(scope)
                                        }
                                    },
                                )
                            },
                        ) {
                            if (!inDetail) {
                                if (selecting && settledPage == 0) {
                                    val visibleIds = rows.mapNotNull { it["id"]?.takeIf { s -> s.isNotBlank() } }.toSet()
                                    val allSelected = visibleIds.isNotEmpty() && visibleIds.all { it in selectedIds }
                                    val validIds = all.mapNotNull { it["id"]?.takeIf { s -> s.isNotBlank() } }.toSet()
                                    val pickedIds = selectedIds.intersect(validIds)
                                    RecordsSelectBar(
                                        selectedCount = pickedIds.size,
                                        allSelected = allSelected,
                                        onToggleAll = {
                                            Platform.haptic?.invoke(1)
                                            if (allSelected) {
                                                RecDrawer.setSelected(selectedIds - visibleIds)
                                            } else {
                                                RecDrawer.setSelected(selectedIds + visibleIds)
                                            }
                                        },
                                        onCancel = {
                                            Platform.haptic?.invoke(1)
                                            RecDrawer.exitSelect()
                                        },
                                        onDelete = {
                                            if (pickedIds.isEmpty()) return@RecordsSelectBar
                                            Platform.haptic?.invoke(2)
                                            RecStore.delMany(pickedIds)
                                            RecDrawer.exitSelect()
                                            ver++
                                        },
                                    )
                                } else {
                                    Row(
                                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        val trashShape = RoundedCornerShape(18.dp)
                                        Row(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(36.dp)
                                                .clip(trashShape)
                                                .background(KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f), trashShape)
                                                .border(0.6.dp, KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f), trashShape)
                                                .pressSpring(scale = 0.97f, haptic = true) {
                                                    menuId = ""
                                                    dismissIme()
                                                    CardSelection.cancel()
                                                    RecDrawer.openTrash()
                                                }
                                                .padding(horizontal = 12.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text_(
                                                text = "回收站 · " + dead.size + " 则",
                                                fontSize = 11.5f,
                                                lineHeight = 18f,
                                                color = KY_DIM2,
                                            )
                                            Spacer(modifier = Modifier.weight(1f))
                                            RecordDrawerGlyph("enter")
                                        }
                                    }
                                    Box(modifier = Modifier.fillMaxWidth().height(0.5.dp).background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f)))
                                    DrawerActions {
                                        menuId = ""
                                        dismissIme()
                                    }
                                }
                            }
                        }
                    }
                }

                if (detailVisible && (shownDetail != null || shownRule != null)) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .graphicsLayer {
                                translationX = (1f - detailFrame) * drawerWidth
                                alpha = if (drawerWidth > 0f || detailFrame >= 1f) {
                                    (0.35f + 0.65f * detailFrame).coerceIn(0f, 1f)
                                } else 0f
                            }
                            .background(KY_SURFACE)
                            .tapSwallow { }
                            .padding(top = (SystemBarSpace.top + 2f).dp),
                    ) {
                        if (shownDetail != null) {
                            RecDetail(
                                r = shownDetail,
                                onChange = { ver++ },
                                onBack = { detailId = "" },
                                onRuleWritten = { detailId = ""; settlePage(1) },
                            )
                        } else if (shownRule != null) {
                            RuleDetail(
                                r = shownRule,
                                onBack = { ruleId = "" },
                                onDel = { RecStore.delRule(shownRule["id"] ?: ""); ruleId = ""; ver++ },
                            )
                        }
                    }
                }

                if (trashOpen || trashFrame > .001f) {
                    Box(
                        modifier = Modifier.fillMaxSize().graphicsLayer {
                            translationX = (1f - trashFrame) * drawerWidth
                            alpha = if (drawerWidth > 0f || trashFrame >= 1f) 1f else 0f
                        }.tapSwallow { },
                    ) {
                        RecordsTrashPage(
                            dead = dead,
                            onBack = { RecDrawer.leaveTrash() },
                            onChanged = { ver++ },
                        )
                    }
                }
                if (trashMoving) Box(modifier = Modifier.fillMaxSize().tapSwallow { })
            }
        }
    }
}

private fun Color.toArgbInt(): Int {
    val a = (alpha.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
    val r = (red.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
    val g = (green.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
    val b = (blue.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
    return (a shl 24) or (r shl 16) or (g shl 8) or b
}

private fun recordQuestion(record: Rec): String =
    record["q"].orEmpty().trim().ifBlank { "未填写所问" }

/** 行平时不铺底；按下浮一层极淡墨晕并伴随克制的微缩手感，松手平滑回弹。 */
@Composable
private fun Modifier.recordRowPress(
    onTap: () -> Unit,
    onLongPress: ((Offset) -> Unit)? = null,
): Modifier {
    var pressed by remember { mutableStateOf(false) }
    val tap = rememberUpdatedState(onTap)
    val long = rememberUpdatedState(onLongPress)
    val tint by animateFloatAsState(
        targetValue = if (pressed) 0.055f else 0f,
        animationSpec = tween(if (pressed) 85 else 150, easing = KY_EASE_OUT),
    )
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.986f else 1f,
        animationSpec = spring(dampingRatio = 0.85f, stiffness = 520f),
    )
    val tintNow = tint
    val scaleNow = if (UiMotion.reduced) 1f else scale
    val shape = RoundedCornerShape(14.dp)
    return graphicsLayer {
        scaleX = scaleNow
        scaleY = scaleNow
    }
        .clip(shape)
        .background(KY_INK.copy(alpha = tintNow))
        .pointerInput(onLongPress != null) {
            detectTapGestures(
                onTap = { tap.value() },
                onLongPress = if (onLongPress == null) null else { point -> long.value?.invoke(point) },
                onPress = {
                    pressed = true
                    try { tryAwaitRelease() } finally { pressed = false }
                },
            )
        }
}

/** 回收站页（与记录栏及 iOS 回收站统一：顶部 ‹ 返回胶囊 + 按日分组 46dp 无框单行 + 还原/彻底删小胶囊 + 底部一键还原/清理双胶囊）。 */
@Composable
private fun RecordsTrashPage(dead: List<Rec>, onBack: () -> Unit, onChanged: () -> Unit) {
    val listState = rememberLazyListState()
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var exitingId by remember { mutableStateOf("") }
    val pillShape = RoundedCornerShape(999.dp)
    val ordered = remember(dead) { dead.asReversed() }

    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = (SystemBarSpace.top + 10f).dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .height(32.dp)
                    .clip(pillShape)
                    .background(KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f), pillShape)
                    .border(0.6.dp, KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f), pillShape)
                    .pressSpring(scale = 0.95f, haptic = true) { onBack() }
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text_(text = "‹ 返回", fontSize = 12.5f, lineHeight = 18f, weight = 500, color = KY_INK)
            }
            Spacer(modifier = Modifier.width(10.dp))
            Text_(text = "回收站", fontSize = 16f, lineHeight = 22f, weight = 500, color = KY_INK)
            Spacer(modifier = Modifier.weight(1f))
            Text_(text = "${dead.size} 则", fontSize = 12.5f, lineHeight = 18f, color = KY_DIM2)
        }

        if (ordered.isEmpty()) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                DrawerEmpty("回收站是空的", "删掉的卦例会先放在这里。")
            }
        } else {
            LazyColumn(state = listState, modifier = Modifier.weight(1f).fillMaxWidth()) {
                var lastDay: String? = null
                var headerIdx = 0
                ordered.forEachIndexed { index, record ->
                    val id = record["id"].orEmpty()
                    val day = (record["t"] ?: "").take(10)
                    if (day != lastDay) {
                        lastDay = day
                        val isFirstHeader = headerIdx == 0
                        headerIdx++
                        item(key = "td-$index-$day") {
                            DayHeader(day = day, isFirst = isFirstHeader, showSelectEntry = false)
                        }
                    }
                    item(key = "trash-$index-$id") {
                        val isExiting = id.isNotBlank() && exitingId == id
                        val exitProgress by animateFloatAsState(
                            targetValue = if (isExiting) 1f else 0f,
                            animationSpec = tween(if (UiMotion.reduced) 0 else 210, easing = KY_EASE_OUT),
                        )
                        val exitNow = exitProgress
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(46.dp)
                                .padding(start = 20.dp, end = 16.dp)
                                .graphicsLayer {
                                    alpha = 1f - exitNow
                                    translationX = -26f * exitNow * density
                                    scaleX = 1f - 0.04f * exitNow
                                    scaleY = 1f - 0.04f * exitNow
                                },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text_(
                                text = recordQuestion(record),
                                fontSize = 15.5f,
                                lineHeight = 22f,
                                weight = 400,
                                maxLines = 1,
                                modifier = Modifier.weight(1f),
                            )
                            if (id.isNotBlank()) {
                                Spacer(modifier = Modifier.width(8.dp))
                                TrashMiniPill(label = "还原", danger = false) {
                                    if (exitingId.isNotEmpty()) return@TrashMiniPill
                                    Platform.haptic?.invoke(1)
                                    exitingId = id
                                    scope.launch {
                                        if (!UiMotion.reduced) kotlinx.coroutines.delay(215)
                                        RecStore.restore(id)
                                        exitingId = ""
                                        onChanged()
                                    }
                                }
                                Spacer(modifier = Modifier.width(6.dp))
                                TrashMiniPill(label = "彻底删", danger = true) {
                                    if (exitingId.isNotEmpty()) return@TrashMiniPill
                                    Platform.haptic?.invoke(2)
                                    exitingId = id
                                    scope.launch {
                                        if (!UiMotion.reduced) kotlinx.coroutines.delay(215)
                                        RecStore.purge(id)
                                        exitingId = ""
                                        onChanged()
                                    }
                                }
                            }
                        }
                    }
                }
                item { Spacer(modifier = Modifier.height(14.dp)) }
            }
        }

        /* 底部一键还原 / 清理双胶囊（与 iOS trashPage 一致） */
        val hasDead = ordered.isNotEmpty()
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            TrashBigPill(
                label = "一键还原",
                danger = false,
                enabled = hasDead,
                modifier = Modifier.weight(1f),
            ) {
                Platform.haptic?.invoke(1)
                RecStore.restoreMany(ordered.mapNotNull { it["id"]?.takeIf(String::isNotBlank) }.toSet())
                onChanged()
            }
            Spacer(modifier = Modifier.width(10.dp))
            TrashBigPill(
                label = "清理",
                danger = true,
                enabled = hasDead,
                modifier = Modifier.weight(1f),
            ) {
                Platform.haptic?.invoke(2)
                RecStore.purgeMany(ordered.mapNotNull { it["id"]?.takeIf(String::isNotBlank) }.toSet())
                onChanged()
            }
        }
    }
}

@Composable
private fun TrashMiniPill(label: String, danger: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(999.dp)
    val bg = if (danger) KY_DANGER.copy(alpha = if (Skin.dark) 0.16f else 0.09f)
    else KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f)
    val bd = if (danger) KY_DANGER.copy(alpha = 0.36f) else KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f)
    Box(
        modifier = Modifier
            .height(44.dp)
            .pressSpring(scale = 0.96f) { onClick() }
            .padding(vertical = 7.dp)
            .clip(shape)
            .background(bg, shape)
            .border(0.6.dp, bd, shape)
            .padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text_(
            text = label,
            fontSize = 11f,
            lineHeight = 16f,
            weight = 500,
            color = if (danger) KY_DANGER else KY_INK,
        )
    }
}

@Composable
private fun TrashBigPill(
    label: String,
    danger: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(999.dp)
    val bg = if (danger && enabled) KY_DANGER.copy(alpha = if (Skin.dark) 0.16f else 0.09f)
    else KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f)
    val bd = if (danger && enabled) KY_DANGER.copy(alpha = 0.38f) else KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f)
    Box(
        modifier = modifier
            .height(42.dp)
            .graphicsLayer { alpha = if (enabled) 1f else 0.56f }
            .clip(shape)
            .background(bg, shape)
            .border(0.6.dp, bd, shape)
            .then(
                if (enabled) Modifier.pressSpring(scale = 0.96f, haptic = false) { onClick() }
                else Modifier
            ),
        contentAlignment = Alignment.Center,
    ) {
        Text_(
            text = label,
            fontSize = 12.5f,
            lineHeight = 18f,
            weight = 500,
            color = if (!enabled) KY_DIM2 else if (danger) KY_DANGER else KY_INK,
        )
    }
}

/** 延用开屏星点与细线，空态不再额外套卡。 */
@Composable
private fun DrawerEmpty(title: String, detail: String, action: String? = null, onAction: () -> Unit = {}) {
    val ink = KY_ACCENT
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(top = 42.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Canvas(modifier = Modifier.width(68.dp).height(34.dp)) {
            val u = size.width / 68f
            val line = Path().apply {
                moveTo(4 * u, 27 * u)
                cubicTo(18 * u, 27 * u, 21 * u, 9 * u, 34 * u, 9 * u)
                cubicTo(47 * u, 9 * u, 50 * u, 19 * u, 64 * u, 19 * u)
            }
            drawPath(line, ink.copy(alpha = .35f), style = Stroke(width = u))
            drawCircle(ink.copy(alpha = .6f), 1.7f * u, Offset(12 * u, 24 * u))
            drawCircle(ink, 2.5f * u, Offset(34 * u, 9 * u))
            drawCircle(ink.copy(alpha = .63f), 1.6f * u, Offset(57 * u, 18 * u))
        }
        Spacer(Modifier.height(10.dp))
        Text_(title, fontSize = 18f, lineHeight = 26f, weight = 600, serif = true, letterSpacing = 1f)
        Spacer(Modifier.height(7.dp))
        Text_(detail, fontSize = 12.5f, lineHeight = 21f, color = KY_DIM, align = TextAlign.Center)
        if (action != null) {
            Spacer(Modifier.height(6.dp))
            Box(modifier = Modifier.height(44.dp).pressSpring { onAction() }.padding(horizontal = 12.dp),
                contentAlignment = Alignment.Center) {
                Text_(action, fontSize = 13f, lineHeight = 20f, color = ink, weight = 500)
            }
        }
    }
}

@Composable
private fun DrawerActions(prepare: () -> Unit) {
    val center = com.tencent.kuikly.compose.foundation.layout.Arrangement.Center
    val recall = {
        prepare()
        RecallScreen.enterFromDrawer()
    }
    val settings = {
        prepare()
        Session.openSettings()
    }
    Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).height(48.dp)
                .semantics(mergeDescendants = true) { role = Role.Button; onClick { recall(); true } }
                .pressSpring(scale = 0.98f, haptic = true, onTap = recall),
            horizontalArrangement = center, verticalAlignment = Alignment.CenterVertically,
        ) {
            RecordDrawerGlyph("recall")
            Spacer(Modifier.width(6.dp))
            Text_("回观", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
        }
        Box(Modifier.width(1.dp).height(16.dp).background(KY_LINE))
        Row(
            Modifier.weight(1f).height(48.dp)
                .semantics(mergeDescendants = true) { role = Role.Button; onClick { settings(); true } }
                .pressSpring(scale = 0.98f, haptic = true, onTap = settings),
            horizontalArrangement = center, verticalAlignment = Alignment.CenterVertically,
        ) {
            GearIcon(color = KY_DIM, d = 13.dp)
            Spacer(Modifier.width(6.dp))
            Text_("设置", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
            Spacer(Modifier.width(6.dp))
            val ready = remember(Session.settingsOpen) { LlmStore.missing(LlmStore.load()).isEmpty() }
            Box(Modifier.size(6.dp).clip(CircleShape)
                .background(if (ready) KY_OK else Color.Transparent)
                .border(1.dp, if (ready) KY_OK else KY_DIM2, CircleShape))
        }
    }
}

@Composable
private fun RecordDrawerGlyph(kind: String) {
    val ink = KY_DIM
    Canvas(modifier = Modifier.size(16.dp)) {
        fun at(x: Float, y: Float) = Offset(size.width * x, size.height * y)
        fun stroke(a: Offset, b: Offset) = drawLine(ink, a, b, strokeWidth = size.width * .085f, cap = StrokeCap.Round)
        if (kind == "recall") {
            stroke(at(.16f, .83f), at(.84f, .83f))
            stroke(at(.24f, .62f), at(.24f, .44f))
            stroke(at(.50f, .62f), at(.50f, .16f))
            stroke(at(.76f, .62f), at(.76f, .31f))
        } else if (kind == "close") {
            stroke(at(.25f, .25f), at(.75f, .75f))
            stroke(at(.75f, .25f), at(.25f, .75f))
        } else if (kind == "enter") {
            stroke(at(.39f, .24f), at(.65f, .50f))
            stroke(at(.65f, .50f), at(.39f, .76f))
        }
    }
}

/** 纯净单行无框条目（与 iOS RecRowView 一致）：46dp 高度、单行「所问」、右侧仅在应验时落一枚 5dp 极细微点，无分割线。 */
@Composable
private fun RecRow(
    r: Rec,
    selecting: Boolean = false,
    selected: Boolean = false,
    showDivider: Boolean = false,
    onToggleSelect: () -> Unit = {},
    onOpen: () -> Unit,
    onMenu: (Float, Float, Float, Float, Float, Float) -> Unit,
) {
    var rowAt by remember { mutableStateOf(Offset.Zero) }
    var rowW by remember { mutableStateOf(0f) }
    var rowH by remember { mutableStateOf(0f) }
    var qAt by remember { mutableStateOf(Offset.Zero) }
    val fb = r["fb"].orEmpty()

    val selectProg by animateFloatAsState(
        targetValue = if (selecting) 1f else 0f,
        animationSpec = spring(dampingRatio = 0.88f, stiffness = 420f, visibilityThreshold = 0.005f),
    )
    val selectNow = selectProg.coerceIn(0f, 1f)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(46.dp)
            .onGloballyPositioned {
                rowAt = it.localToRoot(Offset.Zero)
                rowW = it.size.width.toFloat()
                rowH = it.size.height.toFloat()
            }
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .onGloballyPositioned { qAt = it.localToRoot(Offset.Zero) }
            .recordRowPress(
                onTap = if (selecting) onToggleSelect else onOpen,
                onLongPress = if (selecting) null else { off ->
                    onMenu(qAt.x + off.x, qAt.y + off.y, rowAt.x, rowAt.y, rowW, rowH)
                },
            )
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (selectNow > 0.01f) {
            Box(
                modifier = Modifier
                    .width((30f * selectNow).dp)
                    .graphicsLayer {
                        alpha = selectNow
                        scaleX = 0.72f + 0.28f * selectNow
                        scaleY = 0.72f + 0.28f * selectNow
                    },
                contentAlignment = Alignment.CenterStart,
            ) {
                SelectCheckCircle(selected = selected)
            }
        }
        Text_(
            text = recordQuestion(r),
            fontSize = 15.5f,
            lineHeight = 22f,
            weight = 400,
            maxLines = 1,
            modifier = Modifier.weight(1f),
        )
        if (!selecting && fb == "对") {
            Spacer(modifier = Modifier.width(8.dp))
            Box(
                modifier = Modifier
                    .size(5.dp)
                    .clip(CircleShape)
                    .background(KY_ACCENT.copy(alpha = 0.75f))
            )
        }
    }
}

/* 卦例详情（82% 侧栏专属书卷排版 + 液态玻璃统一体系 + 点空白/滚动/按钮三路收键盘） */
@Composable
private fun RecDetail(r: Rec, onChange: () -> Unit, onBack: () -> Unit, onRuleWritten: () -> Unit = {}) {
    val id = r["id"] ?: ""
    val fb = r["fb"] ?: ""
    val du = r["duanci"] ?: ""
    val guaRaw = r["gua"].orEmpty().trim()
    val guaMain = guaRaw.substringBefore('\u3000').trim().ifEmpty { guaRaw }
    val guaZi = guaRaw.substringAfter('\u3000', "").trim()
    val cat = r["cat"].orEmpty().trim().ifEmpty { "通用" }
    val timeRaw = r["t"].orEmpty().trim()
    val timeShort = if (timeRaw.length >= 16) timeRaw.substring(5, 16).replace("-", "/") else timeRaw
    val metaLine = buildString {
        if (guaZi.isNotEmpty()) append(guaZi)
        if (cat.isNotEmpty()) {
            if (isNotEmpty()) append(" · ")
            append(cat)
        }
        if (timeShort.isNotEmpty()) {
            if (isNotEmpty()) append(" · ")
            append(timeShort)
        }
    }
    var noteDraft by remember(id) { mutableStateOf(r["note"] ?: "") }
    val detailList = rememberLazyListState()
    LaunchedEffect(detailList.isScrollInProgress) {
        if (detailList.isScrollInProgress) dismissIme()
    }

    val pillShape = RoundedCornerShape(999.dp)
    Column(
        modifier = Modifier
            .fillMaxSize()
            .tapSwallow { dismissIme() },
    ) {
        /* 悬浮玻璃顶栏：左 ‹ 返回胶囊；右 复制|删除 双拼胶囊（键盘弹起时附带一键收起） */
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .height(32.dp)
                    .glassMaterial(pillShape, control = true)
                    .pressSpring(scale = 0.95f, haptic = true) {
                        dismissIme()
                        onBack()
                    }
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text_(text = "‹ 返回", fontSize = 12.5f, lineHeight = 18f, weight = 500, color = KY_INK)
            }
            Spacer(modifier = Modifier.weight(1f))
            if (Platform.imeVisible) {
                Box(
                    modifier = Modifier
                        .height(32.dp)
                        .glassMaterial(pillShape, control = true)
                        .pressSpring(scale = 0.95f, haptic = true) { dismissIme() }
                        .padding(horizontal = 11.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text_(text = "收起", fontSize = 12f, lineHeight = 18f, weight = 500, color = KY_ACCENT)
                }
                Spacer(modifier = Modifier.width(8.dp))
            }
            Row(
                modifier = Modifier
                    .height(32.dp)
                    .glassMaterial(pillShape, control = true)
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .size(width = 34.dp, height = 28.dp)
                        .pressSpring(scale = 0.92f, haptic = true) {
                            dismissIme()
                            if (du.isNotEmpty()) Platform.copy?.invoke(plainDuanci(du))
                            Session.say(if (du.isEmpty()) "这一卦没出过断辞。" else "断辞已复制。")
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    DetailCopyGlyph(color = KY_DIM)
                }
                Box(modifier = Modifier.width(0.6.dp).height(13.dp).background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.7f)))
                Box(
                    modifier = Modifier
                        .size(width = 34.dp, height = 28.dp)
                        .pressSpring(scale = 0.92f, haptic = true) {
                            dismissIme()
                            RecStore.del(id)
                            onChange()
                            onBack()
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    DetailTrashGlyph(color = KY_DIM)
                }
            }
        }

        LazyColumn(state = detailList, modifier = Modifier.weight(1f).fillMaxWidth()) {
            item {
                Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
                    SelectableCardText(textKey = listOf(r, Session.recordsOpen)) {
                        Column(modifier = Modifier.fillMaxWidth()) {
                            /* 卷首题头：衬线主标题 + 轻引文背景 + 三宫印记（与全文共享同一条左右边线） */
                            Text_(
                                text = recordQuestion(r),
                                fontSize = 19f,
                                lineHeight = 27f,
                                weight = 600,
                                serif = true,
                                color = KY_INK,
                            )
                            val bg = r["bg"].orEmpty().trim()
                            if (bg.isNotEmpty()) {
                                Spacer(modifier = Modifier.height(10.dp))
                                val quoteShape = RoundedCornerShape(10.dp)
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(quoteShape)
                                        .background(KY_INK.copy(alpha = if (Skin.dark) 0.08f else 0.038f))
                                        .padding(end = 10.dp, top = 8.dp, bottom = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .width(2.5.dp)
                                            .height(30.dp)
                                            .clip(RoundedCornerShape(2.dp))
                                            .background(KY_ACCENT.copy(alpha = 0.72f))
                                    )
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Text_(
                                        text = bg,
                                        fontSize = 12f,
                                        lineHeight = 19.5f,
                                        color = KY_DIM,
                                    )
                                }
                            }

                            /* 三宫印记（无内缩盒子，与标题和断辞严格左对齐，避免侧栏上玻璃叠玻璃） */
                            Spacer(modifier = Modifier.height(12.dp))
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text_(
                                        text = guaMain.ifEmpty { "—" },
                                        fontSize = 16f,
                                        lineHeight = 22f,
                                        weight = 600,
                                        serif = true,
                                        letterSpacing = 0.8f,
                                        color = KY_INK,
                                    )
                                    if (metaLine.isNotEmpty()) {
                                        Spacer(modifier = Modifier.height(3.dp))
                                        Text_(
                                            text = metaLine,
                                            fontSize = 11f,
                                            lineHeight = 16f,
                                            color = KY_DIM2,
                                            maxLines = 1,
                                        )
                                    }
                                }
                                if (fb == "对" || fb == "错") {
                                    Spacer(modifier = Modifier.width(8.dp))
                                    val isOk = fb == "对"
                                    val badgeColor = if (isOk) KY_OK else KY_DANGER
                                    val badgeShape = RoundedCornerShape(999.dp)
                                    Box(
                                        modifier = Modifier
                                            .height(22.dp)
                                            .clip(badgeShape)
                                            .background(badgeColor.copy(alpha = if (Skin.dark) 0.16f else 0.11f))
                                            .border(0.6.dp, badgeColor.copy(alpha = if (Skin.dark) 0.34f else 0.28f), badgeShape)
                                            .padding(horizontal = 8.dp),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text_(
                                            text = if (isOk) "应验" else "未验",
                                            fontSize = 10.5f,
                                            lineHeight = 14f,
                                            weight = 500,
                                            color = badgeColor,
                                        )
                                    }
                                }
                            }

                            /* 断辞阅读区 */
                            Spacer(modifier = Modifier.height(18.dp))
                            DetailSecEyebrow("断辞")
                            Spacer(modifier = Modifier.height(6.dp))
                            if (du.isBlank()) {
                                Text_(text = "这一卦没出过断辞。", fontSize = 11.5f, lineHeight = 19f, color = KY_DIM2)
                            } else {
                                DocView(du, bigFirst = r["ans"] != "model")
                            }

                            /* 追问（有才显示，位于断辞之后、复盘之前） */
                            val th = threadOf(r)
                            if (th.isNotEmpty()) {
                                Spacer(modifier = Modifier.height(20.dp))
                                DetailSecEyebrow("追问（${th.size}）")
                                Spacer(modifier = Modifier.height(8.dp))
                                th.forEach { it2 ->
                                    val qaShape = RoundedCornerShape(12.dp)
                                    Column(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(qaShape)
                                            .background(KY_INK.copy(alpha = if (Skin.dark) 0.07f else 0.032f))
                                            .padding(horizontal = 11.dp, vertical = 9.dp),
                                    ) {
                                        Row(modifier = Modifier.fillMaxWidth()) {
                                            Text_(text = "问 · ", fontSize = 12.5f, lineHeight = 20f, color = KY_ACCENT, weight = 500)
                                            Text_(text = it2.first, fontSize = 12.5f, lineHeight = 20f, weight = 500, color = KY_INK)
                                        }
                                        if (it2.second.isNotBlank()) {
                                            Spacer(modifier = Modifier.height(4.dp))
                                            Text_(text = it2.second, fontSize = 12f, lineHeight = 20f, color = KY_DIM)
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(8.dp))
                                }
                            }
                        }
                    }

                    /* 「复盘印证」同级章节（去掉内嵌小卡片外壳，与断辞左右严格齐边） */
                    Spacer(modifier = Modifier.height(22.dp))
                    DetailSecEyebrow("复盘印证")
                    Spacer(modifier = Modifier.height(6.dp))
                    Text_(
                        text = "这一卦的断辞（连追问一起）算不算应验",
                        fontSize = 11f,
                        lineHeight = 16.5f,
                        color = KY_DIM2,
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    FeedbackSeg(
                        fb = fb,
                        onPick = { next ->
                            Platform.haptic?.invoke(0)
                            RecStore.setFb(id, next)
                            onChange()
                        },
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    val noteShape = RoundedCornerShape(12.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(noteShape)
                            .background(KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f))
                            .padding(start = 10.dp, end = 6.dp, top = 7.dp, bottom = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(modifier = Modifier.weight(1f)) {
                            if (noteDraft.isEmpty()) {
                                Text_(
                                    text = "写下实际结果，便于日后复盘…",
                                    fontSize = 12f,
                                    lineHeight = 19f,
                                    color = KY_DIM2,
                                )
                            }
                            BasicTextField(
                                value = noteDraft,
                                onValueChange = {
                                    noteDraft = it
                                    RecStore.setNote(id, it)
                                },
                                modifier = Modifier.fillMaxWidth(),
                                textStyle = TextStyle(fontSize = 12.5f.sp, lineHeight = 19f.sp, color = KY_INK),
                                cursorBrush = SolidColor(KY_INK),
                            )
                        }
                        Spacer(modifier = Modifier.width(6.dp))
                        Box(
                            modifier = Modifier
                                .height(26.dp)
                                .glassMaterial(RoundedCornerShape(999.dp), control = true)
                                .pressSpring(scale = 0.94f, haptic = true) {
                                    RecStore.setNote(id, noteDraft)
                                    dismissIme()
                                }
                                .padding(horizontal = 10.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text_(text = "完成", fontSize = 11f, lineHeight = 15f, weight = 500, color = KY_INK)
                        }
                    }

                    if (fb == "错") {
                        RvArea(r = r, onChange = onChange, onRuleWritten = onRuleWritten)
                    }

                    /* 接着问 */
                    Spacer(modifier = Modifier.height(20.dp))
                    DetailSecEyebrow("接着问")
                    Spacer(modifier = Modifier.height(6.dp))
                    if (r["ans"] == "model") {
                        FollowAsk(r = r, onChange = onChange)
                    } else {
                        Text_(
                            text = "用模型解过这一卦之后，这里就能接着问。",
                            fontSize = 11f,
                            lineHeight = 18f,
                            color = KY_DIM2,
                        )
                    }
                    Spacer(modifier = Modifier.height(28.dp))
                }
            }
        }
    }
}

@Composable
private fun DetailSecEyebrow(t: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            modifier = Modifier
                .size(4.dp)
                .clip(CircleShape)
                .background(KY_ACCENT.copy(alpha = 0.65f))
        )
        Spacer(modifier = Modifier.width(6.dp))
        Text_(
            text = t,
            fontSize = 11.5f,
            lineHeight = 17f,
            weight = 600,
            letterSpacing = 1.0f,
            color = KY_DIM,
        )
    }
}

@Composable
private fun FeedbackSeg(fb: String, onPick: (String) -> Unit) {
    val trackShape = RoundedCornerShape(999.dp)
    val pillShape = RoundedCornerShape(999.dp)
    val dens = LocalDensity.current
    var trackW by remember { mutableStateOf(0f) }
    val okOn = fb == "对"
    val errOn = fb == "错"
    val hasSel = okOn || errOn
    val slidePos by animateFloatAsState(
        targetValue = if (errOn) 1f else 0f,
        animationSpec = spring(dampingRatio = 0.86f, stiffness = 420f, visibilityThreshold = 0.002f),
    )
    val slideNow = slidePos.coerceIn(0f, 1f)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(36.dp)
            .glassMaterial(trackShape, track = true)
            .padding(2.5.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .onGloballyPositioned { trackW = it.size.width.toFloat() },
        ) {
            if (hasSel && trackW > 0f) {
                val halfW = trackW / 2f
                val pillTint = if (errOn) KY_DANGER.copy(alpha = 0.10f) else KY_OK.copy(alpha = 0.12f)
                Box(
                    modifier = Modifier
                        .offset(x = with(dens) { (slideNow * halfW).toDp() })
                        .width(with(dens) { halfW.toDp() })
                        .fillMaxHeight()
                        .glassMaterial(pillShape, pill = true, tint = pillTint),
                )
            }
            Row(
                modifier = Modifier.fillMaxSize(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .pressSpring(scale = 0.96f, haptic = false) { onPick("对") },
                    contentAlignment = Alignment.Center,
                ) {
                    Text_(
                        text = if (okOn) "应验 ✓" else "应验",
                        fontSize = 12.5f,
                        lineHeight = 18f,
                        weight = if (okOn) 600 else 400,
                        color = if (okOn) KY_OK else KY_DIM,
                    )
                }
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .pressSpring(scale = 0.96f, haptic = false) { onPick("错") },
                    contentAlignment = Alignment.Center,
                ) {
                    Text_(
                        text = if (errOn) "没应验 ✓" else "没应验",
                        fontSize = 12.5f,
                        lineHeight = 18f,
                        weight = if (errOn) 600 else 400,
                        color = if (errOn) KY_DANGER else KY_DIM,
                    )
                }
            }
        }
    }
}

@Composable
private fun DetailCopyGlyph(color: Color) {
    Canvas(modifier = Modifier.size(14.dp)) {
        val s = size.width / 16f
        val w = 1.25f * s
        drawRoundRect(
            color = color,
            topLeft = Offset(5.2f * s, 5.2f * s),
            size = com.tencent.kuikly.compose.ui.geometry.Size(8.2f * s, 8.8f * s),
            cornerRadius = com.tencent.kuikly.compose.ui.geometry.CornerRadius(1.8f * s),
            style = Stroke(width = w),
        )
        drawLine(color, Offset(3.0f * s, 10.6f * s), Offset(3.0f * s, 3.6f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(3.0f * s, 3.6f * s), Offset(9.8f * s, 3.6f * s), strokeWidth = w, cap = StrokeCap.Round)
    }
}

@Composable
private fun DetailTrashGlyph(color: Color) {
    Canvas(modifier = Modifier.size(14.dp)) {
        val s = size.width / 16f
        val w = 1.25f * s
        drawLine(color, Offset(2.6f * s, 4.4f * s), Offset(13.4f * s, 4.4f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(6.2f * s, 2.4f * s), Offset(9.8f * s, 2.4f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(4.2f * s, 4.4f * s), Offset(4.8f * s, 13.2f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(11.8f * s, 4.4f * s), Offset(11.2f * s, 13.2f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(4.8f * s, 13.2f * s), Offset(11.2f * s, 13.2f * s), strokeWidth = w, cap = StrokeCap.Round)
        drawLine(color, Offset(6.9f * s, 7.2f * s), Offset(6.9f * s, 10.8f * s), strokeWidth = w * 0.9f, cap = StrokeCap.Round)
        drawLine(color, Offset(9.1f * s, 7.2f * s), Offset(9.1f * s, 10.8f * s), strokeWidth = w * 0.9f, cap = StrokeCap.Round)
    }
}

@Composable
private fun SecLabel(t: String) {
    Text_(
        text = t,
        fontSize = 11f,
        lineHeight = 18f,
        weight = 600,
        letterSpacing = 1.2f,
        color = KY_INK.copy(alpha = 0.72f),
        modifier = Modifier.padding(bottom = 6.dp),
    )
}

/* 板块之间的淡分隔线：用本端现有的线色压一点，不引新色 */
@Composable
private fun SectionDivider() {
    Spacer(modifier = Modifier.height(15.dp))
    Box(modifier = Modifier.fillMaxWidth().height(1.dp).background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.55f)))
    Spacer(modifier = Modifier.height(15.dp))
}

/* 准则详情：列表只出关键句，依据/来源都在这里看 */
@Composable
private fun RuleDetail(r: Rec, onBack: () -> Unit, onDel: () -> Unit) {
    val pillShape = RoundedCornerShape(999.dp)
    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .height(32.dp)
                    .glassMaterial(pillShape, control = true)
                    .pressSpring(scale = 0.95f, haptic = true) { onBack() }
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text_(text = "‹ 返回", fontSize = 12.5f, lineHeight = 18f, weight = 500, color = KY_INK)
            }
            Spacer(modifier = Modifier.weight(1f))
            Text_(text = "准则", fontSize = 11f, lineHeight = 16f, color = KY_DIM2)
        }
        Box(modifier = Modifier.fillMaxWidth().height(0.5.dp).background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.5f)))
        LazyColumn(modifier = Modifier.weight(1f).fillMaxWidth()) {
            item {
                Column(modifier = Modifier.fillMaxWidth().padding(14.dp)) {
                    SecLabel("结论")
                    Text_(text = r["rule"] ?: "", fontSize = 13.5f, lineHeight = 23f)
                    SectionDivider()
                    SecLabel("依据")
                    val why = r["why"] ?: ""
                    Text_(
                        text = if (why.isEmpty()) "这条没留下依据。" else why,
                        fontSize = 12f, lineHeight = 21f,
                        color = if (why.isEmpty()) KY_DIM2 else KY_DIM,
                    )
                    SectionDivider()
                    SecLabel("来源")
                    val gua = r["gua"] ?: ""
                    if (gua.isNotEmpty()) {
                        Text_(text = "这一卦：" + gua, fontSize = 12f, lineHeight = 20f, color = KY_DIM)
                    }
                    val q0 = r["q"] ?: ""
                    if (q0.isNotEmpty()) {
                        Spacer(modifier = Modifier.height(4.dp))
                        Text_(text = "所问：" + q0, fontSize = 12f, lineHeight = 20f, color = KY_DIM)
                    }
                    Spacer(modifier = Modifier.height(6.dp))
                    Text_(text = "记于 " + (r["at"] ?: ""), fontSize = 10.5f, lineHeight = 17f, color = KY_DIM2)
                    SectionDivider()
                    SetBtn("删掉这条准则", danger = true, small = true) { onDel() }
                    Spacer(modifier = Modifier.height(24.dp))
                }
            }
        }
    }
}

private var cachedDayMinute: Long = -1L
private var cachedTodayStr: String = ""
private var cachedYesterdayStr: String = ""

private fun todayAndYesterday(): Pair<String, String> {
    val nowMs = kotlinx.datetime.Clock.System.now().toEpochMilliseconds()
    val minBucket = nowMs / 60_000L
    if (minBucket == cachedDayMinute && cachedTodayStr.isNotEmpty()) {
        return cachedTodayStr to cachedYesterdayStr
    }
    val today = kotlinx.datetime.Instant.fromEpochMilliseconds(nowMs)
        .toLocalDateTime(kotlinx.datetime.TimeZone.currentSystemDefault())
    fun p(x: Int) = if (x < 10) "0$x" else "$x"
    val td = "" + today.year + p(today.monthNumber) + p(today.dayOfMonth)
    val ydDate = kotlinx.datetime.LocalDate.fromEpochDays(today.date.toEpochDays() - 1)
    val yd = "" + ydDate.year + p(ydDate.monthNumber) + p(ydDate.dayOfMonth)
    cachedDayMinute = minBucket
    cachedTodayStr = td
    cachedYesterdayStr = yd
    return td to yd
}

@Composable
private fun DayHeader(
    day: String,
    isFirst: Boolean = false,
    showSelectEntry: Boolean = false,
    selecting: Boolean = false,
    onToggleSelect: () -> Unit = {},
) {
    val (td, yd) = todayAndYesterday()
    val label = remember(day, td, yd) {
        when (day.replace("-", "")) {
            "" -> "日期不详"
            td -> "今天"
            yd -> "昨天"
            else -> {
                val mm = day.drop(5).take(2).trimStart('0')
                val dd = day.drop(8).take(2).trimStart('0')
                if (day.length >= 8 && day.take(4) == td.take(4)) mm + " 月 " + dd + " 日" else day
            }
        }
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 20.dp, end = 18.dp, top = 18.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text_(
            text = label,
            fontSize = 13f,
            lineHeight = 18f,
            weight = 500,
            color = KY_DIM2,
        )
        Spacer(modifier = Modifier.weight(1f))
        if (showSelectEntry) {
            Box(
                modifier = Modifier
                    .height(26.dp)
                    .recordRowPress(onTap = onToggleSelect)
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                if (selecting) {
                    Text_(
                        text = "完成",
                        fontSize = 13f,
                        lineHeight = 18f,
                        weight = 500,
                        color = KY_ACCENT,
                    )
                } else {
                    MultiSelectGlyph(color = KY_DIM2)
                }
            }
        }
    }
}

/** 多选图标（两枚小圆点 + 两条短横线，对应参考图右侧样式） */
@Composable
private fun MultiSelectGlyph(color: Color) {
    Canvas(modifier = Modifier.width(17.dp).height(15.dp)) {
        val r = (size.height * 0.17f).coerceAtMost(2.5f * density)
        val cx = r + 0.8f * density
        val lw = 1.35f * density
        for (yf in listOf(0.27f, 0.73f)) {
            val y = size.height * yf
            drawCircle(
                color = color,
                radius = r,
                center = Offset(cx, y),
                style = Stroke(width = lw),
            )
            drawLine(
                color = color,
                start = Offset(cx + r + 3.2f * density, y),
                end = Offset(size.width - 0.8f * density, y),
                strokeWidth = lw,
                cap = StrokeCap.Round,
            )
        }
    }
}

/** 多选行左侧的圆形勾选框 */
@Composable
private fun SelectCheckCircle(selected: Boolean) {
    val accent = KY_ACCENT
    val border = KY_DIM2.copy(alpha = 0.6f)
    Box(
        modifier = Modifier
            .size(20.dp)
            .clip(CircleShape)
            .background(if (selected) accent else Color.Transparent)
            .border(1.5.dp, if (selected) accent else border, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (selected) {
            Canvas(modifier = Modifier.size(11.dp)) {
                val stroke = 1.8f * density
                val p1 = Offset(size.width * 0.16f, size.height * 0.52f)
                val p2 = Offset(size.width * 0.42f, size.height * 0.78f)
                val p3 = Offset(size.width * 0.86f, size.height * 0.24f)
                drawLine(KY_ON_ACCENT, p1, p2, strokeWidth = stroke, cap = StrokeCap.Round)
                drawLine(KY_ON_ACCENT, p2, p3, strokeWidth = stroke, cap = StrokeCap.Round)
            }
        }
    }
}

/** 多选态底栏：全选 / 取消 / 批量删除（进回收站） */
@Composable
private fun RecordsSelectBar(
    selectedCount: Int,
    allSelected: Boolean,
    onToggleAll: () -> Unit,
    onCancel: () -> Unit,
    onDelete: () -> Unit,
) {
    val dangerRed = KY_DANGER
    val enabled = selectedCount > 0
    Box(modifier = Modifier.fillMaxWidth().height(0.5.dp).background(KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f)))
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(62.dp)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .height(36.dp)
                .recordRowPress(onTap = onToggleAll)
                .padding(horizontal = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text_(
                text = if (allSelected) "取消全选" else "全选",
                fontSize = 13f,
                lineHeight = 20f,
                color = KY_INK,
            )
        }
        Spacer(modifier = Modifier.weight(1f))
        Box(
            modifier = Modifier
                .height(36.dp)
                .recordRowPress(onTap = onCancel)
                .padding(horizontal = 8.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text_(
                text = "取消",
                fontSize = 13f,
                lineHeight = 20f,
                color = KY_DIM,
            )
        }
        Spacer(modifier = Modifier.width(8.dp))
        val pillShape = RoundedCornerShape(18.dp)
        Box(
            modifier = Modifier
                .height(36.dp)
                .glassMaterial(
                    shape = pillShape,
                    control = true,
                    tint = if (enabled) dangerRed.copy(alpha = 0.12f) else null,
                )
                .graphicsLayer { alpha = if (enabled) 1f else 0.45f }
                .pressSpring(scale = 0.96f, haptic = false) {
                    if (enabled) onDelete()
                }
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text_(
                text = if (enabled) "删除 ($selectedCount)" else "删除",
                fontSize = 12.5f,
                lineHeight = 18f,
                weight = 500,
                color = if (enabled) dangerRed else KY_DIM2,
            )
        }
    }
}

private fun blendColor(a: Color, b: Color, t: Float): Color {
    val k = t.coerceIn(0f, 1f)
    return Color(
        red = a.red + (b.red - a.red) * k,
        green = a.green + (b.green - a.green) * k,
        blue = a.blue + (b.blue - a.blue) * k,
        alpha = a.alpha + (b.alpha - a.alpha) * k,
    )
}

/** 磨砂胶囊轨道 + 随页进度平滑滑行的主题色微透胶囊（与 iOS NativeDrawer.swift tabs 一致，保留滑行微形变）。 */
@Composable
private fun RecordPagerTabs(ruleCount: Int, position: Float, onTab: (Int) -> Unit) {
    val trackShape = RoundedCornerShape(999.dp)
    val pillShape = RoundedCornerShape(999.dp)
    val dens = LocalDensity.current
    var trackW by remember { mutableStateOf(0f) }
    val p = position.coerceIn(0f, 1f)
    val mid = (4f * p * (1f - p)).coerceIn(0f, 1f)
    val scaleXNow = 1f + 0.045f * mid
    val scaleYNow = 1f - 0.035f * mid

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .height(38.dp)
            .clip(trackShape)
            .background(KY_INK.copy(alpha = if (Skin.dark) 0.10f else 0.045f), trackShape)
            .border(0.6.dp, KY_LINE.copy(alpha = KY_LINE.alpha * 0.65f), trackShape)
            .padding(3.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .onGloballyPositioned { trackW = it.size.width.toFloat() },
        ) {
            if (trackW > 0f) {
                val halfW = trackW / 2f
                val offsetX = p * halfW
                Box(
                    modifier = Modifier
                        .offset(x = with(dens) { offsetX.toDp() })
                        .width(with(dens) { halfW.toDp() })
                        .height(32.dp)
                        .graphicsLayer {
                            scaleX = scaleXNow
                            scaleY = scaleYNow
                        }
                        .clip(pillShape)
                        .background(KY_ACCENT.copy(alpha = if (Skin.dark) 0.23f else 0.15f), pillShape),
                )
            }
            Row(modifier = Modifier.fillMaxSize()) {
                RecTab(
                    label = "卦例",
                    activeFraction = 1f - p,
                    modifier = Modifier.weight(1f),
                    onClick = { onTab(0) },
                )
                RecTab(
                    label = "准则 $ruleCount",
                    activeFraction = p,
                    modifier = Modifier.weight(1f),
                    onClick = { onTab(1) },
                )
            }
        }
    }
}

@Composable
private fun RecTab(
    label: String,
    activeFraction: Float,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val active = activeFraction >= 0.5f
    val textColor = blendColor(KY_DIM2, KY_INK, activeFraction)

    Box(
        modifier = modifier
            .fillMaxHeight()
            .tapNoIndication { onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Text_(
            text = label,
            fontSize = 13.5f,
            lineHeight = 19f,
            weight = if (active) 500 else 400,
            color = textColor,
            maxLines = 1,
        )
    }
}

@Composable
private fun SearchGlyph() {
    Box(modifier = Modifier.width(13.dp).height(13.dp)) {
        Box(
            modifier = Modifier
                .width(9.dp)
                .height(9.dp)
                .clip(RoundedCornerShape(5.dp))
                .border(1.2f.dp, KY_DIM2, RoundedCornerShape(5.dp))
                .align(Alignment.TopStart)
        )
        Box(
            modifier = Modifier
                .width(1.2f.dp)
                .height(5.dp)
                .align(Alignment.BottomEnd)
                .graphicsLayer { rotationZ = -45f }
                .background(KY_DIM2)
        )
    }
}

/* 齿轮图标（早期版本是 "⚙" 字符）——
   ⛔ 别再用那个字符：iOS 上它会被渲染成彩色 emoji、安卓是单色，两端对不上。
   形状：8 根齿（从 0.52r 伸到 0.96r）+ 一圈描边，中间留空就是孔。
   ⚠ 纯色 drawLine/drawCircle + Stroke —— 项目里已验证能用（断辞页的复制图标同款画法）。 */
@Composable
private fun GearIcon(color: Color, d: Dp = 11.dp) {
    Canvas(modifier = Modifier.size(d)) {
        val cx = size.width / 2f
        val cy = size.height / 2f
        val r = size.width / 2f
        for (i in 0 until 8) {
            val a = (i * 45.0) * kotlin.math.PI / 180.0
            val ca = kotlin.math.cos(a).toFloat()
            val sa = kotlin.math.sin(a).toFloat()
            drawLine(
                color = color,
                start = Offset(cx + ca * r * 0.52f, cy + sa * r * 0.52f),
                end = Offset(cx + ca * r * 0.96f, cy + sa * r * 0.96f),
                strokeWidth = r * 0.22f,
            )
        }
        drawCircle(
            color = color,
            radius = r * 0.42f,
            center = Offset(cx, cy),
            style = Stroke(r * 0.30f),
        )
    }
}
