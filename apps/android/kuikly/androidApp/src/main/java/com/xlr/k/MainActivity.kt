package com.xlr.k

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.appcompat.app.AppCompatActivity
import com.tencent.kuikly.core.render.android.adapter.KuiklyRenderAdapterManager
import com.tencent.kuikly.core.render.android.expand.KuiklyRenderViewBaseDelegator
import com.tencent.kuikly.core.render.android.expand.KuiklyRenderViewBaseDelegatorDelegate
import com.xlr.k.adapter.KRImageAdapter
import com.xlr.k.adapter.KRLogAdapter
import com.xlr.k.adapter.KRRouterAdapter
import com.xlr.k.adapter.KRThreadAdapter
import com.xlr.k.adapter.KRUncaughtExceptionHandlerAdapter

class MainActivity : AppCompatActivity() {

    private lateinit var delegator: KuiklyRenderViewBaseDelegator
    private val recallStatusBar: (Boolean) -> Unit = { darkBackdrop ->
        runOnUiThread { if (!isDestroyed) setRecallStatusBar(darkBackdrop) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        android.util.Log.i("XLRCHECK", com.xlr.k.judge.selfCheck())
        android.util.Log.i("XLRCHECK", com.xlr.k.judge.quickSelfCheck())
        android.util.Log.i("XLRCHECK", com.xlr.k.judge.extrasSelfCheck())
        setContentView(R.layout.activity_hr)
        setupAdapters()
        com.xlr.k.LlmHost.install(applicationContext)
        com.xlr.k.LlmHost.activity = this
        com.xlr.k.pages.Platform.setRecallSystemNotifications = { value ->
            runOnUiThread { if (!isFinishing && !isDestroyed) RecallSystemReminder.setEnabled(this, value) }
        }
        syncRecallNotificationSwitch()
        handleRecallNotificationIntent(intent)
        com.xlr.k.pages.Platform.hourCycle = { detectAndroidHourCycle(applicationContext) }
        com.xlr.k.UpdHost.install(applicationContext)
        /* ★
           皮肤原先在 RootPage 组合里才 Skin.load()，第一帧已经用默认的 bw 画完了，
           读到 K_SKIN 再切 ⇒ 冷启动闪一帧黑白。这里在 Kuikly 视图创建前先读回来。 */
        com.xlr.k.pages.preloadSkinForHost()
        setupImmersiveMode()
        com.xlr.k.pages.Platform.setRecallStatusBackdrop = recallStatusBar

        val container = findViewById<ViewGroup>(R.id.hr_container)
        applyImeInset(container)
        /* 起卦完成后收起输入法（shared 侧调 Platform.hideIme）。
           ⚠ 这个回调是从 Kuikly 的 HRContextQueueHandlerThread 进来的，碰 View 必须回主线程，
              否则 CalledFromWrongThreadException 直接崩（实测过一次）。 */
        com.xlr.k.pages.Platform.hideIme = {
            runOnUiThread {
                currentFocus?.clearFocus()
                val imm = getSystemService(android.content.Context.INPUT_METHOD_SERVICE)
                    as android.view.inputmethod.InputMethodManager
                imm.hideSoftInputFromWindow(container.windowToken, 0)
                /* ★ 收键盘的同时**立刻**把底部补间推回 0 ——
                   等系统把可见区报回来再动会晚一跳，卡片就闪一下。
                   ★★ 同时把 imeVisible 立刻置 false：壹页的卡片底部留白（12→71dp）
                   也必须在同一帧起步，否则键盘都收完了它才补那一下 = 再闪一次。 */
                com.xlr.k.pages.Platform.imeVisible = false
                /* 详情展开那一段由 Compose 单时钟驱动（padDriven），这里别跟它抢 */
                if (!com.xlr.k.pages.Platform.padDriven) animateImePad(container, 0)
            }
        }
        /* Compose 每帧写底部内边距（详情展开时用，保证和卡片高度同一个时钟） */
        com.xlr.k.pages.Platform.setImePadPx = { px ->
            runOnUiThread {
                imeAnim?.cancel()
                imePadTarget = px
                container.setPadding(0, 0, 0, px)
            }
        }
        /* 页面底色同步：底部内边距让出来的那块用页面色，别露窗口白（） */
        com.xlr.k.pages.Platform.setPageBg = { r, g, b ->
            runOnUiThread {
                val c = android.graphics.Color.rgb(
                    (r * 255f).toInt().coerceIn(0, 255),
                    (g * 255f).toInt().coerceIn(0, 255),
                    (b * 255f).toInt().coerceIn(0, 255),
                )
                if (c != pageBgInt) {
                    pageBgInt = c
                    container.setBackgroundColor(c)
                }
            }
        }
        /* 原生震动（shared 侧调 Platform.haptic(level)）：
           0 = 刻度（页间滑动，八卦名每换一格抽一下）· 1 = 钝感（开记录抽屉）· 2 = 重（起卦、记录菜单这类「按下去要有回音」）。
           ⚠ 同 hideIme：回调不在主线程，vibrate 本身线程无所谓，但为了跟 View 侧一致都回主线程。 */
        com.xlr.k.pages.Platform.haptic = { level ->
            runOnUiThread {
                try {
                    val vib: android.os.Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
                        val mgr = getSystemService(android.os.VibratorManager::class.java)
                        mgr?.defaultVibrator
                    } else {
                        @Suppress("DEPRECATION")
                        getSystemService(android.content.Context.VIBRATOR_SERVICE) as? android.os.Vibrator
                    }
                    if (vib != null && vib.hasVibrator()) {
                        /* ★ 三档都往上抬 ——
                           刻度 10→14ms / 120→150，钝感 28→34ms / 200→225，重档 48ms / 255。
                           ⚠ 振幅要先问 hasAmplitudeControl：不支持的机器上带 amplitude 的效果
                              会被当成「0 振幅」⇒ 一点感觉都没有；不支持就退 DEFAULT_AMPLITUDE。
                           ⚠ 12+ 再挂一条 USAGE_TOUCH 的 VibrationAttributes：走系统的
                              「触感反馈」通道，才按用户那边的触感强度/静音策略正常出。 */
                        val ms = when (level) { 0 -> 14L; 1 -> 34L; else -> 48L }
                        val amp = when (level) { 0 -> 150; 1 -> 225; else -> 255 }
                        if (Build.VERSION.SDK_INT >= 26) {
                            val hasAmp = vib.hasAmplitudeControl()
                            val fx = if (hasAmp) {
                                android.os.VibrationEffect.createOneShot(ms, amp)
                            } else {
                                android.os.VibrationEffect.createOneShot(
                                    ms, android.os.VibrationEffect.DEFAULT_AMPLITUDE
                                )
                            }
                            if (Build.VERSION.SDK_INT >= 33) {
                                vib.vibrate(
                                    fx,
                                    android.os.VibrationAttributes.createForUsage(
                                        android.os.VibrationAttributes.USAGE_TOUCH
                                    )
                                )
                            } else {
                                vib.vibrate(fx)
                            }
                        } else {
                            @Suppress("DEPRECATION")
                            vib.vibrate(ms)
                        }
                        android.util.Log.i("XLRHAP", "haptic level=$level vibrator=yes amp=${vib.hasAmplitudeControl()}")
                    } else {
                        android.util.Log.i("XLRHAP", "haptic level=$level 没有振动马达（模拟器常见），跳过")
                    }
                } catch (e: Throwable) {
                    android.util.Log.i("XLRHAP", "haptic 失败: " + e.message)
                }
            }
        }
        /* 系统返回键交给共享层决定：
           浮层 → 设置（→ 回到记录抽屉）→ 抽屉 → 三页（两次退出）。*/
        com.xlr.k.pages.Platform.exitApp = {
            runOnUiThread { finish() }
        }
        /* 原生记录长按浮层菜单（PopupWindow）：挂在 decorView 独立窗口层，可自由越过 82% 抽屉边界、
           带系统硬件柔影、皮肤配色圆角卡片与原生水波纹反馈，点外部或系统返回键自动收起。 */
        com.xlr.k.pages.Platform.showPopupMenu = { anchorX, anchorY, items, bgArgb, inkArgb, dangerArgb, borderArgb, dividerArgb, onPick ->
            runOnUiThread {
                if (isFinishing || isDestroyed || items.isEmpty()) return@runOnUiThread
                val density = resources.displayMetrics.density
                fun dp(v: Float) = (v * density + 0.5f).toInt()
                val menuW = dp(164f)
                val cornerPx = 16f * density

                val card = android.widget.LinearLayout(this).apply {
                    orientation = android.widget.LinearLayout.VERTICAL
                    setPadding(0, dp(5f), 0, dp(5f))
                    background = android.graphics.drawable.GradientDrawable().apply {
                        shape = android.graphics.drawable.GradientDrawable.RECTANGLE
                        cornerRadius = cornerPx
                        setColor(bgArgb)
                        setStroke(dp(0.85f).coerceAtLeast(1), borderArgb)
                    }
                    elevation = 16f * density
                    outlineProvider = android.view.ViewOutlineProvider.BACKGROUND
                    clipToOutline = true
                }

                val popup = android.widget.PopupWindow(
                    card,
                    menuW,
                    android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
                    true,
                ).apply {
                    isOutsideTouchable = true
                    isFocusable = true
                    elevation = 16f * density
                    setBackgroundDrawable(android.graphics.drawable.ColorDrawable(android.graphics.Color.TRANSPARENT))
                }

                val rippleColor = android.content.res.ColorStateList.valueOf(
                    (inkArgb and 0x00FFFFFF) or (0x1A shl 24)
                )

                items.forEachIndexed { idx, (label, danger) ->
                    if (danger && idx > 0) {
                        val div = android.view.View(this).apply {
                            setBackgroundColor(dividerArgb)
                        }
                        card.addView(
                            div,
                            android.widget.LinearLayout.LayoutParams(
                                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                                dp(0.6f).coerceAtLeast(1),
                            ).apply {
                                topMargin = dp(3f)
                                bottomMargin = dp(3f)
                                marginStart = dp(12f)
                                marginEnd = dp(12f)
                            },
                        )
                    }
                    val tv = android.widget.TextView(this).apply {
                        text = label
                        setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 13.5f)
                        setTextColor(if (danger) dangerArgb else inkArgb)
                        gravity = android.view.Gravity.CENTER_VERTICAL or android.view.Gravity.START
                        setPadding(dp(16f), 0, dp(16f), 0)
                        isClickable = true
                        isFocusable = true
                        background = android.graphics.drawable.RippleDrawable(
                            rippleColor,
                            null,
                            android.graphics.drawable.ColorDrawable(android.graphics.Color.WHITE),
                        )
                        setOnClickListener {
                            popup.dismiss()
                            onPick(idx)
                        }
                    }
                    card.addView(
                        tv,
                        android.widget.LinearLayout.LayoutParams(
                            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                            dp(41f),
                        ),
                    )
                }

                card.measure(
                    android.view.View.MeasureSpec.makeMeasureSpec(menuW, android.view.View.MeasureSpec.EXACTLY),
                    android.view.View.MeasureSpec.makeMeasureSpec(0, android.view.View.MeasureSpec.UNSPECIFIED),
                )
                val menuH = card.measuredHeight
                val dm = resources.displayMetrics
                val loc = IntArray(2)
                container.getLocationInWindow(loc)
                val wx = loc[0] + anchorX.toInt()
                val wy = loc[1] + anchorY.toInt()
                val margin = dp(10f)
                val gap = dp(6f)
                val px = (wx - dp(12f)).coerceIn(margin, (dm.widthPixels - menuW - margin).coerceAtLeast(margin))
                val flip = wy + gap + menuH + margin > dm.heightPixels
                val py = if (flip) {
                    (wy - menuH - gap).coerceAtLeast(margin)
                } else {
                    (wy + gap).coerceAtLeast(margin)
                }

                card.alpha = 0f
                card.scaleX = 0.93f
                card.scaleY = 0.93f
                card.pivotX = (wx - px).toFloat().coerceIn(0f, menuW.toFloat())
                card.pivotY = if (flip) menuH.toFloat() else 0f
                popup.showAtLocation(window.decorView, android.view.Gravity.NO_GRAVITY, px, py)
                card.animate()
                    .alpha(1f)
                    .scaleX(1f)
                    .scaleY(1f)
                    .setDuration(165L)
                    .setInterpolator(android.view.animation.DecelerateInterpolator(1.6f))
                    .start()
            }
        }
        val delegate = object : KuiklyRenderViewBaseDelegatorDelegate {
            override fun registerExternalRenderView(export: com.tencent.kuikly.core.render.android.IKuiklyRenderExport) {
                export.renderViewExport("XLRRealtimeFog", { context -> com.xlr.k.fog.RealtimeFogView(context) })
                export.renderViewExport("XLRRecallAtmosphere", { context -> com.xlr.k.recall.RecallAtmosphereView(context) })
                export.renderViewExport("XLRRecallSeasonal", { context -> com.xlr.k.recall.RecallSeasonalView(context) })
            }
        }
        delegator = KuiklyRenderViewBaseDelegator(delegate)
        // contextCode 传 ""，即 JVM 模式：共享模块的 Kotlin 代码直接编进 APK
        delegator.onAttach(container, "", PAGE_NAME, mapOf<String, Any>("appId" to 1))
        /* 全新安装（本地没数据）但「下载/道家小六壬/」里还留着上次卸载前的备份 ⇒ 问一句要不要恢复。
           延后一点，别把开屏动画盖住。 */
        com.xlr.k.BackupHost.scheduleRestoreCheck(this)
    }

    /* 返回键先问共享层（浮层 → 设置 → 记录抽屉 → 三页两次退出），它没消化才真的退 Activity。
       ⚠ AppCompatActivity 在 API 33+ 仍走 onBackPressed（本工程没开 enableOnBackInvokedCallback）。 */
    override fun onBackPressed() {
        val handled = com.xlr.k.pages.Platform.onBack?.invoke() ?: false
        if (handled) return
        @Suppress("DEPRECATION")
        super.onBackPressed()
    }

    override fun onResume() {
        super.onResume()
        com.xlr.k.pages.setRecallReminderForeground(true)
        RecallSystemReminder.refresh(this)
        syncRecallNotificationSwitch()
        if (::delegator.isInitialized) delegator.onResume()
    }

    override fun onPause() {
        com.xlr.k.pages.setRecallReminderForeground(false)
        super.onPause()
        if (::delegator.isInitialized) delegator.onPause()
        /* 切后台立刻把备份落盘（防着起完一卦就被系统杀掉，3 秒的合并窗口还没到） */
        com.xlr.k.BackupHost.flush()
    }

    override fun onNewIntent(intent: android.content.Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleRecallNotificationIntent(intent)
    }

    private fun handleRecallNotificationIntent(intent: android.content.Intent?) {
        if (intent?.getBooleanExtra("xlr_recall_tap", false) == true) {
            val monthly = intent.getBooleanExtra("xlr_recall_monthly", false)
            intent.removeExtra("xlr_recall_tap")
            com.xlr.k.pages.requestRecallReminderFromNotification(monthly)
        }
    }

    internal fun syncRecallNotificationSwitch() {
        com.xlr.k.pages.Platform.recallSystemNotifications = RecallSystemReminder.isActive(this)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == RecallSystemReminder.PERMISSION_REQUEST) {
            RecallSystemReminder.refresh(this)
            syncRecallNotificationSwitch()
        }
    }

    override fun onDestroy() {
        if (com.xlr.k.LlmHost.activity === this) com.xlr.k.pages.Platform.setRecallSystemNotifications = null
        if (com.xlr.k.pages.Platform.setRecallStatusBackdrop === recallStatusBar) {
            setRecallStatusBar(false)
            com.xlr.k.pages.Platform.setRecallStatusBackdrop = null
        }
        super.onDestroy()
        if (::delegator.isInitialized) delegator.onDetach()
        com.xlr.k.LlmHost.activity = null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        com.xlr.k.LlmHost.onPickResult(resultCode, data)
        com.xlr.k.LlmHost.onCreateResult(resultCode, data)
        com.xlr.k.LlmHost.onDirResult(resultCode, data)
    }

    private fun setupAdapters() {
        if (KuiklyRenderAdapterManager.krImageAdapter == null) {
            KuiklyRenderAdapterManager.krImageAdapter = KRImageAdapter(applicationContext)
        }
        if (KuiklyRenderAdapterManager.krLogAdapter == null) {
            KuiklyRenderAdapterManager.krLogAdapter = KRLogAdapter
        }
        if (KuiklyRenderAdapterManager.krUncaughtExceptionHandlerAdapter == null) {
            KuiklyRenderAdapterManager.krUncaughtExceptionHandlerAdapter =
                KRUncaughtExceptionHandlerAdapter
        }
        if (KuiklyRenderAdapterManager.krRouterAdapter == null) {
            KuiklyRenderAdapterManager.krRouterAdapter = KRRouterAdapter()
        }
        if (KuiklyRenderAdapterManager.krThreadAdapter == null) {
            KuiklyRenderAdapterManager.krThreadAdapter = KRThreadAdapter()
        }
    }

    /* 唤起输入法时把整块界面往上顶（manifest 原来是 adjustNothing ⇒ 键盘直接盖住输入框）。
       ⚠ 不走 WindowInsets：edge-to-edge（setDecorFitsSystemWindows(false)）下这台安卓 15 的
       ime inset 一直是 0（实测打点 ime=0），改成老办法——量「窗口可见区」和根视图的高度差。 */
    private fun applyImeInset(v: View) {
        if (Build.VERSION.SDK_INT < 30) return   /* 30 以下 adjustResize 会自己缩窗口 */
        val r = android.graphics.Rect()
        v.viewTreeObserver.addOnGlobalLayoutListener {
            v.getWindowVisibleDisplayFrame(r)
            val rootH = v.rootView.height
            val kb = (rootH - r.bottom).coerceAtLeast(0)
            /* 小于 15% 屏高的一律当 0（状态栏/手势条/过渡中间态，别让界面乱抖） */
            val pad = if (kb > rootH * 0.15f) kb else 0
            com.xlr.k.pages.Platform.imePadPx = pad
            com.xlr.k.pages.Platform.imeVisible = pad > 0
            val hostPad = if (com.xlr.k.pages.Platform.drawerOwnsIme) 0 else pad
            if (v.paddingBottom != hostPad && !com.xlr.k.pages.Platform.padDriven) animateImePad(v, hostPad)
        }
    }

    /* ★
       padding 一步到位＝硬跳 ⇒ 统一走 200ms 缓出补间。涨落都走这里，别处不要直接 setPadding。
       ⚠ 动画期间 layout 会再回调，用 imePadTarget 去重，别自己打断自己。 */
    private fun animateImePad(v: View, pad: Int) {
        if (pad == imePadTarget) return
        imePadTarget = pad
        imeAnim?.cancel()
        val a = android.animation.ValueAnimator.ofInt(v.paddingBottom, pad)
        a.duration = 260
        /* ★★ （第三轮）：和 Compose 那头对齐成**同一条 ease-in-out**（cubic-bezier(.4,0,.2,1)）。
           原先用「先快后慢」的曲线，两个动画只要差半帧，位移误差就被放大成看得见的抖动；
           改成起手很轻的曲线后，同样的时间误差只剩原来的十分之一，肉眼就看不出来了。 */
        a.interpolator = android.view.animation.PathInterpolator(0.4f, 0f, 0.2f, 1f)
        a.addUpdateListener { an -> v.setPadding(0, 0, 0, an.animatedValue as Int) }
        imeAnim = a
        a.start()
    }

    private var imeAnim: android.animation.ValueAnimator? = null
    private var imePadTarget = -1
    private var pageBgInt = 0

    @Suppress("DEPRECATION")
    private fun setRecallStatusBar(darkBackdrop: Boolean) {
        if (Build.VERSION.SDK_INT >= 30) {
            val lightStatus = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
            window.insetsController?.setSystemBarsAppearance(if (darkBackdrop) 0 else lightStatus, lightStatus)
        } else {
            val decor = window.decorView
            val lightStatus = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            decor.systemUiVisibility = if (darkBackdrop) decor.systemUiVisibility and lightStatus.inv()
                else decor.systemUiVisibility or lightStatus
        }
    }

    private fun setupImmersiveMode() {
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.setSystemBarsAppearance(
                WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS,
                WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
            )
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility =
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        }
        if (Build.VERSION.SDK_INT >= 28) {
            val attrs: WindowManager.LayoutParams = window.attributes
            attrs.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = attrs
        }
    }

    private fun detectAndroidHourCycle(ctx: android.content.Context): String {
        val is24 = android.text.format.DateFormat.is24HourFormat(ctx)
        val fmt = android.text.format.DateFormat.getTimeFormat(ctx)
        if (fmt is java.text.SimpleDateFormat) {
            val pat = fmt.toPattern()
            var inQuote = false
            for (ch in pat) {
                if (ch == '\'') {
                    inQuote = !inQuote
                    continue
                }
                if (inQuote) continue
                when (ch) {
                    'k' -> return "h24"
                    'H' -> return "h23"
                    'h' -> return "h12"
                    'K' -> return "h11"
                }
            }
        }
        return if (is24) "h23" else "h12"
    }

    companion object {
        private const val PAGE_NAME = "Yi"
    }
}
