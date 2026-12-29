package com.xlr.k.widget

import android.graphics.Color

/**
 * 小组件八皮肤「三维光学琉璃」色板（与 iOS `WidgetPalette.swift` 逐色对齐）。
 */
internal data class WidgetPalette(
    val key: String,
    val name: String,
    val dark: Boolean,
    val bgTop: Int,
    val bgBottom: Int,
    val frostTopLeft: Int,
    val frostBottomRight: Int,
    val ink: Int,
    val dim: Int,
    val dim2: Int,
    val reticle: Int,
    val constellation: Int,
    val starGlow: Int,
    val starCore: Int,
    val ok: Int,
    val warn: Int,
    val bad: Int,
) {
    val isLightEngraved: Boolean get() = !dark

    companion object {
        private fun hex(rgb: Int, alpha: Float = 1f): Int {
            val a = (alpha.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
            return Color.argb(a, (rgb shr 16) and 0xFF, (rgb shr 8) and 0xFF, rgb and 0xFF)
        }

        fun withAlpha(color: Int, factor: Float): Int {
            val a = ((Color.alpha(color) * factor).toInt()).coerceIn(0, 255)
            return Color.argb(a, Color.red(color), Color.green(color), Color.blue(color))
        }

        fun alpha(color: Int, alpha: Float): Int {
            val a = (alpha.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
            return Color.argb(a, Color.red(color), Color.green(color), Color.blue(color))
        }

        val all: List<WidgetPalette> = listOf(
            WidgetPalette(
                key = "hei", name = "黑夜", dark = true,
                bgTop = hex(0x1E273B), bgBottom = hex(0x0E1320),
                frostTopLeft = hex(0x6D84B8, 0.28f), frostBottomRight = hex(0xD8B979, 0.10f),
                ink = hex(0xF6F3EB), dim = hex(0xC5CAD8), dim2 = hex(0x8D95AA),
                reticle = hex(0xDCE4F7, 0.15f), constellation = hex(0xEFE3C8, 0.56f),
                starGlow = hex(0xF3CF82), starCore = hex(0xFFFDF8),
                ok = hex(0xF3CF82), warn = hex(0xD6C39A), bad = hex(0xE08A7E),
            ),
            WidgetPalette(
                key = "mg", name = "莫高窟", dark = true,
                bgTop = hex(0x2B1C14), bgBottom = hex(0x140C08),
                frostTopLeft = hex(0xE5B751, 0.22f), frostBottomRight = hex(0x4E8594, 0.15f),
                ink = hex(0xF7ECDA), dim = hex(0xCEBA9E), dim2 = hex(0x9A856B),
                reticle = hex(0xF4E2C6, 0.15f), constellation = hex(0xF2D9A6, 0.56f),
                starGlow = hex(0x68CEC9), starCore = hex(0xF5FFFE),
                ok = hex(0x68CEC9), warn = hex(0xF5C765), bad = hex(0xD86B5E),
            ),
            WidgetPalette(
                key = "glass", name = "梦幻", dark = false,
                bgTop = hex(0xECE9F8), bgBottom = hex(0xDDD9F0),
                frostTopLeft = hex(0xFFFFFF, 0.72f), frostBottomRight = hex(0x96C5E8, 0.30f),
                ink = hex(0x171C2B), dim = hex(0x4C546B), dim2 = hex(0x788199),
                reticle = hex(0x3B3566, 0.14f), constellation = hex(0x5E4FA1, 0.52f),
                starGlow = hex(0x715CB8), starCore = hex(0x3B2B78),
                ok = hex(0x147A60), warn = hex(0x947318), bad = hex(0xB8433D),
            ),
            WidgetPalette(
                key = "xuan", name = "宣纸", dark = false,
                bgTop = hex(0xF7F3EB), bgBottom = hex(0xEAE3D4),
                frostTopLeft = hex(0xFFFFFF, 0.75f), frostBottomRight = hex(0xD8B49A, 0.22f),
                ink = hex(0x1C1A17), dim = hex(0x5C564D), dim2 = hex(0x8A8277),
                reticle = hex(0x2B2620, 0.13f), constellation = hex(0x4A4238, 0.50f),
                starGlow = hex(0xA63D2A), starCore = hex(0x7D2617),
                ok = hex(0x2E6149), warn = hex(0x937025), bad = hex(0xA63D2A),
            ),
            WidgetPalette(
                key = "qing", name = "青瓷", dark = false,
                bgTop = hex(0xEDF5F3), bgBottom = hex(0xDCEAE7),
                frostTopLeft = hex(0xFFFFFF, 0.76f), frostBottomRight = hex(0x86C0B9, 0.26f),
                ink = hex(0x132220), dim = hex(0x48615D), dim2 = hex(0x748D89),
                reticle = hex(0x1B3B38, 0.13f), constellation = hex(0x2B6B66, 0.50f),
                starGlow = hex(0x246E68), starCore = hex(0x124A46),
                ok = hex(0x246E68), warn = hex(0x8F7222), bad = hex(0xAD4A41),
            ),
            WidgetPalette(
                key = "dh", name = "敦煌", dark = false,
                bgTop = hex(0xF6EDE4), bgBottom = hex(0xE8D8C9),
                frostTopLeft = hex(0xFFFFFF, 0.70f), frostBottomRight = hex(0x8AAEB9, 0.22f),
                ink = hex(0x30241D), dim = hex(0x6C584C), dim2 = hex(0x947F71),
                reticle = hex(0x4A3525, 0.14f), constellation = hex(0x6B4E3D, 0.50f),
                starGlow = hex(0x9B4B3B), starCore = hex(0x732E20),
                ok = hex(0x3D7164), warn = hex(0x8E6E30), bad = hex(0xB03B34),
            ),
            WidgetPalette(
                key = "dou", name = "豆沙", dark = false,
                bgTop = hex(0xF7F0E9), bgBottom = hex(0xE9DDD1),
                frostTopLeft = hex(0xFFFFFF, 0.72f), frostBottomRight = hex(0xD6A392, 0.24f),
                ink = hex(0x29211E), dim = hex(0x6D5D54), dim2 = hex(0x96857B),
                reticle = hex(0x3D2E28, 0.13f), constellation = hex(0x6E554B, 0.48f),
                starGlow = hex(0xA8523A), starCore = hex(0x7D3521),
                ok = hex(0x5A6E48), warn = hex(0x91702A), bad = hex(0xAF4B42),
            ),
            WidgetPalette(
                key = "bw", name = "黑白", dark = false,
                bgTop = hex(0xF5F6F8), bgBottom = hex(0xE6E8EE),
                frostTopLeft = hex(0xFFFFFF, 0.85f), frostBottomRight = hex(0xC6CBD8, 0.28f),
                ink = hex(0x0E0F12), dim = hex(0x4E505A), dim2 = hex(0x828592),
                reticle = hex(0x14151A, 0.13f), constellation = hex(0x2C2E36, 0.48f),
                starGlow = hex(0x202228), starCore = hex(0x0B0C0E),
                ok = hex(0x18181C), warn = hex(0x686872), bad = hex(0x8A8A94),
            ),
        )

        private val byKey: Map<String, WidgetPalette> = all.associateBy { it.key }

        fun of(key: String): WidgetPalette = byKey[key] ?: all[0]

        fun nextSkinKey(currentKey: String): String {
            val idx = all.indexOfFirst { it.key == currentKey }
            return if (idx < 0) all[0].key else all[(idx + 1) % all.size].key
        }
    }
}
