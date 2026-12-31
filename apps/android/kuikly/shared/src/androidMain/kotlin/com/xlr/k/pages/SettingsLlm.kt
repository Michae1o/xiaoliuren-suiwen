package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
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
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.ui.semantics.Role
import com.tencent.kuikly.compose.ui.semantics.onClick
import com.tencent.kuikly.compose.ui.text.style.TextOverflow
import com.tencent.kuikly.compose.material3.Text
import com.tencent.kuikly.compose.ui.unit.sp
import com.tencent.kuikly.compose.ui.semantics.role
import com.tencent.kuikly.compose.ui.semantics.selected
import com.tencent.kuikly.compose.ui.semantics.semantics
import com.tencent.kuikly.compose.foundation.lazy.LazyColumn
import com.tencent.kuikly.compose.foundation.lazy.rememberLazyListState
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.draw.clipToBounds
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.unit.dp
import kotlinx.coroutines.launch

/* 设置 · 大模型配置
     grid auto-fill minmax(148px,1fr) / gap 10px；名字 13.5px 600、注 11px dim2）；
     并且补上「拉取可用模型」。 */

/* 离开配置页后再回来，保留尚未保存的草稿。 */
internal object LlmDraft {
    private var ready = false
    var base by mutableStateOf("")
    var model by mutableStateOf("")
    var key by mutableStateOf("")
    var temp by mutableStateOf("0.5")
    var wire by mutableStateOf("direct")
    var proxy by mutableStateOf("http://127.0.0.1:8080")
    var eye by mutableStateOf(false)
    var models by mutableStateOf(listOf<String>())
    var pullHint by mutableStateOf("")
    var modelsNote by mutableStateOf("")
    /* 当前草稿属于哪一家自定义（点自定义贴片 / 刚添加时记下）；
       空串 = 不是自定义的。保存时按它回写，⛔不要只按地址反认——
       新建的自定义还没有地址记录，按地址永远认不出来（这就是上一版「保存只做了一半」的根因） */
    var customK by mutableStateOf("")

    fun ensure() {
        if (ready) return
        val c = LlmStore.load()
        base = c.base
        model = c.model
        key = c.key
        temp = c.temp.toString()
        wire = c.wire
        proxy = c.proxy
        ready = true
    }

    fun reset() {
        val defaults = LlmCfg()
        base = defaults.base
        model = defaults.model
        customK = ""
        key = ""
        eye = false
        wire = defaults.wire
        proxy = defaults.proxy
        temp = defaults.temp.toString()
        models = emptyList()
        pullHint = ""
        modelsNote = ""
        ready = true
    }

    fun cfg() = LlmCfg(
        wire = wire,
        base = base.trim(),
        model = model.trim(),
        key = key.trim(),
        temp = temp.toDoubleOrNull() ?: 0.5,
        proxy = proxy.trim(),
    )
}

