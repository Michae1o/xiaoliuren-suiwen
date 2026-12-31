package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
import androidx.compose.runtime.setValue
import com.tencent.kuikly.compose.ui.layout.onSizeChanged
import com.tencent.kuikly.compose.ui.layout.ContentScale
import com.tencent.kuikly.compose.ui.platform.LocalDensity
import com.tencent.kuikly.compose.ui.semantics.Role
import com.tencent.kuikly.compose.ui.semantics.onClick
import com.tencent.kuikly.compose.ui.semantics.role
import com.tencent.kuikly.compose.ui.semantics.selected
import com.tencent.kuikly.compose.ui.semantics.semantics
import com.tencent.kuikly.compose.foundation.selection.toggleable
import com.tencent.kuikly.compose.coil3.rememberAsyncImagePainter
import com.tencent.kuikly.compose.foundation.Image
import com.tencent.kuikly.compose.foundation.Canvas
import com.tencent.kuikly.compose.foundation.background
import com.tencent.kuikly.compose.foundation.border
import com.tencent.kuikly.compose.foundation.layout.size
import com.tencent.kuikly.compose.foundation.layout.Box
import com.tencent.kuikly.compose.foundation.layout.Column
import com.tencent.kuikly.compose.foundation.layout.Row
import com.tencent.kuikly.compose.foundation.layout.Spacer
import com.tencent.kuikly.compose.foundation.layout.fillMaxSize
import com.tencent.kuikly.compose.foundation.layout.fillMaxWidth
import com.tencent.kuikly.compose.foundation.layout.height
import com.tencent.kuikly.compose.foundation.layout.padding
import com.tencent.kuikly.compose.foundation.clickable
import com.tencent.kuikly.compose.foundation.layout.width
import com.tencent.kuikly.compose.foundation.lazy.LazyColumn
import com.tencent.kuikly.compose.foundation.lazy.items
import com.tencent.kuikly.compose.foundation.shape.RoundedCornerShape
import com.tencent.kuikly.compose.ui.Alignment
import com.tencent.kuikly.compose.ui.Modifier
import com.tencent.kuikly.compose.ui.draw.clip
import com.tencent.kuikly.compose.ui.unit.dp
import com.tencent.kuikly.compose.animation.core.Animatable
import com.tencent.kuikly.compose.animation.core.animateFloatAsState
import com.tencent.kuikly.compose.animation.core.tween
import com.tencent.kuikly.compose.foundation.gestures.detectHorizontalDragGestures
import com.tencent.kuikly.compose.foundation.layout.offset
import com.tencent.kuikly.compose.ui.geometry.Offset
import com.tencent.kuikly.compose.ui.graphics.Color
import com.tencent.kuikly.compose.ui.text.style.TextAlign
import com.tencent.kuikly.compose.ui.graphics.graphicsLayer
import com.tencent.kuikly.compose.ui.input.pointer.pointerInput

/* ---------------- 偏好 ---------------- */
@Composable
private fun NorthMark(d: SkinDef, modifier: Modifier, thumbnail: Boolean = false) {
    val size = if (thumbnail) "#settings-thumb" else ""
    Image(
        painter = rememberAsyncImagePainter("assets://splash-orbit/${d.key}/north.png$size"),
        contentDescription = null, modifier = modifier,
    )
}

