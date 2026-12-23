package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.FastOutSlowInEasing
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.Arrangement
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.heightIn
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.shape.CircleShape
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.foundation.text.BasicTextField
import com.tencent.kuikly.compose.foundation.text.KeyboardActions
import com.tencent.kuikly.compose.foundation.text.KeyboardOptions
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.graphics.Path
import com.tencent.kuikly.compose.ui.graphics.SolidColor
import com.tencent.kuikly.compose.ui.graphics.StrokeCap
import com.tencent.kuikly.compose.ui.graphics.StrokeJoin
import com.tencent.kuikly.compose.ui.graphics.drawscope.Stroke
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.text.TextStyle
import com.tencent.kuikly.compose.ui.text.input.ImeAction
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.ui.unit.sp
import com.xlr.k.judge.Block
import com.xlr.k.judge.Context
import com.xlr.k.judge.FOLLOW_A_PRE
import com.xlr.k.judge.FOLLOW_COLON
import com.xlr.k.judge.FOLLOW_HEAD
import com.xlr.k.judge.FOLLOW_L_ASK
import com.xlr.k.judge.FOLLOW_L_ASKED
import com.xlr.k.judge.FOLLOW_L_DUANCI
import com.xlr.k.judge.FOLLOW_L_FIRST
import com.xlr.k.judge.FOLLOW_L_JUDGE
import com.xlr.k.judge.FOLLOW_L_RULES
import com.xlr.k.judge.FOLLOW_Q_PRE
import com.xlr.k.judge.FOLLOW_RULES
import com.xlr.k.judge.plainAll
import kotlinx.coroutines.launch

/* 叁页「接着问」：
   · 一体化胶囊输入条 + 右侧圆形发送键；
   · 首次追问由 AI 结合本卦与断辞实时提炼 3 条追问灵感胶囊（无本机写死预设）；
   · 追问等待态复用字面浮光候语（无闪烁光标、无省略号）；
   · 问答层次清晰：微底提问条 + 可选字正文回答。 */

internal object Follow {
    /** 本卦已问过的问答（q to a，a 为纯文本，空串＝正在解） */
    val items = mutableStateListOf<Pair<String, String>>()
    /** AI 结合当前卦象与断辞生成的追问建议 */
    val suggestions = mutableStateListOf<String>()
    var suggestBusy by mutableStateOf(false)
    var suggestSeq by mutableStateOf(-1)
    var q by mutableStateOf("")
    var busy by mutableStateOf(false)
    var note by mutableStateOf("")
    var orbOnce by mutableStateOf(false)

    fun reset() {
        items.clear()
        suggestions.clear()
        suggestBusy = false
        suggestSeq = -1
        q = ""
        busy = false
        note = ""
        orbOnce = false
    }

    fun setLastA(a: String) {
        if (items.isEmpty()) return
        val i = items.lastIndex
        items[i] = items[i].first to a
    }
}

private const val ASK_TIP = "在本卦的基础上接着问"
private const val NO_KEY_NOTE = "还没配模型。点「设置」配一个再来；或先看上面那份速断结果。"

private const val FOLLOW_SUGGEST_SYS =
    "你是道家小六壬解卦助手。请根据用户的所问、本卦结果和刚给出的断辞，提炼 3 个用户最可能紧接着追问的短问题。" +
    "要求：1）必须紧扣本卦具体事由与断辞细节，绝不泛泛而谈；2）每条不超过 15 个字，自然口语、直接可发；" +
    "3）只输出 3 行纯问题文本，每行一条，不要编号、不要引号、不要多余说明。"

private val FOLLOW_WAIT_PHRASES = listOf(
    "细参前卦，斟酌断辞",
    "凝神推演，稍候片刻",
    "察微观象，正在落笔",
    "顺势而推，细核脉络",
)