@Composable
internal fun LlmPage() {
    LlmDraft.ensure()
    val scope = rememberCoroutineScope()
    var msg by remember { mutableStateOf("") }
    var good by remember { mutableStateOf(false) }
    var testing by remember { mutableStateOf(false) }
    var pulling by remember { mutableStateOf(false) }
    var advOpen by remember { mutableStateOf(false) }
    var clearArmed by remember { mutableStateOf(false) }
    LaunchedEffect(clearArmed) {
        if (clearArmed) {
            kotlinx.coroutines.delay(4000)
            clearArmed = false
        }
    }
    val d = LlmDraft

    /* 自定义服务商（旧 #stCustomGo / prov-del）：贴片列表来自 xlr-customs，地址/Key 记在 xlr-svcs */
    var customVer by remember { mutableStateOf(0) }
    var adding by remember { mutableStateOf(false) }
    var newName by remember { mutableStateOf("") }
    var delArm by remember { mutableStateOf("") }      /* 两段式删除：点一次变成「删?」 */
    LaunchedEffect(delArm) {
        if (delArm.isNotEmpty()) {
            kotlinx.coroutines.delay(4000)
            delArm = ""
        }
    }
    val customs = remember(customVer) { LlmStore.customs() }
    val tiles = remember(customVer) {
        PROVS.map { PvTile(it.k, it.n, it.note, it.base, it.model, false) } +
            customs.map { c ->
                val k = c["k"] ?: ""
                val sv = LlmStore.svcOf(k)
                PvTile(k, c["n"] ?: "", "自定义 · 自己填的地址", sv?.get("base") ?: "", sv?.get("model") ?: "", true)
            }
    }
    val cells: List<PvTile?> = tiles + listOf(null)

    /* 区分已保存的配置与当前草稿。 */
    var cfgSnap by remember { mutableStateOf(LlmStore.load()) }

    fun doSave() {
        val c = d.cfg()
        val miss = LlmStore.missing(c)
        if (miss.isNotEmpty()) {
            msg = miss
            good = false
        } else {
            LlmStore.save(c)
            /* 自定义那几家：把这一家的地址/模型/Key 一起记下来，下次点回来还在 */
            val ck = d.customK.ifEmpty { LlmStore.customKeyOf(c.base) }
            LlmStore.upsertSvc(ck, c.base, c.model, c.key)
            if (ck.isNotEmpty()) customVer++
            if (Session.askErr == LlmStore.missing(cfgSnap)) Session.askErr = ""
            cfgSnap = c
            msg = "已保存 · " + c.model
            good = true
        }
    }

    fun doTest() {
        val c = d.cfg()
        val miss = LlmStore.missing(c)
        if (miss.isNotEmpty()) {
            msg = miss
            good = false
            return
        }
        scope.launch {
            testing = true
            msg = ""
            try {
                val out = askModel(c, "只回一个字：通", "测试连接，请只回一个字：通")
                msg = "通了 · 模型回了「" + out.trim().take(16) + "」"
                good = true
            } catch (e: Throwable) {
                msg = e.message ?: "连不上"
                good = false
            } finally {
                testing = false
            }
        }
    }

    fun doPull() {
        val c = d.cfg()
        d.pullHint = "正在连 " + c.base + " …"
        scope.launch {
            pulling = true
            try {
                val ids = pullModels(c)
                d.models = ids
                d.modelsNote = ""
                d.pullHint = "拉到了 " + ids.size + " 个，点一个就选中。"
            } catch (e: Throwable) {
                val why = (e.message ?: "").take(170)
                if (isLocalBase(c.base)) {
                    d.pullHint = "连不上本机，先把它跑起来。"
                    msg = "连不上这个地址（" + why + "）。① 服务起来了吗；② 地址写对了吗（一般以 /v1 结尾）；③ 再点一次「拉取可用模型」。"
                    good = false
                } else {
                    val fb = FALLBACK[guessProv(c.base)] ?: emptyList()
                    if (fb.isNotEmpty()) {
                        d.models = fb
                        d.modelsNote = "这是内置的常用清单——没能拉到这家的实时列表。可以直接在下面手填模型名，或换个时间再拉。"
                        d.pullHint = "没拉成，先给你一份常用清单。"
                    } else {
                        d.pullHint = "没拉成，手动填模型名吧。"
                    }
                    msg = "拉取失败：" + why
                    good = false
                }
            } finally {
                pulling = false
            }
        }
    }

    val configured = LlmStore.missing(cfgSnap).isEmpty()
    val picked = tiles.firstOrNull {
        if (d.customK.isNotEmpty()) it.k == d.customK
        else it.base.isNotBlank() && it.base.trimEnd('/') == d.base.trimEnd('/')
    }

    val requested = Session.modelEditorRequested
    val form = rememberLazyListState()
    LaunchedEffect(requested) {
        if (requested) {
            form.scrollToItem(0)
            Session.modelEditorRequested = false
        }
    }

    // 浮栏始终占用自己的布局高度。提示换行或键盘升降时，列表视口跟随剩余空间。
    Column(Modifier.fillMaxSize()) {
        LazyColumn(state = form, modifier = Modifier.weight(1f).fillMaxWidth().clipToBounds().padding(horizontal = 14.dp)) {
            item {
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text_("1　选择服务商", modifier = Modifier.weight(1f), fontSize = 15.5f,
                        lineHeight = 23f, letterSpacing = 1f, weight = 500, serif = true)
                    DetailButton(if (configured) "重新看配置引导" else "查看配置引导", small = true) {
                        dismissIme()
                        Session.guideStep = 0
                        Session.guideOn = true
                    }
                }
            }
            cells.chunked(2).forEach { pair ->
                item {
                    Row(modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
                        pair.forEachIndexed { i, t ->
                            if (i > 0) Spacer(modifier = Modifier.width(10.dp))
                            if (t == null) {
                                TileCard("＋ 自定义", "填写自己的接口地址", adding, custom = false, delArmed = false,
                                    modifier = Modifier.weight(1f), onDel = null) {
                                    adding = !adding
                                    newName = ""
                                    delArm = ""
                                }
                            } else {
                                TileCard(
                                    name = t.n,
                                    note = t.note,
                                    on = picked == t,
                                    custom = t.custom,
                                    delArmed = t.custom && delArm == t.k,
                                    modifier = Modifier.weight(1f),
                                    onClick = {
                                        dismissIme()
                                        if (d.base != t.base || d.customK != (if (t.custom) t.k else "")) {
                                            d.key = if (t.custom) LlmStore.svcOf(t.k)?.get("key").orEmpty()
                                                    else if (cfgSnap.base == t.base) cfgSnap.key else ""
                                            d.eye = false
                                            d.models = emptyList()
                                            d.modelsNote = ""
                                            d.pullHint = ""
                                        }
                                        d.base = t.base
                                        d.model = t.model
                                        d.customK = if (t.custom) t.k else ""
                                        msg = ""
                                        adding = false
                                    },
                                    onDel = if (!t.custom) null else {
                                        {
                                            if (delArm == t.k) {
                                                LlmStore.delCustom(t.k)
                                                delArm = ""
                                                if (picked == t) d.reset()
                                                customVer++
                                                msg = "已删掉自定义服务商「" + t.n + "」"
                                            } else {
                                                delArm = t.k
                                            }
                                        }
                                    },
                                )
                            }
                        }
                        if (pair.size == 1) {
                            Spacer(modifier = Modifier.width(10.dp))
                            Spacer(modifier = Modifier.weight(1f))
                        }
                    }
                }
            }

            if (adding) {
                item {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(modifier = Modifier.weight(1f)) {
                            SetField(newName, { newName = it }, ph = "给它起个名字，比如「公司网关」")
                        }
                        Spacer(modifier = Modifier.width(8.dp))
                        DetailButton("添加", primary = true, enabled = newName.isNotBlank()) {
                            LlmStore.addCustom(newName.trim())
                            val k = LlmStore.customs().lastOrNull()?.get("k") ?: ""
                            /* 新增的这家立刻成为当前草稿的目标，并把地址/模型/Key 清空（别把上一家的写进这一家） */
                            d.customK = k
                            d.base = ""
                            d.model = ""
                            d.key = ""
                            customVer++
                            adding = false
                            newName = ""
                            msg = if (k.isNotEmpty()) "已添加「" + LlmStore.customs().lastOrNull()?.get("n") + "」—— 下面填地址和 Key，再点保存" else ""
                        }
                    }
                }
            }

            item {
                SetSecTitle("2　接口与凭据", top = 8)
                Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    SetLabel("接口地址（Base URL）")
                    SetField(d.base, { d.base = it; msg = "" }, ph = "https://…")
                    Row(Modifier.fillMaxWidth().height(44.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text_("API Key", modifier = Modifier.weight(1f), fontSize = 13f, weight = 500)
                        val cur = PROVS.firstOrNull { it.base == d.base && it.url.isNotEmpty() }
                        if (cur != null) {
                            Text_("去哪里拿 ↗", color = KY_ACCENT, weight = 500, fontSize = 13f,
                                modifier = Modifier.tapNoIndication { Platform.openUrl?.invoke(cur.url) }.padding(vertical = 9.dp))
                        }
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(modifier = Modifier.weight(1f)) {
                            if (d.eye) {
                                SetField(d.key, { d.key = it; msg = "" })
                            } else {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(46.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(veil(if (Skin.dark) .18f else .5f))
                                        .border(.75.dp, settingsLine, RoundedCornerShape(12.dp))
                                        .tapNoIndication { d.eye = true }
                                        .padding(horizontal = 12.dp),
                                    contentAlignment = Alignment.CenterStart,
                                ) {
                                    Text_(
                                        text = if (d.key.isEmpty()) "输入 API Key" else "•".repeat(d.key.length.coerceAtMost(30)),
                                        fontSize = 13f,
                                        lineHeight = 20f,
                                        color = if (d.key.isEmpty()) KY_DIM2 else KY_INK,
                                    )
                                }
                            }
                        }
                        Spacer(modifier = Modifier.width(8.dp))
                        DetailButton(if (d.eye) "隐藏" else "显示", small = true) { d.eye = !d.eye }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text_("3　选择模型", modifier = Modifier.weight(1f), fontSize = 15.5f, weight = 500, serif = true, letterSpacing = 1f, lineHeight = 24f)
                    DetailButton(if (pulling) "拉取中…" else "拉取可用模型", small = true, enabled = !pulling) { doPull() }
                }
                Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    SetLabel("选中的模型")
                    SetField(d.model, { d.model = it; msg = "" },
                        ph = if (d.models.isEmpty()) "模型名称" else "输入关键词筛选，或填写模型名")
                    if (d.pullHint.isNotEmpty()) SetHint(d.pullHint)
                    if (d.models.isNotEmpty()) {
                        SetHint("共 " + d.models.size + " 个")
                        Spacer(Modifier.height(8.dp))
                        val q = d.model.trim()
                        /* 选中的正好是清单里的某一个 ⇒ 显示整份（那一行打勾），别把别的选项藏掉；
                           只有「正在打半个名字」时才用它过滤。 */
                        val exact = d.models.any { it.equals(q, true) }
                        val hit = if (q.isEmpty() || exact) d.models else d.models.filter { it.lowercase().contains(q.lowercase()) }
                        val shown = (if (hit.isEmpty()) d.models else hit).take(40)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .background(settingsFill)
                                .border(Skin.borderW, settingsLine, RoundedCornerShape(8.dp))
                        ) {
                            shown.forEach { m ->
                                val on = m == d.model
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(44.dp)
                                        .tapNoIndication { d.model = m; msg = "" }
                                        .padding(horizontal = 10.dp),
                                    contentAlignment = Alignment.CenterStart,
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text_(
                                            text = m,
                                            fontSize = 13f,
                                            lineHeight = 18f,
                                            color = if (on) KY_ACCENT else KY_INK,
                                            weight = if (on) 500 else 400,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (on) Text_(text = "✓", fontSize = 11f, lineHeight = 16f, color = KY_ACCENT)
                                    }
                                }
                            }
                        }
                        if (d.modelsNote.isNotEmpty()) SetHint(d.modelsNote)
                    }
                    SetHint("也可以按服务商提供的名称手动填写。")
                }
                Spacer(Modifier.height(22.dp))
                Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
                Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                    Row(Modifier.fillMaxWidth().height(44.dp).tapNoIndication {
                        dismissIme()
                        advOpen = !advOpen
                    }, verticalAlignment = Alignment.CenterVertically) {
                        Text_("进阶设置", modifier = Modifier.weight(1f), fontSize = 15f, weight = 500)
                        Text_(if (advOpen) "温度与连接方式  −" else "温度与连接方式  ＋", fontSize = 13f, color = KY_DIM)
                    }
                    if (advOpen) {
                        Spacer(modifier = Modifier.height(6.dp))
                        SetLabel("温度（0.2 更稳、0.8 更活，解卦建议 0.5 左右）")
                        SetField(d.temp, { d.temp = it; msg = "" })
                        Spacer(modifier = Modifier.height(14.dp))
                        SetLabel("连接方式")
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            DetailButton("直连", primary = d.wire == "direct") { d.wire = "direct" }
                            Spacer(modifier = Modifier.width(8.dp))
                            DetailButton("本地中转", primary = d.wire == "proxy") { d.wire = "proxy" }
                        }
                        SetHint("通常使用直连。选择本地中转时，请先启动中转服务。")
                        if (d.wire == "proxy") {
                            Spacer(modifier = Modifier.height(12.dp))
                            SetLabel("中转地址")
                            SetField(d.proxy, { d.proxy = it; msg = "" })
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().padding(vertical = 22.dp), contentAlignment = Alignment.Center) {
                    DetailButton(if (clearArmed) "确认清空配置" else "清空配置", danger = true) {
                        if (!clearArmed) {
                            clearArmed = true
                        } else {
                            clearArmed = false
                            LlmStore.clear()
                            d.reset()
                            msg = "已清空配置"
                            good = true
                            cfgSnap = LlmStore.load()
                        }
                    }
                }
            }
        }
        if (!Platform.imeVisible) {
            val surface = KY_SURFACE.copy(alpha = if (Skin.dark) .86f else .82f)
            Column(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 12.dp)) {
                if (msg.isNotBlank()) {
                    Text_(msg, fontSize = 12f, lineHeight = 19f, color = if (good) KY_ACCENT else settingsWarning,
                        modifier = Modifier.fillMaxWidth().background(surface, RoundedCornerShape(10.dp))
                            .padding(horizontal = 12.dp, vertical = 8.dp), maxLines = 3)
                    Spacer(Modifier.height(6.dp))
                }
                val shape = RoundedCornerShape(18.dp)
                Row(Modifier.fillMaxWidth().clip(shape).background(surface).border(.85.dp, settingsEdge, shape)
                    .padding(5.dp), verticalAlignment = Alignment.CenterVertically) {
                    ModelAction(if (testing) "测试中…" else "测试连接", Modifier.weight(1f),
                        primary = false, enabled = !testing) { doTest() }
                    Spacer(Modifier.width(4.dp))
                    ModelAction("保存", Modifier.weight(1f), primary = true) { doSave() }
                }
            }
        }
    }
}

