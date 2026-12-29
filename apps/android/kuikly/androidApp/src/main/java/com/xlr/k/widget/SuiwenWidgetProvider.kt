package com.xlr.k.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.xlr.k.LlmHost
import com.xlr.k.MainActivity
import com.xlr.k.R
import com.xlr.k.pages.WidgetCaseSnapshot
import com.xlr.k.pages.widgetCurrentSkin
import com.xlr.k.pages.widgetLatestCase
import com.xlr.k.pages.widgetSyncSkinFromHost

/**
 * 遂问安卓桌面小组件基类：
 * - 单 APK 渐进增强：不支持小组件的设备/桌面静默忽略；
 * - 提供 2×2 / 4×2 / 4×4 三个清晰入口，同时允许任意拖拽缩放，配合 XML 圆角底框 + centerCrop 彻底杜绝变形。
 */
abstract class BaseSuiwenWidgetProvider internal constructor(
    internal val defaultSizeClass: WidgetSizeClass,
) : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        SuiwenWidgetUpdater.ensurePlatformInstalled(context)
        for (id in appWidgetIds) {
            SuiwenWidgetUpdater.updateOne(context, appWidgetManager, id, defaultSizeClass)
        }
        SuiwenWidgetUpdater.scheduleNextShichenTick(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        SuiwenWidgetUpdater.ensurePlatformInstalled(context)
        SuiwenWidgetUpdater.updateOne(context, appWidgetManager, appWidgetId, defaultSizeClass, newOptions)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            WidgetPrefs.delete(context, id)
        }
    }

    override fun onDisabled(context: Context) {
        if (!SuiwenWidgetUpdater.hasAnyWidget(context)) {
            SuiwenWidgetUpdater.cancelShichenTick(context)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            SuiwenWidgetProvider.ACTION_CYCLE_SKIN -> {
                val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
                if (id != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    SuiwenWidgetUpdater.cycleSkin(context, id)
                }
            }
            SuiwenWidgetProvider.ACTION_SHICHEN_TICK,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                SuiwenWidgetUpdater.refreshAll(context)
            }
        }
    }
}

/** 遂问 · 方寸 (2×2) */
class SuiwenSmallWidgetProvider : BaseSuiwenWidgetProvider(WidgetSizeClass.SMALL)

/** 遂问 · 北斗 (4×2，保留原类名兼容已添加用户) */
class SuiwenWidgetProvider : BaseSuiwenWidgetProvider(WidgetSizeClass.MEDIUM) {
    companion object {
        const val ACTION_CYCLE_SKIN = "com.xlr.k.widget.ACTION_CYCLE_SKIN"
        const val ACTION_SHICHEN_TICK = "com.xlr.k.widget.ACTION_SHICHEN_TICK"
    }
}

/** 遂问 · 浑天 (4×4) */
class SuiwenLargeWidgetProvider : BaseSuiwenWidgetProvider(WidgetSizeClass.LARGE)

internal object SuiwenWidgetUpdater {

    private const val ALARM_REQ_CODE = 9310

    private val providerEntries: List<Pair<Class<out BaseSuiwenWidgetProvider>, WidgetSizeClass>> = listOf(
        SuiwenSmallWidgetProvider::class.java to WidgetSizeClass.SMALL,
        SuiwenWidgetProvider::class.java to WidgetSizeClass.MEDIUM,
        SuiwenLargeWidgetProvider::class.java to WidgetSizeClass.LARGE,
    )

    fun ensurePlatformInstalled(ctx: Context) {
        if (com.xlr.k.pages.Platform.get == null) {
            LlmHost.install(ctx.applicationContext)
        }
    }

    fun hasAnyWidget(ctx: Context): Boolean {
        val appCtx = ctx.applicationContext
        val mgr = runCatching { AppWidgetManager.getInstance(appCtx) }.getOrNull() ?: return false
        return providerEntries.any { (cls, _) ->
            runCatching { mgr.getAppWidgetIds(ComponentName(appCtx, cls)).isNotEmpty() }.getOrDefault(false)
        }
    }

    fun refreshAll(ctx: Context) {
        val appCtx = ctx.applicationContext
        val mgr = runCatching { AppWidgetManager.getInstance(appCtx) }.getOrNull() ?: return
        var any = false
        ensurePlatformInstalled(appCtx)
        for ((cls, defaultSize) in providerEntries) {
            val ids = runCatching { mgr.getAppWidgetIds(ComponentName(appCtx, cls)) }.getOrNull() ?: continue
            if (ids.isNotEmpty()) {
                any = true
                for (id in ids) {
                    updateOne(appCtx, mgr, id, defaultSize)
                }
            }
        }
        if (any) scheduleNextShichenTick(appCtx) else cancelShichenTick(appCtx)
    }