@Composable
internal fun SkinPage() {
    val d = Skin.def
    val threshold = with(LocalDensity.current) { 720.dp.toPx() }
    var compact by remember { mutableStateOf(true) }
    LazyColumn(Modifier.fillMaxSize().onSizeChanged { compact = it.height < threshold }.padding(horizontal = 16.dp)) {
        item { Spacer(Modifier.height(16.dp)) }
        items(SKINS.chunked(2)) { pair ->
            Row(Modifier.fillMaxWidth().padding(bottom = if (compact) 10.dp else 12.dp)) {
                Box(Modifier.weight(1f)) { SkinTile(pair.first(), compact) }
                Spacer(Modifier.width(12.dp))
                Box(Modifier.weight(1f)) { pair.getOrNull(1)?.let { SkinTile(it, compact) } }
            }
        }
        item {
            Row(Modifier.fillMaxWidth()
                .toggleable(value = d.dark, role = Role.Switch, onValueChange = { dark ->
                    if (dark != Skin.dark) Skin.toggleDayNight()
                }).padding(vertical = 15.dp), verticalAlignment = Alignment.CenterVertically) {
                MoonGlyph()
                Text_("深色外观", modifier = Modifier.weight(1f).padding(start = 10.dp), weight = 500)
                GlassSwitch(checked = d.dark, onChange = { dark ->
                    if (dark != Skin.dark) Skin.toggleDayNight()
                })
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
private fun SkinTile(d: SkinDef, compact: Boolean) {
    val on = d.key == Skin.cur
    val shape = RoundedCornerShape(16.dp)
    Box(
        Modifier.fillMaxWidth().height(if (compact) 114.dp else 124.dp)
            .semantics(mergeDescendants = true) {
                role = Role.RadioButton
                selected = on
                onClick { Skin.apply(d.key); true }
            }
            .pressSpring(scale = .965f, haptic = !on) { if (!on) Skin.apply(d.key) }
            .clip(shape).background(d.bg)
            .border(if (on) 1.5.dp else .6.dp, if (on) d.accent else d.ink.copy(alpha = .12f), shape),
    ) {
        // 与背景用同一套雾纹，只绘制静态纹理。
        for (name in themeFogTextures(d.key)) {
            Image(painter = rememberAsyncImagePainter("assets://common/fog/$name.png#settings-thumb"),
                contentDescription = null, contentScale = ContentScale.FillBounds,
                modifier = Modifier.fillMaxSize().graphicsLayer { alpha = if (d.key == "dh") .64f else 1f })
        }
        NorthMark(d, Modifier.align(Alignment.TopEnd).padding(top = 10.dp, end = 12.dp)
            .size(if (compact) 72.dp else 80.dp, if (compact) 49.dp else 54.dp), thumbnail = true)
        if (on) Text_("✓", Modifier.align(Alignment.TopStart).padding(top = 10.dp, start = 13.dp),
            fontSize = 15f, lineHeight = 19f, weight = 600, color = d.accent)
        Column(Modifier.align(Alignment.BottomStart).padding(start = 14.dp, bottom = 11.dp)) {
            Text_(d.name, fontSize = 18f, lineHeight = 24f, weight = 500, color = d.ink, letterSpacing = 1.2f, serif = true)
            Spacer(Modifier.height(3.dp))
            Text_(d.tag, fontSize = 12f, lineHeight = 17f, color = d.dim)
        }
    }
}

@Composable
internal fun MotionPage() {
    val level = Skin.fogLevel
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        item {
            SetSecTitle("背景雾气", top = 12)
            // 预览沿用整页雾景，避免重复绘制和重复保存动画进度。
            Box(Modifier.fillMaxWidth().height(155.dp), contentAlignment = Alignment.Center) {
                NorthMark(Skin.def, Modifier.size(145.dp, 105.dp))
            }
            Spacer(Modifier.height(12.dp))
            FogLevelControl()
            val hint = when {
                level == 0 -> "淡雾静置，减少动态消耗。"
                UiMotion.reduced -> "已跟随系统减弱动效，雾景暂时静止。"
                Skin.fogFrozen -> "已停在当前画面，关闭冻结后继续流动。"
                level == 1 -> "雾气沿平滑路径缓缓游移。"
                !realtimeFogAvailable() -> "当前系统使用轻柔流动，实时流雾需要 Android 13 或以上。"
                else -> "雾形持续变化、交织流动。"
            }
            SetHint(hint)
            if (level > 0) {
                Spacer(Modifier.height(12.dp))
                FogFreezeControl()
            }
            Box(Modifier.fillMaxWidth().padding(top = 20.dp).height(.5.dp).background(settingsLine))
            SetSecTitle("操作触感", top = 22)
            val enabled = Platform.hapticsEnabled
            Row(Modifier.fillMaxWidth()
                .toggleable(value = enabled, role = Role.Switch, onValueChange = Platform::updateHaptics)
                .padding(horizontal = 4.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                SettingsMark(SettingsPage.MOTION)
                Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                    Text_("震动反馈", fontSize = 15f, lineHeight = 22f, weight = 500)
                    Text_("点按、滑动和起卦时震动。", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
                }
                GlassSwitch(checked = enabled, onChange = Platform::updateHaptics)
            }
            Spacer(Modifier.height(38.dp))
        }
    }
}

/* ---------------- 数据 ---------------- */
@Composable
internal fun DataPage(cleanup: Boolean) {
    var msg by remember { mutableStateOf("") }
    var ver by remember { mutableStateOf(0) }
    val caseN = remember(ver, RecStore.caseRevision) { RecStore.load().size }
    val ruleN = remember(ver, RecStore.ruleRevision) { RecStore.loadRules().size }
    fun export(title: String, count: Int, data: String) {
        exportAsk("道家小六壬-$title.json", data) { path ->
            msg = if (path == null) "未保存文件。" else "已导出 $title（$count）至 $path"
            Session.say(msg)
        }
    }

    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        if (!cleanup) item {
            SetSecTitle("导出本机数据", top = 12)
            Text_("卦例和准则分别保存为 JSON 文件。", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
            Spacer(Modifier.height(16.dp))
            Row(Modifier.fillMaxWidth()) {
                ExportCard(Modifier.weight(1f), "卦例本", caseN, "则") {
                    export("卦例本", caseN, RecStore.exportCasesText())
                }
                Spacer(Modifier.width(12.dp))
                ExportCard(Modifier.weight(1f), "准则", ruleN, "条") {
                    export("准则", ruleN, RecStore.exportRulesText())
                }
            }
            SetSecTitle("保存位置", top = 22)
            ExportLocation()
            SetSecTitle("从备份恢复", top = 22)
            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                Text_("选择早期版本或其他设备导出的卦例本或准则文件。", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
                Spacer(Modifier.height(14.dp))
                DetailButton("导入", modifier = Modifier.fillMaxWidth(), primary = true) {
                    Platform.pickText?.invoke { txt ->
                        if (txt == null) {
                            msg = "没读到文件（可能取消了）。"
                        } else {
                            val plain = txt.trimStart('\uFEFF', ' ', '\n', '\r', '\t')
                            var cases: List<com.xlr.k.judge.Rec> = emptyList()
                            var rules: List<com.xlr.k.judge.Rec> = emptyList()
                            try {
                                if (plain.startsWith("[")) {
                                    for (r in com.xlr.k.judge.parseRows(plain)) {
                                        if ((r["rule"] ?: "").isNotEmpty()) rules = rules + r
                                        else if (r.containsKey("q") || r.containsKey("gua")) cases = cases + r
                                    }
                                } else {
                                    cases = com.xlr.k.judge.parseRows(com.xlr.k.judge.sliceArray(plain, "cases"))
                                    rules = com.xlr.k.judge.parseRows(com.xlr.k.judge.sliceArray(plain, "rules"))
                                }
                            } catch (e: Throwable) {
                                msg = "这个文件不是本应用导出的 JSON。"
                                ver++
                                return@invoke
                            }
                            if (cases.isEmpty() && rules.isEmpty()) {
                                msg = "这个文件里没有卦例，也没有准则。"
                            } else {
                                val nc = RecStore.mergeCases(cases)
                                val nr = RecStore.mergeRules(rules)
                                msg = "✓ 导入 " + nc + " 则卦例、" + nr + " 条准则（重复的跳过了）"
                                Session.say(msg)
                            }
                        }
                        ver++
                    }
                }
                SetHint("只合并新记录，自动跳过重复项，已有内容会保留。")
            }
        }
        if (cleanup) item {
            val dead = remember(ver, RecStore.caseRevision) { RecStore.loadDeleted().size }
            StorageSettings(caseN, dead, ruleN) { result ->
                msg = result
                Session.say(result)
                ver++
            }
        }
        item {
            if (msg.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                DetailPanel { Text_(msg, fontSize = 13f, lineHeight = 20f, color = KY_DIM) }
            }
            Spacer(Modifier.height(36.dp))
        }
    }
}

@Composable
private fun ExportLocation() {
    var location by remember { mutableStateOf(Platform.exportDirLabel?.invoke()) }
    DetailPanel {
        Text_(location ?: "导出时选择保存位置", fontSize = 13f, lineHeight = 20f, color = KY_DIM)
        Spacer(Modifier.height(12.dp))
        Row(Modifier.fillMaxWidth()) {
            DetailButton(if (location == null) "选文件夹" else "改位置", Modifier.weight(1f), small = true) {
                Platform.pickExportDir?.invoke { if (it != null) location = it }
            }
            Spacer(Modifier.width(10.dp))
            DetailButton("打开文件夹", Modifier.weight(1f), enabled = location != null, small = true) {
                Platform.openExportDir?.invoke()
            }
        }
        if (location != null) {
            Spacer(Modifier.height(8.dp))
            DetailButton("恢复默认", Modifier.fillMaxWidth(), small = true) {
                Platform.resetExportDir?.invoke()
                location = null
            }
        }
    }
}

@Composable
private fun ExportCard(modifier: Modifier, title: String, count: Int, unit: String, export: () -> Unit) {
    DetailPanel(modifier, inset = 14) {
        Text_(title, fontSize = 14f, weight = 500, color = KY_ACCENT)
        Spacer(Modifier.height(10.dp))
        Quantity(count, unit)
        Spacer(Modifier.height(14.dp))
        DetailButton("导出", Modifier.fillMaxWidth(), enabled = count > 0, onClick = export)
    }
}

@Composable
private fun Quantity(count: Int, unit: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        val large = count < 10000
        Text_(count.toString(), fontSize = if (large) 27f else 17f, lineHeight = 34f, weight = 600, maxLines = 1)
        Text_(unit, modifier = Modifier.padding(start = 4.dp, top = 6.dp), fontSize = 12f, color = KY_DIM)
    }
}

private enum class CleanupAction { CASES, RULES, RESET }

@Composable
private fun StorageSettings(cases: Int, dead: Int, rules: Int, done: (String) -> Unit) {
    var armed by remember { mutableStateOf<CleanupAction?>(null) }
    LaunchedEffect(armed, cases, rules) {
        if (armed != null) {
            kotlinx.coroutines.delay(4000)
            armed = null
        }
    }
    fun request(action: CleanupAction) {
        if (armed != action) {
            armed = action
            return
        }
        armed = null
        when (action) {
            CleanupAction.CASES -> {
                RecStore.clearAll()
                done("卦例本已移入回收站")
            }
            CleanupAction.RULES -> {
                RecStore.clearRules()
                done("准则已清空，卦例已保留")
            }
            CleanupAction.RESET -> {
                LlmStore.clear()
                LlmDraft.reset()
                Platform.updateHaptics(true)
                RecStore.wipeCases()
                done("已重置，准则已保留")
            }
        }
    }
    SetSecTitle("本机记录", top = 12)
    Row(Modifier.fillMaxWidth().background(settingsFill, RoundedCornerShape(10.dp)).padding(vertical = 19.dp),
        verticalAlignment = Alignment.CenterVertically) {
        listOf("卦例" to cases, "回收站" to dead, "准则" to rules).forEachIndexed { index, entry ->
            if (index != 0) Box(Modifier.width(.5.dp).height(38.dp).background(KY_CARD_LINE))
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Quantity(entry.second, if (index == 2) "条" else "则")
                Text_(entry.first, fontSize = 13f, lineHeight = 22f, color = KY_DIM)
            }
        }
    }
    SetSecTitle("清理数据", top = 22)
    DetailPanel {
        DataActionRow("卦例本", "移入回收站后可以恢复。", armed == CleanupAction.CASES, cases > 0, false) {
            request(CleanupAction.CASES)
        }
        Box(Modifier.fillMaxWidth().padding(vertical = 14.dp).height(.5.dp).background(settingsLine))
        DataActionRow("准则", "永久删除，卦例不受影响。", armed == CleanupAction.RULES, rules > 0, true) {
            request(CleanupAction.RULES)
        }
    }
    Spacer(Modifier.height(22.dp))
    Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
    Column(Modifier.fillMaxWidth().padding(top = 20.dp)) {
        Text_("全部重置", fontSize = 16f, lineHeight = 24f, weight = 600, color = settingsWarning)
        SetHint("永久删除卦例和回收站内容，清空模型配置，重置震动反馈。准则会保留。")
        Spacer(Modifier.height(14.dp))
        DetailButton(if (armed == CleanupAction.RESET) "确认重置" else "重置", Modifier.fillMaxWidth(), danger = true) {
            request(CleanupAction.RESET)
        }
    }
}

/* 导出：先弹系统「保存到…」让用户自己挑位置；宿主没实现（老 ROM / 没有文件选择器）
   就退回写固定「下载/道家小六壬/」。done 拿到的是给用户看的文件名，取消或失败为 null。 */
private fun exportAsk(name: String, body: String, done: (String?) -> Unit) {
    val asFn = Platform.saveFileAs
    if (asFn != null) asFn(name, body, done) else done(Platform.saveFile?.invoke(name, body))
}

@Composable
private fun DataActionRow(title: String, sub: String, armed: Boolean, enabled: Boolean, permanent: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text_(title, fontSize = 15f, lineHeight = 22f, weight = 500)
            Text_(sub, fontSize = 13f, lineHeight = 20f, color = KY_DIM)
        }
        Spacer(Modifier.width(12.dp))
        DetailButton(if (armed) "确认清空" else "清空", enabled = enabled, small = true, danger = permanent, onClick = onClick)
    }
}