internal fun parseFollowSuggestions(raw: String): List<String> {
    val lines = raw.replace('\r', '\n')
        .split('\n')
        .map { line ->
            var s = line.trim()
            while (s.isNotEmpty() && (s[0] in '0'..'9' || s[0] in ".-、·•●▪*①②③（）()[]【】「」\"'“”‘’ ")) {
                s = s.substring(1).trimStart()
            }
            s.trimEnd('"', '\'', '”', '’', '」', '】', ' ')
        }
        .filter { it.length in 4..26 }
        .distinct()
    return lines.take(3)
}

internal fun followUserMain(c: Context, B: List<Block>, thread: List<Pair<String, String>>, q: String): String {
    val L = mutableListOf<String>()
    L.add(FOLLOW_HEAD)
    L.add("")
    L.add(FOLLOW_L_JUDGE)
    L.add(plainAll(c, B))
    L.add("")
    if (Session.askAnswer.isNotBlank()) {
        L.add(FOLLOW_L_DUANCI)
        L.add(Session.askAnswer.trim())
        L.add("")
    }
    L.add(FOLLOW_L_ASKED)
    if (thread.isEmpty()) L.add(FOLLOW_L_FIRST)
    thread.forEachIndexed { i, it ->
        L.add(FOLLOW_Q_PRE + (i + 1) + FOLLOW_COLON + it.first)
        L.add(FOLLOW_A_PRE + (i + 1) + FOLLOW_COLON + it.second)
    }
    L.add("")
    L.add(FOLLOW_L_ASK)
    L.add(q)
    L.add("")
    L.add(FOLLOW_L_RULES)
    FOLLOW_RULES.forEach { L.add(it) }
    return L.joinToString("\n")
}

internal fun askFollow(
    ctx: Context,
    B: List<Block>,
    scope: kotlinx.coroutines.CoroutineScope,
    overrideQ: String? = null,
) {
    val q = (overrideQ ?: Follow.q).trim()
    if (q.isEmpty() || Follow.busy) return
    val cfg = LlmStore.load()
    if (LlmStore.missing(cfg).isNotEmpty()) {
        Follow.note = NO_KEY_NOTE
        return
    }
    Follow.q = ""
    Follow.suggestions.clear()
    Follow.suggestBusy = false
    Follow.items.add(q to "")
    Follow.note = ""
    Follow.busy = true
    Follow.orbOnce = true
    val seq = Session.castSeq
    val thread = Follow.items.dropLast(1).map { it }
    scope.launch {
        var ans = ""
        try {
            val full = askModelStream(cfg, com.xlr.k.judge.SYS, followUserMain(ctx, B, thread, q)) { t ->
                ans = t
                Follow.setLastA(t)
            }
            ans = full
        } catch (e: Throwable) {
            Follow.busy = false
            if (Session.castSeq != seq) return@launch
            Follow.setLastA("出错：" + (e.message ?: "未知错误"))
            return@launch
        }
        Follow.busy = false
        if (Session.castSeq != seq) return@launch
        Follow.setLastA(ans)
        Follow.note = "已答。可继续追问，够用即止。"
        if (Session.recId.isNotEmpty()) {
            appendThread(Session.recId, q, ans)
            drawerPush()
        }
    }
}