    private fun resolveDefaultSizeForId(ctx: Context, mgr: AppWidgetManager, appWidgetId: Int): WidgetSizeClass {
        val info = runCatching { mgr.getAppWidgetInfo(appWidgetId) }.getOrNull() ?: return WidgetSizeClass.MEDIUM
        val clsName = info.provider?.className.orEmpty()
        return when {
            clsName.endsWith("SuiwenSmallWidgetProvider") -> WidgetSizeClass.SMALL
            clsName.endsWith("SuiwenLargeWidgetProvider") -> WidgetSizeClass.LARGE
            else -> WidgetSizeClass.MEDIUM
        }
    }

    fun updateOne(
        ctx: Context,
        mgr: AppWidgetManager,
        appWidgetId: Int,
        defaultSize: WidgetSizeClass? = null,
        optionsOverride: Bundle? = null,
    ) {
        val appCtx = ctx.applicationContext
        ensurePlatformInstalled(appCtx)
        val fallbackSize = defaultSize ?: resolveDefaultSizeForId(appCtx, mgr, appWidgetId)
        val cfg = WidgetPrefs.load(appCtx, appWidgetId)
        val options = optionsOverride ?: runCatching { mgr.getAppWidgetOptions(appWidgetId) }.getOrNull()
        val (widthDp, heightDp) = resolveCurrentSizeDp(appCtx, options, fallbackSize)
        val sizeClass = classifySize(widthDp, heightDp, fallbackSize)

        val skinKey = if (cfg.skinChoice == WidgetInstanceConfig.SKIN_FOLLOW) {
            widgetCurrentSkin()
        } else {
            cfg.skinChoice
        }
        val palette = WidgetPalette.of(skinKey)
        val clock = WidgetClock.now()
        val activeCase: WidgetCaseSnapshot? = if (cfg.quietOnly) null else widgetLatestCase()
        val activeZi = activeCase?.zi ?: clock.zi

        // 为星盘画布选用稳健比例（配合 centerCrop 保证任意奇葩格子比例下星盘仍保持正圆与完美构图）
        val (artW, artH) = artCanvasSizeFor(sizeClass, widthDp, heightDp)
        val artBmp = WidgetArtRenderer.render(
            ctx = appCtx,
            sizeClass = sizeClass,
            widthDp = artW,
            heightDp = artH,
            zi = activeZi,
            palette = palette,
        )
        val rimBmp = WidgetArtRenderer.renderGlassRim(
            ctx = appCtx,
            widthDp = widthDp,
            heightDp = heightDp,
            palette = palette,
        )
        val dotBmp = renderSkinDotBitmap(appCtx, palette)

        val layoutId = when (sizeClass) {
            WidgetSizeClass.SMALL -> R.layout.widget_suiwen_small
            WidgetSizeClass.MEDIUM -> R.layout.widget_suiwen_medium
            WidgetSizeClass.LARGE -> R.layout.widget_suiwen_large
        }
        val rv = RemoteViews(appCtx.packageName, layoutId)
        rv.setInt(R.id.widget_root, "setBackgroundResource", bgDrawableForSkin(palette.key))
        rv.setImageViewBitmap(R.id.widget_art, artBmp)
        rv.setImageViewBitmap(R.id.widget_rim, rimBmp)
        rv.setImageViewBitmap(R.id.widget_skin_dot, dotBmp)

        when (sizeClass) {
            WidgetSizeClass.SMALL -> bindSmall(rv, clock, activeCase, palette, widthDp)
            WidgetSizeClass.MEDIUM -> bindMedium(rv, clock, activeCase, palette, widthDp)
            WidgetSizeClass.LARGE -> bindLarge(rv, clock, activeCase, palette)
        }

        // 整卡点击：已占态直达该卦详情，未占态回卦台首页
        val cardUri = if (activeCase != null && activeCase.id.isNotEmpty()) {
            Uri.parse("suiwen://recent?id=${Uri.encode(activeCase.id)}")
        } else {
            Uri.parse("suiwen://now")
        }
        rv.setOnClickPendingIntent(R.id.widget_root, launchPendingIntent(appCtx, appWidgetId * 10 + 1, cardUri))

        // 微缩换肤印点：原地切换皮肤
        val cycleIntent = Intent(appCtx, SuiwenWidgetProvider::class.java).apply {
            action = SuiwenWidgetProvider.ACTION_CYCLE_SKIN
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        }
        val cyclePi = PendingIntent.getBroadcast(
            appCtx,
            appWidgetId * 10 + 2,
            cycleIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        rv.setOnClickPendingIntent(R.id.widget_skin_dot, cyclePi)

        // 底部「问一事…」磨砂胶囊：直达首页起卦
        if (sizeClass != WidgetSizeClass.SMALL) {
            rv.setOnClickPendingIntent(
                R.id.widget_ask_bar,
                launchPendingIntent(appCtx, appWidgetId * 10 + 3, Uri.parse("suiwen://ask")),
            )
        }

        runCatching { mgr.updateAppWidget(appWidgetId, rv) }
    }

    private fun bgDrawableForSkin(key: String): Int = when (key) {
        "mg" -> R.drawable.widget_bg_mg
        "glass" -> R.drawable.widget_bg_glass
        "xuan" -> R.drawable.widget_bg_xuan
        "qing" -> R.drawable.widget_bg_qing
        "dh" -> R.drawable.widget_bg_dh
        "dou" -> R.drawable.widget_bg_dou
        "bw" -> R.drawable.widget_bg_bw
        else -> R.drawable.widget_bg_hei
    }

    private fun bindSmall(
        rv: RemoteViews,
        clock: WidgetShichenClock,
        rec: WidgetCaseSnapshot?,
        pal: WidgetPalette,
        widthDp: Int,
    ) {
        rv.setTextColor(R.id.widget_title, pal.ink)
        rv.setTextColor(R.id.widget_subtitle, pal.dim)
        rv.setTextViewTextSize(R.id.widget_title, TypedValue.COMPLEX_UNIT_SP, if (widthDp < 130) 18f else 23f)
        if (rec != null) {
            rv.setTextViewText(R.id.widget_title, rec.g3)
            rv.setTextViewText(R.id.widget_subtitle, "${rec.g1} · ${rec.g2}")
        } else {
            rv.setTextViewText(R.id.widget_title, "${clock.ziName}时")
            rv.setTextViewText(R.id.widget_subtitle, clock.alias)
        }
    }

    private fun bindMedium(
        rv: RemoteViews,
        clock: WidgetShichenClock,
        rec: WidgetCaseSnapshot?,
        pal: WidgetPalette,
        widthDp: Int,
    ) {
        rv.setTextColor(R.id.widget_title, pal.ink)
        rv.setTextColor(R.id.widget_subtitle, pal.dim)
        rv.setTextViewTextSize(R.id.widget_title, TypedValue.COMPLEX_UNIT_SP, if (widthDp < 220) 17f else 21f)
        if (rec != null) {
            rv.setTextViewText(R.id.widget_title, "${rec.g3} · ${rec.ziName}时")
            rv.setTextViewText(R.id.widget_subtitle, "${rec.g1} · ${rec.g2} · ${rec.g3}")
        } else {
            rv.setTextViewText(R.id.widget_title, "${clock.ziName}时 · ${clock.alias}")
            rv.setTextViewText(
                R.id.widget_subtitle,
                clock.lunarShort.ifEmpty { clock.hourRange },
            )
        }
        bindAskBar(rv, compact = true, hasCase = rec != null, pal = pal)
    }

    private fun bindLarge(
        rv: RemoteViews,
        clock: WidgetShichenClock,
        rec: WidgetCaseSnapshot?,
        pal: WidgetPalette,
    ) {
        rv.setTextColor(R.id.widget_title, pal.ink)
        rv.setTextColor(R.id.widget_meta_top, WidgetPalette.alpha(pal.ink, 0.90f))
        rv.setTextColor(R.id.widget_meta_bottom, pal.dim)
        rv.setTextColor(R.id.widget_stamp, pal.dim2)
        if (rec != null) {
            rv.setTextViewText(R.id.widget_title, rec.g3)
            val topMeta = if (rec.cat.isNotEmpty()) "${rec.ziName}时 · ${rec.cat}" else "${rec.ziName}时"
            rv.setTextViewText(R.id.widget_meta_top, topMeta)
            rv.setTextViewText(R.id.widget_meta_bottom, "${rec.g1} · ${rec.g2}")
            rv.setTextViewText(R.id.widget_stamp, rec.stamp)
            rv.setViewVisibility(R.id.widget_stamp, if (rec.stamp.isNotEmpty()) View.VISIBLE else View.GONE)
            if (rec.quickBrief.isNotEmpty()) {
                rv.setTextViewText(R.id.widget_brief, rec.quickBrief)
                rv.setTextColor(R.id.widget_brief, WidgetPalette.alpha(pal.ink, 0.86f))
                rv.setViewVisibility(R.id.widget_brief, View.VISIBLE)
            } else {
                rv.setViewVisibility(R.id.widget_brief, View.GONE)
            }
        } else {
            rv.setTextViewText(R.id.widget_title, "${clock.ziName}时")
            rv.setTextViewText(R.id.widget_meta_top, clock.alias)
            rv.setTextViewText(R.id.widget_meta_bottom, clock.lunarShort)
            rv.setViewVisibility(
                R.id.widget_meta_bottom,
                if (clock.lunarShort.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            rv.setTextViewText(R.id.widget_stamp, clock.hourRange)
            rv.setViewVisibility(R.id.widget_stamp, View.VISIBLE)
            rv.setViewVisibility(R.id.widget_brief, View.GONE)
        }
        bindAskBar(rv, compact = false, hasCase = rec != null, pal = pal)
    }

    private fun bindAskBar(rv: RemoteViews, compact: Boolean, hasCase: Boolean, pal: WidgetPalette) {
        val text = when {
            hasCase && compact -> "再问一事…"
            hasCase -> "再问一事，落六宫…"
            compact -> "问一事…"
            else -> "问一事，落六宫…"
        }
        rv.setInt(
            R.id.widget_ask_bar,
            "setBackgroundResource",
            if (pal.dark) R.drawable.widget_ask_capsule_dark else R.drawable.widget_ask_capsule_light,
        )
        rv.setTextViewText(R.id.widget_ask_text, text)
        rv.setTextColor(R.id.widget_ask_text, WidgetPalette.alpha(pal.ink, 0.84f))
        rv.setTextColor(R.id.widget_ask_arrow, WidgetPalette.alpha(pal.starGlow, 0.85f))
    }

    private fun renderSkinDotBitmap(ctx: Context, pal: WidgetPalette): Bitmap {
        val d = ctx.resources.displayMetrics.density.coerceIn(1f, 3f)
        val sizePx = (20f * d).toInt().coerceAtLeast(24)
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val cx = sizePx / 2f
        val cy = sizePx / 2f
        val outerR = 6.5f * d
        val innerR = 2.8f * d
        val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.85f * d
            color = WidgetPalette.alpha(pal.ink, if (pal.dark) 0.28f else 0.24f)
        }
        c.drawCircle(cx, cy, outerR, ring)
        val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = pal.starGlow
        }
        c.drawCircle(cx, cy, innerR, dot)
        return bmp
    }

    private fun launchPendingIntent(ctx: Context, reqCode: Int, uri: Uri): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, uri, ctx, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(
            ctx,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun cycleSkin(ctx: Context, appWidgetId: Int) {
        val appCtx = ctx.applicationContext
        ensurePlatformInstalled(appCtx)
        val cfg = WidgetPrefs.load(appCtx, appWidgetId)
        if (cfg.skinChoice == WidgetInstanceConfig.SKIN_FOLLOW) {
            val next = WidgetPalette.nextSkinKey(widgetCurrentSkin())
            appCtx.getSharedPreferences(LlmHost.SP_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString("K_SKIN", next)
                .apply()
            widgetSyncSkinFromHost(next)
            refreshAll(appCtx)
        } else {
            val next = WidgetPalette.nextSkinKey(cfg.skinChoice)
            WidgetPrefs.save(appCtx, appWidgetId, cfg.copy(skinChoice = next))
            val mgr = runCatching { AppWidgetManager.getInstance(appCtx) }.getOrNull() ?: return
            updateOne(appCtx, mgr, appWidgetId)
        }
    }

    private fun defaultDpFor(size: WidgetSizeClass): Pair<Int, Int> = when (size) {
        WidgetSizeClass.SMALL -> 155 to 155
        WidgetSizeClass.MEDIUM -> 310 to 150
        WidgetSizeClass.LARGE -> 310 to 310
    }

    /** 竖屏取 (MIN_WIDTH, MAX_HEIGHT)，横屏取 (MAX_WIDTH, MIN_HEIGHT)，避免桌面把长宽报反。 */
    private fun resolveCurrentSizeDp(
        ctx: Context,
        options: Bundle?,
        fallbackSize: WidgetSizeClass,
    ): Pair<Int, Int> {
        val (defW, defH) = defaultDpFor(fallbackSize)
        if (options == null) return defW to defH
        val isLand = ctx.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val w = if (isLand) {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0)
        } else {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        }
        val h = if (isLand) {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        } else {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        }
        return (if (w > 40) w else defW) to (if (h > 40) h else defH)
    }

    private fun classifySize(widthDp: Int, heightDp: Int, fallbackSize: WidgetSizeClass): WidgetSizeClass {
        return when {
            widthDp >= 210 && heightDp >= 220 -> WidgetSizeClass.LARGE
            widthDp >= 200 -> WidgetSizeClass.MEDIUM
            widthDp < 180 -> WidgetSizeClass.SMALL
            else -> fallbackSize
        }
    }

    /** 约束画布纵横比在构图舒适区间内，配合 ImageView centerCrop 永远不拉扁、不裁掉星盘。 */
    private fun artCanvasSizeFor(sizeClass: WidgetSizeClass, widthDp: Int, heightDp: Int): Pair<Int, Int> {
        return when (sizeClass) {
            WidgetSizeClass.SMALL -> {
                val side = maxOf(widthDp, heightDp).coerceIn(155, 220)
                side to side
            }
            WidgetSizeClass.MEDIUM -> {
                val w = widthDp.coerceIn(260, 380)
                val h = heightDp.coerceIn((w * 0.42f).toInt(), (w * 0.62f).toInt())
                w to h
            }
            WidgetSizeClass.LARGE -> {
                val w = widthDp.coerceIn(280, 380)
                val h = heightDp.coerceIn((w * 0.85f).toInt(), (w * 1.18f).toInt())
                w to h
            }
        }
    }

    private fun tickIntent(ctx: Context): PendingIntent {
        val i = Intent(ctx, SuiwenWidgetProvider::class.java).setAction(SuiwenWidgetProvider.ACTION_SHICHEN_TICK)
        return PendingIntent.getBroadcast(
            ctx,
            ALARM_REQ_CODE,
            i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun scheduleNextShichenTick(ctx: Context) {
        val appCtx = ctx.applicationContext
        val alarms = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val nextAt = WidgetClock.nextBoundaryMillis()
        val pi = tickIntent(appCtx)
        runCatching {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC, nextAt, pi)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC, nextAt, pi)
            }
        }
    }

    fun cancelShichenTick(ctx: Context) {
        val alarms = ctx.applicationContext.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        runCatching { alarms.cancel(tickIntent(ctx.applicationContext)) }
    }

    /** 检测当前桌面是否支持「一键添加小组件」（Android 8.0+ 且桌面允许）。 */
    fun canRequestPinWidget(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        val mgr = runCatching { AppWidgetManager.getInstance(ctx) }.getOrNull() ?: return false
        return runCatching { mgr.isRequestPinAppWidgetSupported }.getOrDefault(false)
    }

    /** 请求系统桌面固定一个遂问小组件（不支持的机型静默返回 false）。 */
    fun requestPinWidget(ctx: Context): Boolean {
        if (!canRequestPinWidget(ctx)) return false
        val mgr = runCatching { AppWidgetManager.getInstance(ctx) }.getOrNull() ?: return false
        val provider = ComponentName(ctx, SuiwenWidgetProvider::class.java)
        return runCatching { mgr.requestPinAppWidget(provider, null, null) }.getOrDefault(false)
    }

    
    fun ensureDynamicShortcuts(ctx: Context) {
        if (Build.VERSION.SDK_INT < 25) return
        runCatching {
            val sm = ctx.getSystemService(ShortcutManager::class.java) ?: return
            val askIntent = Intent(Intent.ACTION_VIEW, Uri.parse("suiwen://ask"), ctx, MainActivity::class.java)
            val shortcut = ShortcutInfo.Builder(ctx, "suiwen_ask_now")
                .setShortLabel(ctx.getString(R.string.shortcut_ask_short))
                .setLongLabel(ctx.getString(R.string.shortcut_ask_long))
                .setIcon(Icon.createWithResource(ctx, R.mipmap.ic_launcher_round))
                .setIntent(askIntent)
                .build()
            sm.dynamicShortcuts = listOf(shortcut)
        }
    }
}