/* ---------------- 关于 ---------------- */
@Composable
internal fun AboutPage() {
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }
    var ready by remember { mutableStateOf<UpdItem?>(null) }

    LazyColumn(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
        item {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                NorthMark(Skin.def, Modifier.size(110.dp, 84.dp))
                Spacer(Modifier.height(8.dp))
                Text_("遂问", fontSize = 28f, lineHeight = 38f, letterSpacing = 5f, weight = 600, serif = true)
                Text_("v" + (Platform.version ?: "0.1"), fontSize = 13f, lineHeight = 26f, color = KY_DIM)
            }
            Spacer(Modifier.height(22.dp))
            Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
            Row(Modifier.fillMaxWidth().padding(vertical = 17.dp),
                verticalAlignment = Alignment.CenterVertically) {
                listOf("无事不卦", "心动即卦", "一事不二卦").forEachIndexed { index, principle ->
                    if (index != 0) Box(Modifier.width(.5.dp).height(15.dp).background(KY_CARD_LINE))
                    Text_(principle, modifier = Modifier.weight(1f), fontSize = 14f, lineHeight = 21f,
                        weight = 500, serif = true, color = KY_ACCENT, align = TextAlign.Center)
                }
            }
            Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
            Spacer(Modifier.height(14.dp))
            /* 仅支持应用内更新的版本显示。 */
            if (Upd.available) {
                Column(Modifier.fillMaxWidth()) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text_("版本更新", modifier = Modifier.weight(1f), fontSize = 15f, weight = 500)
                        DetailButton(
                            label = if (busy) "请稍等…" else if (ready != null) "立即更新" else "检查更新",
                            primary = ready != null,
                            enabled = !busy,
                            onClick = {
                                if (busy) return@DetailButton
                                val it = ready
                                if (it != null) {
                                    /* 第二次点：真下载，下完交系统安装器 */
                                    busy = true
                                    msg = ""
                                    scope.launch {
                                        try {
                                            val p = Upd.download(it)
                                            busy = false
                                            msg = "已下好，正在打开系统安装器…"
                                            try {
                                                Upd.install(p)
                                            } catch (e2: Exception) {
                                                msg = e2.message ?: "打不开系统安装器"
                                            }
                                        } catch (e: Exception) {
                                            busy = false
                                            msg = e.message ?: "下载失败，稍后再试"
                                        }
                                    }
                                } else {
                                    busy = true
                                    msg = ""
                                    scope.launch {
                                        try {
                                            val n = Upd.check()
                                            busy = false
                                            if (n == null) {
                                                msg = "已是最新版本（v" + (Platform.version ?: "?") + "）"
                                                ready = null
                                            } else {
                                                ready = n
                                                msg = "发现新版本 v" + (n.versionName.ifEmpty { "" + n.versionCode }) +
                                                    "　点「立即更新」下载"
                                            }
                                        } catch (e: Exception) {
                                            busy = false
                                            ready = null
                                            msg = e.message ?: "暂时连不上更新服务，稍后再试"
                                        }
                                    }
                                }
                            },
                        )
                    }
                    if (msg.isNotEmpty()) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Text_(text = msg, fontSize = 11.5f, lineHeight = 19f, color = KY_ACCENT, weight = 500)
                    }
                }
            }

            Spacer(Modifier.height(12.dp))
            Text_(
                text = "本软件以邵一尘先生的小六壬神通·卜法卷为基础，部分功能及生成内容由人工智能技术辅助完成，结果仅供参考。所有内容仅供交流、学习使用，不用于商业用途；如涉及版权争议，请权利人联系删除，造成不便敬请谅解。",
                fontSize = 13f, lineHeight = 22f, color = KY_DIM,
            )
            Spacer(Modifier.height(22.dp))
            Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
            Column(Modifier.fillMaxWidth().padding(top = 18.dp)) {
                SetSecTitle("回观 · 星图与口径", top = 0)
                Text_(
                    "宋代皇祐天图复原（约 1052 年）。星官与宿距：孙殳玮，Stellarium 中国宋代星空 v26.2；星位与星等：David Nash / Astronomy Nexus，HYG v4.1。星图数据及衍生图以 CC BY-SA 4.0 授权，并非实时星空。",
                    fontSize = 13f, lineHeight = 21f, color = KY_DIM,
                )
                Spacer(modifier = Modifier.height(7.dp))
                Text_(
                    "回观只读本机卦例；历史星点与卦例亮点分开。卦例亮点超过 72 枚时做抽样，显示的统计数字仍是全量。",
                    fontSize = 13f, lineHeight = 21f, color = KY_DIM,
                )
                Spacer(modifier = Modifier.height(8.dp))
                DetailButton("宋代星空数据 ↗", Modifier.fillMaxWidth(), small = true) {
                    Platform.openUrl?.invoke("https://github.com/Stellarium/stellarium/blob/v26.2/skycultures/chinese_song_dynasty/description.md")
                }
                Spacer(modifier = Modifier.height(4.dp))
                DetailButton("HYG 星表 ↗", Modifier.fillMaxWidth(), small = true) {
                    Platform.openUrl?.invoke("https://github.com/astronexus/HYG-Database/blob/main/hyg/README.md")
                }
                Spacer(modifier = Modifier.height(4.dp))
                DetailButton("CC BY-SA 4.0 许可 ↗", Modifier.fillMaxWidth(), small = true) {
                    Platform.openUrl?.invoke("https://creativecommons.org/licenses/by-sa/4.0/")
                }
            }
            Spacer(Modifier.height(20.dp))
            Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
            Column(Modifier.fillMaxWidth().padding(top = 18.dp)) {
                SetSecTitle("免责声明", top = 0)
                listOf(
                    "本软件是传统术数文化的学习与自用工具。起卦、排盘、本机速断与模型断辞都只是按这套体系的推演，不构成预测、承诺或任何专业意见；请当作参考，不必据此替自己做重大决定。",
                    "医疗、诉讼、投资、婚育、就业这类专业事项，请找有资质的专业人士；本软件的输出不能替代他们的判断，也不该被用来拖延就诊或决策。",
                    "模型断辞由你自己配置的第三方模型服务生成，作者无法预知、也无法控制它写了什么；其中若有错漏、偏差或不当表述，作者不承担责任。",
                    "请勿在「所问」「背景」里填身份证号、银行卡号、病历等敏感个人信息 —— 你填的内容会随请求发送给你自己配置的那家服务商。",
                    "本软件按「现状」提供，不承诺无缺陷、不承诺永久可用。因使用本软件（含模型输出有误、服务中断、记录丢失）造成的任何直接或间接损失，由使用者自行承担。",
                    "请在所在地法律与公序良俗的范围内使用；不得用它行骗、敛财，或做其他违法的事。",
                ).forEachIndexed { index, text ->
                    Row(Modifier.fillMaxWidth().padding(top = 10.dp)) {
                        Text_((index + 1).toString().padStart(2, '0'), fontSize = 12f, lineHeight = 21f,
                            weight = 600, color = KY_ACCENT, modifier = Modifier.width(30.dp))
                        Text_(text, fontSize = 13f, lineHeight = 21f, color = KY_DIM, modifier = Modifier.weight(1f))
                    }
                }
            }
            Spacer(Modifier.height(36.dp))
        }
    }
}