@Composable
internal fun FollowPane(ctx: Context, B: List<Block>, modifier: Modifier = Modifier, active: Boolean = true) {
    val scope = rememberCoroutineScope()
    val appear = remember(Session.castSeq) { Animatable(0f) }

    LaunchedEffect(Session.castSeq) {
        appear.snapTo(0f)
        appear.animateTo(1f, tween(320, easing = KY_EASE_OUT))
    }

    /* 解卦完成后，由 AI 结合当前所问、卦象与断辞实时提炼 3 条追问灵感胶囊 */
    LaunchedEffect(Session.castSeq, Session.followReady) {
        val seq = Session.castSeq
        if (!Session.followReady || Follow.items.isNotEmpty()) return@LaunchedEffect
        if (Follow.suggestSeq == seq) return@LaunchedEffect
        val cfg = LlmStore.load()
        if (LlmStore.missing(cfg).isNotEmpty()) return@LaunchedEffect
        val duanci = Session.askAnswer.trim()
        if (duanci.isEmpty()) return@LaunchedEffect
        Follow.suggestSeq = seq
        Follow.suggestions.clear()
        Follow.suggestBusy = true
        try {
            val user = buildString {
                append("所问：").append(ctx.q).append('\n')
                if (ctx.bg.isNotBlank()) append("背景：").append(ctx.bg).append('\n')
                append("卦象：").append(ctx.g1).append(" · ").append(ctx.g2).append(" · ").append(ctx.g3).append('\n')
                append("断辞摘要：\n").append(duanci.take(700))
            }
            val raw = askModel(cfg, FOLLOW_SUGGEST_SYS, user)
            if (Session.castSeq == seq && Follow.items.isEmpty()) {
                val parsed = parseFollowSuggestions(raw)
                Follow.suggestions.clear()
                Follow.suggestions.addAll(parsed)
            }
        } catch (_: Throwable) {
            /* 静默失败：不塞本机写死预设 */
        } finally {
            if (Session.castSeq == seq) Follow.suggestBusy = false
        }
    }

    val hasTopContent = Follow.items.isNotEmpty() || Follow.busy ||
        (Follow.items.isEmpty() && (Follow.suggestions.isNotEmpty() || Follow.suggestBusy))

    Column(
        modifier = modifier
            .fillMaxWidth()
            .graphicsLayer {
                alpha = appear.value
                translationY = (1f - appear.value) * 10f * density
            }
            .clip(RoundedCornerShape(Skin.rCard))
            .glassMaterial(RoundedCornerShape(Skin.rCard))
            .padding(
                start = 16.dp,
                end = 10.dp,
                top = if (hasTopContent) 12.dp else 7.dp,
                bottom = if (Follow.note.isNotEmpty()) 10.dp else 7.dp,
            ),
    ) {
        /* 问答列表：微底提问条 + 舒展正文回答 */
        if (Follow.items.isNotEmpty()) {
            Column(modifier = Modifier.fillMaxWidth()) {
                Follow.items.forEachIndexed { idx, it ->
                    if (idx > 0) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 8.dp)
                                .height(0.6.dp)
                                .background(KY_LINE.copy(alpha = 0.65f))
                        )
                    }
                    Column(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(KY_INK.copy(alpha = if (Skin.dark) 0.08f else 0.042f))
                                .padding(horizontal = 11.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.Top,
                        ) {
                            Text_(
                                text = "问",
                                fontSize = 11f,
                                lineHeight = 19f,
                                weight = 600,
                                color = KY_ACCENT,
                            )
                            Spacer(modifier = Modifier.width(7.dp))
                            Text_(
                                text = it.first,
                                modifier = Modifier.weight(1f),
                                fontSize = 13.5f,
                                lineHeight = 20f,
                                weight = 500,
                                color = KY_INK,
                            )
                        }
                        Spacer(modifier = Modifier.height(8.dp))
                        if (it.second.isEmpty()) {
                            Box(modifier = Modifier.padding(horizontal = 4.dp, vertical = 4.dp)) {
                                FollowWaitShimmer()
                            }
                        } else {
                            NativeFollowAnswer(
                                answer = it.second,
                                identity = "follow:${Session.castSeq}:${Session.recId}:$idx",
                                active = active && !Session.recordsOpen && !Session.settingsOpen,
                            )
                        }
                    }
                }
            }
            Spacer(modifier = Modifier.height(12.dp))
        }

        /* AI 追问灵感胶囊（仅在尚未追问时展示；严格来自 AI，无本机写死预设） */
        if (Follow.items.isEmpty() && !Follow.busy) {
            if (Follow.suggestions.isNotEmpty()) {
                Column(
                    modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(7.dp),
                ) {
                    Text_(
                        text = "顺势追问",
                        fontSize = 11f,
                        lineHeight = 16f,
                        letterSpacing = 0.8f,
                        color = KY_DIM2,
                        modifier = Modifier.padding(start = 2.dp),
                    )
                    Follow.suggestions.forEach { chip ->
                        FollowSuggestChip(text = chip) {
                            askFollow(ctx, B, scope, overrideQ = chip)
                        }
                    }
                }
            } else if (Follow.suggestBusy) {
                Box(modifier = Modifier.padding(start = 2.dp, bottom = 9.dp)) {
                    FollowSuggestHintShimmer()
                }
            }
        }

        if (hasTopContent) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(end = 6.dp, bottom = 6.dp)
                    .height(0.6.dp)
                    .background(KY_LINE.copy(alpha = 0.55f))
            )
        }

        /* 极简无框输入行：直接落在大玻璃卡内，不套第二层文本框 */
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 40.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier.weight(1f).padding(end = 10.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (Follow.q.isEmpty()) {
                    Text_(
                        text = "在本卦的基础上接着问…",
                        fontSize = 13.5f,
                        lineHeight = 20f,
                        color = KY_DIM2,
                        maxLines = 1,
                    )
                }
                BasicTextField(
                    value = Follow.q,
                    onValueChange = { Follow.q = it },
                    modifier = Modifier.fillMaxWidth().height(20.dp),
                    textStyle = TextStyle(fontSize = 13.5f.sp, lineHeight = 20f.sp, color = KY_INK),
                    cursorBrush = SolidColor(KY_INK),
                    maxLines = 1,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = {
                        if (!Follow.busy && Follow.q.isNotBlank()) askFollow(ctx, B, scope)
                    }),
                )
            }
            AskSendButton(
                enabled = Follow.q.isNotBlank(),
                busy = Follow.busy,
                onSend = { askFollow(ctx, B, scope) },
            )
        }

        /* 仅在有实际状态/报错说明时展示，去掉与占位符重复的底部提示 */
        if (Follow.note.isNotEmpty()) {
            Spacer(modifier = Modifier.height(6.dp))
            Text_(
                text = Follow.note,
                fontSize = 11.5f,
                lineHeight = 17f,
                color = KY_DIM2,
                modifier = Modifier.padding(end = 6.dp),
            )
        }
    }
}

