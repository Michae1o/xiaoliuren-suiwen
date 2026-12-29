package com.xlr.k.widget

import android.content.Context

internal data class WidgetInstanceConfig(
    val skinChoice: String = SKIN_FOLLOW, // "follow" 或 8 套皮肤 key
    val quietOnly: Boolean = false,
) {
    companion object {
        const val SKIN_FOLLOW = "follow"
    }
}

/** 按 appWidgetId 持久化每个小组件实例的独立配置（删掉小组件时自动清理）。 */
internal object WidgetPrefs {
    private const val PREF_NAME = "xlr-k-widget-prefs"

    private fun sp(ctx: Context) = ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    fun load(ctx: Context, appWidgetId: Int): WidgetInstanceConfig {
        val p = sp(ctx)
        return WidgetInstanceConfig(
            skinChoice = p.getString("skin_$appWidgetId", WidgetInstanceConfig.SKIN_FOLLOW)
                ?: WidgetInstanceConfig.SKIN_FOLLOW,
            quietOnly = p.getBoolean("quiet_$appWidgetId", false),
        )
    }

    fun save(ctx: Context, appWidgetId: Int, cfg: WidgetInstanceConfig) {
        sp(ctx).edit()
            .putString("skin_$appWidgetId", cfg.skinChoice)
            .putBoolean("quiet_$appWidgetId", cfg.quietOnly)
            .apply()
    }

    fun delete(ctx: Context, appWidgetId: Int) {
        sp(ctx).edit()
            .remove("skin_$appWidgetId")
            .remove("quiet_$appWidgetId")
            .apply()
    }
}