/* ---------------- 常见问题 ---------------- */
@Composable
internal fun FaqPage() {
    var query by remember { mutableStateOf("") }
    var openQ by remember { mutableStateOf("") }
    val term = query.trim()
    val found = remember(term) {
        FAQ_ITEMS.filter { term.isEmpty() || it.q.contains(term, ignoreCase = true) || it.a.contains(term, ignoreCase = true) }
    }
    fun search(value: String) {
        query = value
        openQ = ""
    }
    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp).padding(top = 12.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { SetField(query, ::search, ph = "搜索问题或关键词") }
            if (query.isNotEmpty()) {
                Spacer(Modifier.width(8.dp))
                DetailButton("清空", small = true) { search("") }
            }
        }
        Row(Modifier.fillMaxWidth().padding(vertical = 12.dp)) {
            listOf("Key", "连接", "解卦", "卦例").forEachIndexed { index, tag ->
                val on = term == tag
                if (index > 0) Spacer(Modifier.width(8.dp))
                Box(Modifier.weight(1f).height(44.dp).pressSpring(scale = .97f, haptic = true) {
                    dismissIme()
                    search(if (on) "" else tag)
                }, contentAlignment = Alignment.Center) {
                    Text_(tag, fontSize = 13f, weight = 500, color = if (on) KY_ACCENT else KY_DIM)
                    if (on) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(2.dp).background(KY_ACCENT))
                }
            }
        }
        androidx.compose.runtime.key(term) {
            LazyColumn(Modifier.fillMaxSize()) {
                if (found.isEmpty()) item {
                    Column(Modifier.fillMaxWidth().padding(vertical = 44.dp),
                        horizontalAlignment = Alignment.CenterHorizontally) {
                        SettingsMark(SettingsPage.FAQ)
                        SetSecTitle("没有匹配的问题", top = 12)
                        DetailButton("查看全部") { dismissIme(); search("") }
                    }
                } else item {
                    Text_((if (term.isEmpty()) "全部问题" else "搜索结果") + " · " + found.size,
                        fontSize = 13f, color = KY_DIM, modifier = Modifier.padding(bottom = 10.dp))
                }
                items(found) { question ->
                    val on = openQ == question.q
                    fun toggle() {
                        dismissIme()
                        openQ = if (on) "" else question.q
                    }
                    Column(Modifier.fillMaxWidth()
                        .semantics(mergeDescendants = true) {
                            role = Role.Button
                            onClick { toggle(); true }
                        }.tapSwallow { toggle() }.padding(vertical = 17.dp)) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text_(question.q, modifier = Modifier.weight(1f), fontSize = 14.5f,
                                lineHeight = 22f, weight = if (on) 600 else 500)
                            Spacer(Modifier.width(12.dp))
                            Text_(if (on) "−" else "＋", fontSize = 15f, lineHeight = 22f, color = KY_ACCENT)
                        }
                        if (on) {
                            Spacer(Modifier.height(12.dp))
                            Text_(question.a, fontSize = 13f, lineHeight = 21f, color = KY_DIM)
                        }
                    }
                    Box(Modifier.fillMaxWidth().height(.5.dp).background(settingsLine))
                }
                item { Spacer(Modifier.height(38.dp)) }
            }
        }
    }
}