@Composable
private fun FollowSuggestChip(text: String, onTap: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .pressSpring(scale = 0.98f, haptic = true) { onTap() }
            .clip(shape)
            .background(KY_INK.copy(alpha = if (Skin.dark) 0.06f else 0.035f))
            .padding(horizontal = 11.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text_(
            text = text,
            modifier = Modifier.weight(1f),
            fontSize = 12.5f,
            lineHeight = 18f,
            color = KY_INK.copy(alpha = 0.88f),
            maxLines = 1,
        )
        Spacer(modifier = Modifier.width(8.dp))
        Canvas(modifier = Modifier.size(11.dp)) {
            val w = size.width
            val h = size.height
            val sw = w * 0.14f
            drawLine(KY_DIM2, Offset(w * 0.22f, h * 0.78f), Offset(w * 0.74f, h * 0.26f), strokeWidth = sw, cap = StrokeCap.Round)
            val head = Path().apply {
                moveTo(w * 0.36f, h * 0.22f)
                lineTo(w * 0.78f, h * 0.22f)
                lineTo(w * 0.78f, h * 0.64f)
            }
            drawPath(head, color = KY_DIM2, style = Stroke(width = sw, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

@Composable
private fun AskSendButton(enabled: Boolean, busy: Boolean, onSend: () -> Unit) {
    val active = enabled || busy
    val pulse = remember { Animatable(0.55f) }
    LaunchedEffect(busy) {
        if (!busy) {
            pulse.snapTo(1f)
            return@LaunchedEffect
        }
        while (true) {
            pulse.animateTo(1f, tween(520, easing = FastOutSlowInEasing))
            pulse.animateTo(0.45f, tween(520, easing = FastOutSlowInEasing))
        }
    }
    val bg = when {
        active -> KY_ACCENT
        else -> KY_INK.copy(alpha = if (Skin.dark) 0.12f else 0.075f)
    }
    val iconColor = if (active) KY_ON_ACCENT else KY_DIM2
    Box(
        modifier = Modifier
            .size(34.dp)
            .pressSpring(scale = if (enabled && !busy) 0.90f else 1f, haptic = enabled && !busy) {
                if (enabled && !busy) onSend()
            }
            .clip(CircleShape)
            .background(bg),
        contentAlignment = Alignment.Center,
    ) {
        if (busy) {
            val pv = pulse.value
            Box(
                modifier = Modifier
                    .size(9.dp)
                    .graphicsLayer {
                        val s = 0.75f + 0.35f * pv
                        scaleX = s
                        scaleY = s
                        alpha = pv
                    }
                    .clip(CircleShape)
                    .background(KY_ON_ACCENT)
            )
        } else {
            Canvas(modifier = Modifier.size(14.dp)) {
                val w = size.width
                val h = size.height
                val sw = w * 0.135f
                /* 箭头头部用单条连续 Path + StrokeJoin.Round，竖杆收在折点内侧，彻底杜绝尖端分叉 */
                drawLine(iconColor, Offset(w * 0.50f, h * 0.80f), Offset(w * 0.50f, h * 0.25f), strokeWidth = sw, cap = StrokeCap.Round)
                val chevron = Path().apply {
                    moveTo(w * 0.25f, h * 0.46f)
                    lineTo(w * 0.50f, h * 0.21f)
                    lineTo(w * 0.75f, h * 0.46f)
                }
                drawPath(chevron, color = iconColor, style = Stroke(width = sw, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
    }
}

@Composable
private fun FollowWaitShimmer() {
    var idx by remember { mutableStateOf(kotlin.random.Random.nextInt(FOLLOW_WAIT_PHRASES.size)) }
    val alpha = remember { Animatable(1f) }
    val shimmer = remember { Animatable(0f) }

    LaunchedEffect(Unit) {
        while (true) {
            shimmer.snapTo(0f)
            shimmer.animateTo(1f, tween(1850, easing = FastOutSlowInEasing))
            kotlinx.coroutines.delay(220)
        }
    }
    LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(2600)
            alpha.animateTo(0f, tween(180, easing = KY_EASE_IN))
            idx = (idx + 1) % FOLLOW_WAIT_PHRASES.size
            alpha.animateTo(1f, tween(260, easing = KY_EASE_OUT))
        }
    }

    val base = KY_DIM.copy(alpha = if (Skin.dark) 0.46f else 0.48f)
    val peak = if (Skin.dark) Color(0xFFFFFFFF) else Color(0xFFD8D2C6)
    Box(modifier = Modifier.graphicsLayer { this.alpha = alpha.value }) {
        ShimmerWaveText(
            text = FOLLOW_WAIT_PHRASES[idx],
            phase = shimmer.value,
            baseColor = base,
            peakColor = peak,
            fontSize = 13f,
            lineHeight = 20f,
            weight = 400,
            letterSpacing = 0.5f,
        )
    }
}

@Composable
private fun FollowSuggestHintShimmer() {
    val shimmer = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        while (true) {
            shimmer.snapTo(0f)
            shimmer.animateTo(1f, tween(1850, easing = FastOutSlowInEasing))
            kotlinx.coroutines.delay(260)
        }
    }
    val base = KY_DIM2.copy(alpha = if (Skin.dark) 0.46f else 0.50f)
    val peak = if (Skin.dark) Color(0xFFFFFFFF) else Color(0xFFD8D2C6)
    ShimmerWaveText(
        text = "正在结合本卦推敲追问思路",
        phase = shimmer.value,
        baseColor = base,
        peakColor = peak,
        fontSize = 11.5f,
        lineHeight = 17f,
        weight = 400,
        letterSpacing = 0.4f,
    )
}


