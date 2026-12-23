package com.xlr.k.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import com.tencent.kuikly.compose.ui.graphics.Color
import platform.Foundation.NSNotificationCenter
import platform.Foundation.NSOperationQueue

/* 皮肤菜单浮层（iOS 侧桥接到原生 SwiftUI 液态玻璃浮层 `NativeSkinMenu.swift`）。
   数据源仍以 Kotlin 的 `SKINS` 为唯一真源：通过 `xlrSkinMenu` 推 JSON 与开关态给 Swift，
   用户点选或点外部关闭时，Swift 回传 `xlrSkinMenuPick`。 */
@Composable
internal fun SkinMenuOverlay() {
    DisposableEffect(Unit) {
        val obs = NSNotificationCenter.defaultCenter.addObserverForName(
            "xlrSkinMenuPick",
            null,
            NSOperationQueue.mainQueue,
        ) { note ->
            val key = note?.userInfo?.get("key")?.toString().orEmpty()
            if (key.isNotEmpty()) {
                Skin.apply(key)
            }
            Session.skinMenuOpen = false
        }
        onDispose {
            NSNotificationCenter.defaultCenter.removeObserver(obs)
        }
    }

    LaunchedEffect(Session.skinMenuOpen, Skin.cur) {
        NSNotificationCenter.defaultCenter.postNotificationName(
            "xlrSkinMenu",
            null,
            mapOf(
                "open" to Session.skinMenuOpen,
                "cur" to Skin.cur,
                "items" to buildSkinsJson(),
            ),
        )
    }
}

private fun argbLong(c: Color): Long {
    val a = (c.alpha * 255f + 0.5f).toInt().coerceIn(0, 255).toLong()
    val r = (c.red * 255f + 0.5f).toInt().coerceIn(0, 255).toLong()
    val g = (c.green * 255f + 0.5f).toInt().coerceIn(0, 255).toLong()
    val b = (c.blue * 255f + 0.5f).toInt().coerceIn(0, 255).toLong()
    return (a shl 24) or (r shl 16) or (g shl 8) or b
}

private fun escJson(s: String): String =
    s.replace("\\", "\\\\").replace("\"", "\\\"")

private fun buildSkinsJson(): String = buildString {
    append('[')
    SKINS.forEachIndexed { idx, d ->
        if (idx > 0) append(',')
        append("{\"k\":\"").append(escJson(d.key))
            .append("\",\"n\":\"").append(escJson(d.name))
            .append("\",\"t\":\"").append(escJson(d.tag))
            .append("\",\"bg\":").append(argbLong(d.bg))
            .append(",\"sf\":").append(argbLong(d.surface))
            .append(",\"ac\":").append(argbLong(d.accent))
            .append('}')
    }
    append(']')
}