/* ---------------- 联系与反馈 ---------------- */
@Composable
internal fun ContactPage() {
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
        item {
            SetSecTitle("反馈", top = 0)
            Text_(text = "问题与建议请提到仓库的 Issues。", fontSize = 12f, lineHeight = 21f, color = KY_DIM)
            Spacer(Modifier.height(24.dp))
            SetSecTitle("反馈前准备", top = 0)
            DetailPanel {
                val version = Platform.version.orEmpty()
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text_("Android  v" + version, fontSize = 14f, lineHeight = 21f, weight = 500,
                        modifier = Modifier.weight(1f))
                    DetailButton("复制版本", small = true, enabled = version.isNotEmpty()) {
                        Platform.copy?.let { copy ->
                            copy("遂问 Android v" + version)
                            Session.say("已复制版本信息")
                        }
                    }
                }
                SetHint("请附上操作步骤或截图，记得遮住 API Key 和私人卦例。")
            }
            Spacer(Modifier.height(24.dp))
            SetSecTitle("开源仓库", top = 0)
            Text_(text = "源码就是本仓库", fontSize = 12f, lineHeight = 21f, color = KY_DIM)
            Spacer(Modifier.height(36.dp))
        }
    }
}

@Composable
private fun ContactRow(purpose: String, account: String) {
    Spacer(Modifier.height(12.dp))
    Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            SettingsMark(SettingsPage.CONTACT)
            Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                Text_(purpose, fontSize = 13f, lineHeight = 20f, color = KY_DIM)
                Text_(account, fontSize = 16f, lineHeight = 26f, weight = 600)
            }
            DetailButton("复制", small = true) {
                Platform.copy?.let { copy -> copy(account); Session.say("已复制微信号") }
            }
        }
    }
}