@Composable
private fun ModelAction(label: String, modifier: Modifier, primary: Boolean, enabled: Boolean = true, action: () -> Unit) {
    Box(modifier.height(44.dp)
        .clip(RoundedCornerShape(13.dp))
        .background(if (primary) KY_ACCENT_BG2 else Color.Transparent)
        .border(.7.dp, if (primary) KY_ACCENT_LINE else Color.Transparent, RoundedCornerShape(13.dp))
        .semantics(mergeDescendants = true) {
            role = Role.Button
            if (enabled) onClick { action(); true }
        }
        .pressSpring(scale = .97f, haptic = enabled) { if (enabled) action() },
        contentAlignment = Alignment.Center) {
        Text_(label, fontSize = 14f, lineHeight = 21f, letterSpacing = .8f,
            weight = if (primary) 600 else 500, color = if (primary) KY_ACCENT else KY_DIM)
    }
}

private data class PvTile(
    val k: String,
    val n: String,
    val note: String,
    val base: String,
    val model: String,
    val custom: Boolean,
)

@Composable
private fun TileCard(
    name: String,
    note: String,
    on: Boolean,
    custom: Boolean,
    delArmed: Boolean,
    modifier: Modifier,
    onDel: (() -> Unit)?,
    onClick: () -> Unit,
) {
    val corner = RoundedCornerShape(12.dp)
    Row(
        modifier.clip(corner).background(if (on) KY_ACCENT_BG2 else settingsFill)
            .border(if (on) 1.dp else .7.dp, if (on) KY_ACCENT.copy(alpha = .52f) else settingsEdge, corner),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {
            role = Role.RadioButton
            selected = on
            onClick { onClick(); true }
        }.pressSpring(scale = .97f, haptic = true, onTap = onClick)
            .padding(start = 11.dp, end = if (custom) 0.dp else 10.dp, top = 8.dp, bottom = 8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(name, modifier = Modifier.weight(1f), fontSize = 14.sp, lineHeight = 20.sp,
                    fontWeight = com.tencent.kuikly.compose.ui.text.font.FontWeight.Medium,
                    color = KY_INK, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (on) Text_("✓", modifier = Modifier.padding(start = 3.dp), fontSize = 12f,
                    lineHeight = 18f, color = KY_ACCENT, weight = 600)
            }
            Spacer(Modifier.height(4.dp))
            Text(note, fontSize = 11.sp, lineHeight = 16.sp, color = KY_DIM,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (custom && onDel != null) {
            Box(Modifier.size(44.dp).tapNoIndication(onDel), contentAlignment = Alignment.Center) {
                Text_(if (delArmed) "删?" else "✕", fontSize = 12f, color = if (delArmed) settingsWarning else KY_DIM)
            }
        }
    }
}