@Composable
private fun RepositoryCard(name: String, url: String) {
    fun visit() { Platform.openUrl?.invoke(url) }
    Column(Modifier.fillMaxWidth().padding(vertical = 10.dp).semantics(mergeDescendants = true) {
        role = Role.Button
        onClick { visit(); true }
    }.pressSpring(haptic = true) { visit() }) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            SettingsMark(SettingsPage.ABOUT)
            Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                Text_("在 GitHub 查看源码", fontSize = 15f, lineHeight = 23f, weight = 600)
                Text_(name, fontSize = 13f, lineHeight = 20f, color = KY_DIM)
            }
            Text_("↗", fontSize = 18f, color = KY_ACCENT)
        }
    }
}

/** 纯色半透明轨道。点按由整行处理，横拖由滑块处理，取消拖动不改变开关。 */
@Composable
internal fun GlassSwitch(checked: Boolean, confirmExternally: Boolean = false, onChange: (Boolean) -> Unit) {
    val trackW = 44.dp
    val trackH = 26.dp
    val padD = 3.dp
    val knobD = 20.dp
    /* 旋钮能走的距离：44 - 20 - 3×2 = 18dp */
    val travel = trackW - knobD - padD * 2
    val shape = RoundedCornerShape(999.dp)
    val p = remember { Animatable(if (checked) 1f else 0f) }
    var dragging by remember { mutableStateOf(false) }
    val reduced = UiMotion.reduced
    val press by animateFloatAsState(if (dragging && !reduced) 1f else 0f, tween(if (reduced) 0 else 120, easing = KY_EASE_OUT))
    val latestChecked by rememberUpdatedState(checked)
    val latestOnChange by rememberUpdatedState(onChange)
    var dragPosition by remember { mutableStateOf<Float?>(null) }
    var request by remember { mutableStateOf(0) }
    val visiblePosition = dragPosition ?: p.value
    // Kuikly 的连续 background 会互相替换，先合成滑轨色，关闭时仍然有清晰轨道。
    val trackColor = Color(
        KY_INK.red + (KY_ACCENT.red - KY_INK.red) * visiblePosition,
        KY_INK.green + (KY_ACCENT.green - KY_INK.green) * visiblePosition,
        KY_INK.blue + (KY_ACCENT.blue - KY_INK.blue) * visiblePosition,
        .19f + .61f * visiblePosition,
    )

    // 拖动直接写可见位置，松手后才有一个协程负责落位。取消手势不改开关值。
    LaunchedEffect(checked, dragging, request, reduced) {
        if (dragging) return@LaunchedEffect
        val from = dragPosition
        if (from != null) {
            p.snapTo(from)
            if (dragging || dragPosition != from) return@LaunchedEffect
            dragPosition = null
            // 通知开关要等宿主确认，期间不反向回弹。
            if (confirmExternally && (from >= .5f) != checked) kotlinx.coroutines.delay(250)
        }
        val target = if (checked) 1f else 0f
        if (reduced) p.snapTo(target)
        else if (p.value != target) p.animateTo(target, tween(200, easing = KY_EASE_OUT))
    }

    Box(
        modifier = Modifier
            .size(trackW, trackH)
            .clip(shape)
            .background(trackColor).border(.6.dp, settingsLine, shape)
            .pointerInput(Unit) {
                val travelPx = travel.toPx().coerceAtLeast(1f)
                detectHorizontalDragGestures(
                    onDragStart = {
                        dragPosition = dragPosition ?: p.value
                        dragging = true
                    },
                    onHorizontalDrag = { _, amount ->
                        dragPosition = ((dragPosition ?: p.value) + amount / travelPx).coerceIn(0f, 1f)
                    },
                    onDragEnd = {
                        dragging = false
                        val on = (dragPosition ?: p.value) >= 0.5f
                        if (on != latestChecked) latestOnChange(on)
                        request++
                    },
                    onDragCancel = {
                        dragging = false
                        request++
                    },
                )
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(
            modifier = Modifier
                .offset(x = padD + travel * visiblePosition)
                .size(knobD)
                .graphicsLayer {
                    scaleX = 1f + 0.06f * press
                    scaleY = 1f + 0.06f * press
                }
                .clip(shape)
                .background(if (Skin.dark && visiblePosition > .5f) KY_ON_ACCENT else Color.White)
        )
    }
}

/** Three discrete stops; direct manipulation while dragging, eased settling on release. */
@Composable
private fun FogLevelControl() {
    val level = Skin.fogLevel
    val position = remember { Animatable(level.toFloat()) }
    var dragging by remember { mutableStateOf(false) }
    var dragPosition by remember { mutableStateOf<Float?>(null) }
    var request by remember { mutableStateOf(0) }
    val reduced = UiMotion.reduced
    var widthPx by remember { mutableStateOf(0f) }
    val latestLevel by rememberUpdatedState(level)
    val easing = com.tencent.kuikly.compose.animation.core.CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
    LaunchedEffect(level, request, dragging, reduced) {
        if (!dragging) {
            // Seed the settle from the last actual finger position, even if drag end was in the same frame.
            val from = dragPosition
            if (from != null) {
                position.snapTo(from)
                if (dragging || dragPosition != from) return@LaunchedEffect
                dragPosition = null
            }
            if (reduced) position.snapTo(level.toFloat())
            else if (position.value != level.toFloat()) position.animateTo(level.toFloat(), tween(360, easing = easing))
        }
    }
    fun settle(target: Int) {
        Skin.updateFogLevel(target)
        request++ // A canceled drag or retap may target the already selected stop.
    }

    val visiblePosition = dragPosition ?: position.value
    val trackLine = settingsLine
    val activeInk = KY_ACCENT
    Box(Modifier.fillMaxWidth().height(42.dp)
        .onSizeChanged { widthPx = it.width.toFloat() }
        .pointerInput(Unit) {
            detectHorizontalDragGestures(
                onDragStart = {
                    dragPosition = dragPosition ?: position.value
                    dragging = true
                },
                onHorizontalDrag = { _, amount ->
                    if (widthPx > 0f) {
                        dragPosition = ((dragPosition ?: position.value) + amount / (widthPx / 3f)).coerceIn(0f, 2f)
                    }
                },
                onDragEnd = {
                    dragging = false
                    settle(kotlin.math.round(dragPosition ?: position.value).toInt().coerceIn(0, 2))
                },
                onDragCancel = {
                    dragging = false
                    settle(latestLevel)
                },
            )
        },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            if (size.width <= 0f || size.height <= 0f) return@Canvas
            val cell = size.width / 3f
            val y = size.height - 1.dp.toPx()
            drawLine(trackLine, Offset(0f, y), Offset(size.width, y), strokeWidth = .5.dp.toPx())
            val left = cell * visiblePosition.coerceIn(0f, 2f)
            drawLine(activeInk, Offset(left, y), Offset(left + cell, y), strokeWidth = 2.dp.toPx())
        }
        Row(Modifier.fillMaxSize()) {
            listOf("静态雾景", "轻柔流动", "实时流雾").forEachIndexed { index, title ->
                Box(Modifier.weight(1f).height(42.dp)
                    .clickable { settle(index) }, contentAlignment = Alignment.Center) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text_(title, fontSize = 13.5f, lineHeight = 20f,
                            weight = if (level == index) 600 else 400,
                            color = if (level == index) activeInk else KY_DIM)
                    }
                }
            }
        }
    }
}


/** Freeze is a separate, explained control for the currently selected moving tier. */
@Composable
private fun FogFreezeControl() {
    val level = Skin.fogLevel
    val frozen = Skin.isFogFrozen(level)
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
            .toggleable(value = frozen, role = Role.Switch, onValueChange = { enabled ->
                if (enabled != Skin.isFogFrozen(Skin.fogLevel)) Skin.toggleFogFrozen(Skin.fogLevel)
            })
            .padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).padding(end = 14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text_("冻结雾气", fontSize = 14.5f, lineHeight = 24f, weight = 500)
                Spacer(Modifier.width(8.dp))
                Text_(if (frozen) "已冻结" else if (UiMotion.reduced) "已暂停" else "流动中", fontSize = 10f, lineHeight = 18f,
                    weight = if (frozen) 600 else 400,
                    color = if (frozen) KY_ACCENT else KY_DIM2)
            }
        }
        GlassSwitch(checked = frozen, onChange = { enabled ->
            if (enabled != Skin.isFogFrozen(Skin.fogLevel)) Skin.toggleFogFrozen(Skin.fogLevel)
        })
    }
}
