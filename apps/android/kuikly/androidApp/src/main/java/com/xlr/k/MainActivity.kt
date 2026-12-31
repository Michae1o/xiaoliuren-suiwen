package com.xlr.k

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import androidx.appcompat.app.AppCompatActivity
import androidx.core.graphics.ColorUtils
import androidx.core.view.WindowCompat
import androidx.core.view.doOnPreDraw
import com.tencent.kuikly.core.render.android.adapter.KuiklyRenderAdapterManager
import com.tencent.kuikly.core.render.android.expand.KuiklyRenderViewBaseDelegator
import com.tencent.kuikly.core.render.android.expand.KuiklyRenderViewBaseDelegatorDelegate
import com.xlr.k.adapter.KRImageAdapter
import com.xlr.k.adapter.KRLogAdapter
import com.xlr.k.adapter.KRRouterAdapter
import com.xlr.k.adapter.KRThreadAdapter
import com.xlr.k.adapter.KRUncaughtExceptionHandlerAdapter
import com.xlr.k.pages.SystemBarSpace
import com.xlr.k.pages.UiMotion

class MainActivity : AppCompatActivity() {

    private lateinit var delegator: KuiklyRenderViewBaseDelegator
    private val motionSetting = android.provider.Settings.Global.ANIMATOR_DURATION_SCALE
    private val motionObserver = object : android.database.ContentObserver(android.os.Handler(android.os.Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) {
            if (lifecycle.currentState == androidx.lifecycle.Lifecycle.State.RESUMED) syncMotion(active = true)
        }
    }

    private fun syncMotion(active: Boolean) {
        val scale = android.provider.Settings.Global.getFloat(contentResolver, motionSetting, 1f)
        val disabled = android.os.Build.VERSION.SDK_INT >= 26 && !android.animation.ValueAnimator.areAnimatorsEnabled()
        UiMotion.update(reduced = scale == 0f || disabled, active = active)
    }
    private val recallStatusBar: (Boolean) -> Unit = { darkBackdrop ->
        runOnUiThread { if (!isDestroyed) setRecallStatusBar(darkBackdrop) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        syncMotion(active = true)
        setContentView(R.layout.activity_hr)
        setupAdapters()
        com.xlr.k.LlmHost.install(applicationContext)
        com.xlr.k.LlmHost.activity = this
        com.xlr.k.pages.Platform.setRecallSystemNotifications = { value ->
            runOnUiThread { if (!isFinishing && !isDestroyed) RecallSystemReminder.setEnabled(this, value) }
        }
        syncRecallNotificationSwitch()
        handleRecallNotificationIntent(intent)
        handleWidgetIntent(intent)
        com.xlr.k.widget.SuiwenWidgetUpdater.ensureDynamicShortcuts(applicationContext)
        com.xlr.k.pages.Platform.hourCycle = { detectAndroidHourCycle(applicationContext) }
        com.xlr.k.UpdHost.install(applicationContext)
        val container = findViewById<ViewGroup>(R.id.hr_container)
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
                    syncSystemBars()
                }
            }
        }
        /* ★
           皮肤原先在 RootPage 组合里才 Skin.load()，第一帧已经用默认的 bw 画完了，
           读到 K_SKIN 再切 ⇒ 冷启动闪一帧黑白。这里在 Kuikly 视图创建前先读回来。 */
        com.xlr.k.pages.preloadSkinForHost()
        setupImmersiveMode()
        com.xlr.k.pages.Platform.setRecallStatusBackdrop = recallStatusBar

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
        /* 原生震动（shared 侧调 Platform.haptic(level)）：
           0 = 刻度（页间滑动，八卦名每换一格抽一下）· 1 = 钝感（开记录抽屉）· 2 = 重（起卦、记录菜单这类「按下去要有回音」）。
           ⚠ 同 hideIme：回调不在主线程，vibrate 本身线程无所谓，但为了跟 View 侧一致都回主线程。 */
        com.xlr.k.pages.Platform.installHaptics { level ->
            runOnUiThread {
                // 等主线程执行期间，用户可能已经关掉震动。
                if (!com.xlr.k.pages.Platform.hapticsEnabled) return@runOnUiThread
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
        com.xlr.k.pages.Platform.captureDrawerBackdrop = {
            runOnUiThread {
                if (!isFinishing && !isDestroyed) {
                    DrawerBlurHost.capture(container)
                }
            }
        }
        /* 原生记录长按浮起条目 + 浮层菜单（仿 iOS UIContextMenuInteraction）：
           · Android 12+ (API 31+) 给底层画布挂原生 GPU RenderEffect 微模糊；
           · Android 11 及以下自动退回柔和暗幕，零兼容风险；
           · 被长按条目在原位浮起为实心圆角胶囊 + 硬件柔影 + 弹簧微放大；
           · 原生菜单紧贴浮起胶囊上下弹开，可自由越过 82% 抽屉边界。 */
        com.xlr.k.pages.Platform.showPopupMenu = { anchorX, anchorY, rowX, rowY, rowW, rowH, rowTitle, rowShowDot, items, bgArgb, inkArgb, accentArgb, dangerArgb, borderArgb, dividerArgb, onPick ->
            runOnUiThread {
                if (isFinishing || isDestroyed || items.isEmpty()) return@runOnUiThread
                val density = resources.displayMetrics.density
                fun dp(v: Float) = (v * density + 0.5f).toInt()
                val dm = resources.displayMetrics
                val loc = IntArray(2)
                container.getLocationInWindow(loc)

                val root = android.widget.FrameLayout(this).apply {
                    layoutParams = android.view.ViewGroup.LayoutParams(
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                    )
                    clipChildren = false
                    clipToPadding = false
                }

                val isApi31 = android.os.Build.VERSION.SDK_INT >= 31
                val scrim = android.view.View(this).apply {
                    setBackgroundColor(if (isApi31) 0x20000000 else 0x33000000)
                    alpha = 0f
                }
                root.addView(
                    scrim,
                    android.widget.FrameLayout.LayoutParams(
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                    ),
                )

                val popup = android.widget.PopupWindow(
                    root,
                    android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                    android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                    true,
                ).apply {
                    isOutsideTouchable = false
                    isFocusable = true
                    isClippingEnabled = false
                    animationStyle = 0
                    setBackgroundDrawable(android.graphics.drawable.ColorDrawable(android.graphics.Color.TRANSPARENT))
                }

                var dismissed = false
                var blurAnim: android.animation.ValueAnimator? = null
                fun applyBlur(radius: Float) {
                    if (android.os.Build.VERSION.SDK_INT >= 31) {
                        if (radius <= 0.35f) {
                            container.setRenderEffect(null)
                        } else {
                            container.setRenderEffect(
                                android.graphics.RenderEffect.createBlurEffect(
                                    radius, radius, android.graphics.Shader.TileMode.CLAMP
                                )
                            )
                        }
                    }
                }
                popup.setOnDismissListener {
                    blurAnim?.cancel()
                    applyBlur(0f)
                }

                // 1) 原位浮起全圆角药丸（对齐 iOS Photo 1：纯胶囊半圆端头 + 柔和硬件阴影）
                val liftLeft = loc[0] + rowX.toInt() + dp(12f)
                val liftTop = loc[1] + rowY.toInt()
                val liftW = (rowW.toInt() + dp(10f)).coerceAtMost(dm.widthPixels - liftLeft - dp(12f)).coerceAtLeast(dp(140f))
                val liftH = rowH.toInt().coerceAtLeast(dp(46f))
                val solidBg = (bgArgb and 0x00FFFFFF) or (0xFF shl 24)

                val liftedRow = android.widget.LinearLayout(this).apply {
                    orientation = android.widget.LinearLayout.HORIZONTAL
                    gravity = android.view.Gravity.CENTER_VERTICAL
                    setPadding(dp(18f), 0, dp(18f), 0)
                    background = android.graphics.drawable.GradientDrawable().apply {
                        shape = android.graphics.drawable.GradientDrawable.RECTANGLE
                        cornerRadius = liftH / 2f
                        setColor(solidBg)
                    }
                    elevation = 0f
                    outlineProvider = android.view.ViewOutlineProvider.BACKGROUND
                    clipToOutline = true
                    setLayerType(android.view.View.LAYER_TYPE_HARDWARE, null)
                }
                val titleTv = android.widget.TextView(this).apply {
                    text = rowTitle
                    setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 15.5f)
                    setTextColor(inkArgb)
                    maxLines = 1
                    ellipsize = android.text.TextUtils.TruncateAt.END
                }
                liftedRow.addView(
                    titleTv,
                    android.widget.LinearLayout.LayoutParams(
                        0,
                        android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
                        1f,
                    ),
                )
                if (rowShowDot) {
                    val dot = android.view.View(this).apply {
                        background = android.graphics.drawable.GradientDrawable().apply {
                            shape = android.graphics.drawable.GradientDrawable.OVAL
                            setColor((accentArgb and 0x00FFFFFF) or (0xBF shl 24))
                        }
                    }
                    liftedRow.addView(
                        dot,
                        android.widget.LinearLayout.LayoutParams(dp(5f), dp(5f)).apply {
                            marginStart = dp(8f)
                        },
                    )
                }
                root.addView(
                    liftedRow,
                    android.widget.FrameLayout.LayoutParams(liftW, liftH).apply {
                        leftMargin = liftLeft
                        topMargin = liftTop
                    },
                )

                // 2) 原生菜单卡片（对齐 iOS Photo 1：216dp 宽 + 22dp 大圆角 + 左侧 18dp 细线图标）
                val menuW = dp(216f)
                val card = android.widget.LinearLayout(this).apply {
                    orientation = android.widget.LinearLayout.VERTICAL
                    setPadding(0, dp(8f), 0, dp(8f))
                    background = android.graphics.drawable.GradientDrawable().apply {
                        shape = android.graphics.drawable.GradientDrawable.RECTANGLE
                        cornerRadius = 22f * density
                        setColor((bgArgb and 0x00FFFFFF) or (0xF2 shl 24))
                        setStroke(dp(0.85f).coerceAtLeast(1), borderArgb)
                    }
                    elevation = 18f * density
                    outlineProvider = android.view.ViewOutlineProvider.BACKGROUND
                    clipToOutline = true
                    setLayerType(android.view.View.LAYER_TYPE_HARDWARE, null)
                }

                var flip = false
                var curProg = 0f
                val maxBlur = 8f
                val maxElev = 14f * density
                val slideDist = dp(10f).toFloat()

                fun applyFrame(p: Float) {
                    curProg = p
                    val clamped = p.coerceIn(0f, 1f)
                    scrim.alpha = clamped
                    applyBlur(maxBlur * clamped)
                    // 浮起药丸：带轻微回弹的丝滑抬起与落回
                    val liftScale = 1f + 0.028f * p
                    liftedRow.scaleX = liftScale
                    liftedRow.scaleY = liftScale
                    liftedRow.translationY = -dp(1.5f) * clamped
                    liftedRow.elevation = maxElev * clamped
                    liftedRow.alpha = (clamped * 3.5f).coerceIn(0f, 1f)
                    // 菜单卡片：从药丸边缘弹性展开 / 收回
                    val cardScale = 0.86f + 0.14f * p
                    card.scaleX = cardScale
                    card.scaleY = cardScale
                    card.translationY = (1f - clamped) * (if (flip) slideDist else -slideDist)
                    card.alpha = (clamped * 1.45f).coerceIn(0f, 1f)
                }

                fun dismissWithAnim(pickedIdx: Int? = null) {
                    if (dismissed) return
                    dismissed = true
                    blurAnim?.cancel()
                    val startP = curProg.coerceIn(0f, 1f)
                    blurAnim = android.animation.ValueAnimator.ofFloat(startP, 0f).apply {
                        duration = 210L
                        interpolator = android.view.animation.PathInterpolator(0.32f, 0f, 0.2f, 1f)
                        addUpdateListener { a -> applyFrame(a.animatedValue as Float) }
                        addListener(object : android.animation.AnimatorListenerAdapter() {
                            override fun onAnimationEnd(animation: android.animation.Animator) {
                                applyBlur(0f)
                                try { popup.dismiss() } catch (_: Throwable) {}
                                if (pickedIdx != null) onPick(pickedIdx)
                            }
                        })
                        start()
                    }
                }

                root.isFocusableInTouchMode = true
                root.setOnKeyListener { _, keyCode, event ->
                    if (keyCode == android.view.KeyEvent.KEYCODE_BACK && event.action == android.view.KeyEvent.ACTION_UP) {
                        dismissWithAnim(null)
                        true
                    } else false
                }
                root.setOnClickListener { dismissWithAnim(null) }
                scrim.setOnClickListener { dismissWithAnim(null) }
                liftedRow.setOnClickListener { dismissWithAnim(null) }

                val rippleColor = android.content.res.ColorStateList.valueOf(
                    (inkArgb and 0x00FFFFFF) or (0x18 shl 24)
                )
                fun menuIconView(label: String, color: Int): android.view.View {
                    val sz = dp(18f)
                    return object : android.view.View(this) {
                        private val p = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                            this.color = color
                            style = android.graphics.Paint.Style.STROKE
                            strokeWidth = 1.45f * density
                            strokeCap = android.graphics.Paint.Cap.ROUND
                            strokeJoin = android.graphics.Paint.Join.ROUND
                        }
                        private val pf = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                            this.color = color
                            style = android.graphics.Paint.Style.FILL
                        }
                        override fun onDraw(c: android.graphics.Canvas) {
                            val u = width / 18f
                            when (label) {
                                "看这一卦" -> {
                                    c.drawRoundRect(3f * u, 2.2f * u, 13.5f * u, 15.8f * u, 1.8f * u, 1.8f * u, p)
                                    c.drawLine(5.8f * u, 6.2f * u, 10.6f * u, 6.2f * u, p)
                                    c.drawLine(5.8f * u, 9.2f * u, 9.4f * u, 9.2f * u, p)
                                    c.drawCircle(12.2f * u, 12.2f * u, 2.3f * u, p)
                                    c.drawLine(14.0f * u, 14.0f * u, 15.8f * u, 15.8f * u, p)
                                }
                                "应验" -> {
                                    c.drawCircle(9f * u, 9f * u, 6.8f * u, p)
                                    c.drawLine(6.0f * u, 9.2f * u, 8.2f * u, 11.4f * u, p)
                                    c.drawLine(8.2f * u, 11.4f * u, 12.2f * u, 6.8f * u, p)
                                }
                                "没应验" -> {
                                    c.drawCircle(9f * u, 9f * u, 6.8f * u, p)
                                    c.drawLine(6.5f * u, 6.5f * u, 11.5f * u, 11.5f * u, p)
                                    c.drawLine(11.5f * u, 6.5f * u, 6.5f * u, 11.5f * u, p)
                                }
                                "接着问" -> {
                                    c.drawRoundRect(2.5f * u, 3.2f * u, 15.5f * u, 13.0f * u, 3f * u, 3f * u, p)
                                    c.drawLine(6.2f * u, 13.0f * u, 4.5f * u, 15.5f * u, p)
                                    c.drawLine(4.5f * u, 15.5f * u, 9.2f * u, 13.0f * u, p)
                                }
                                "复制断辞" -> {
                                    c.drawRoundRect(6.0f * u, 5.5f * u, 14.8f * u, 15.5f * u, 2f * u, 2f * u, p)
                                    c.drawLine(3.5f * u, 12.2f * u, 3.5f * u, 3.5f * u, p)
                                    c.drawLine(3.5f * u, 3.5f * u, 11.2f * u, 3.5f * u, p)
                                }
                                "多选" -> {
                                    c.drawCircle(4.2f * u, 6.0f * u, 1.8f * u, p)
                                    c.drawCircle(4.2f * u, 12.2f * u, 1.8f * u, p)
                                    c.drawLine(8.2f * u, 6.0f * u, 15.2f * u, 6.0f * u, p)
                                    c.drawLine(8.2f * u, 12.2f * u, 15.2f * u, 12.2f * u, p)
                                }
                                "删除" -> {
                                    c.drawLine(3.2f * u, 5.0f * u, 14.8f * u, 5.0f * u, p)
                                    c.drawLine(6.8f * u, 2.8f * u, 11.2f * u, 2.8f * u, p)
                                    c.drawLine(4.8f * u, 5.0f * u, 5.5f * u, 14.8f * u, p)
                                    c.drawLine(13.2f * u, 5.0f * u, 12.5f * u, 14.8f * u, p)
                                    c.drawLine(5.5f * u, 14.8f * u, 12.5f * u, 14.8f * u, p)
                                    c.drawLine(7.6f * u, 8.0f * u, 7.6f * u, 12.0f * u, p)
                                    c.drawLine(10.4f * u, 8.0f * u, 10.4f * u, 12.0f * u, p)
                                }
                                else -> c.drawCircle(9f * u, 9f * u, 2.2f * u, pf)
                            }
                        }
                    }.apply {
                        layoutParams = android.widget.LinearLayout.LayoutParams(sz, sz)
                    }
                }

                items.forEachIndexed { idx, (label, danger) ->
                    if (danger && idx > 0) {
                        val div = android.view.View(this).apply {
                            setBackgroundColor(dividerArgb)
                        }
                        card.addView(
                            div,
                            android.widget.LinearLayout.LayoutParams(
                                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                                dp(0.7f).coerceAtLeast(1),
                            ).apply {
                                topMargin = dp(5f)
                                bottomMargin = dp(5f)
                                marginStart = dp(18f)
                                marginEnd = dp(18f)
                            },
                        )
                    }
                    val itemColor = if (danger) dangerArgb else inkArgb
                    val itemRow = android.widget.LinearLayout(this).apply {
                        orientation = android.widget.LinearLayout.HORIZONTAL
                        gravity = android.view.Gravity.CENTER_VERTICAL
                        setPadding(dp(18f), 0, dp(18f), 0)
                        isClickable = true
                        isFocusable = true
                        background = android.graphics.drawable.RippleDrawable(
                            rippleColor,
                            null,
                            android.graphics.drawable.ColorDrawable(android.graphics.Color.WHITE),
                        )
                        setOnClickListener { dismissWithAnim(idx) }
                    }
                    itemRow.addView(menuIconView(label, itemColor))
                    val tv = android.widget.TextView(this).apply {
                        text = label
                        setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 15.5f)
                        setTextColor(itemColor)
                    }
                    itemRow.addView(
                        tv,
                        android.widget.LinearLayout.LayoutParams(
                            0,
                            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
                            1f,
                        ).apply { marginStart = dp(14f) },
                    )
                    card.addView(
                        itemRow,
                        android.widget.LinearLayout.LayoutParams(
                            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                            dp(46f),
                        ),
                    )
                }

                card.measure(
                    android.view.View.MeasureSpec.makeMeasureSpec(menuW, android.view.View.MeasureSpec.EXACTLY),
                    android.view.View.MeasureSpec.makeMeasureSpec(0, android.view.View.MeasureSpec.UNSPECIFIED),
                )
                val menuH = card.measuredHeight
                val margin = dp(14f)
                val gap = dp(12f)
                val px = liftLeft.coerceIn(margin, (dm.widthPixels - menuW - margin).coerceAtLeast(margin))
                val belowY = liftTop + liftH + gap
                flip = belowY + menuH + margin > dm.heightPixels
                val py = if (flip) {
                    (liftTop - menuH - gap).coerceAtLeast(margin)
                } else {
                    belowY
                }

                root.addView(
                    card,
                    android.widget.FrameLayout.LayoutParams(menuW, android.view.ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                        leftMargin = px
                        topMargin = py
                    },
                )

                liftedRow.pivotX = liftW * 0.25f
                liftedRow.pivotY = liftH / 2f
                card.pivotX = dp(36f).toFloat()
                card.pivotY = if (flip) menuH.toFloat() else 0f
                applyFrame(0f)

                popup.showAtLocation(window.decorView, android.view.Gravity.NO_GRAVITY, 0, 0)
                root.requestFocus()
                // 同步物理曲线：遮暗 + GPU 模糊 + 药丸浮起 + 菜单展开 同频一气呵成
                blurAnim = android.animation.ValueAnimator.ofFloat(0f, 1f).apply {
                    duration = 280L
                    interpolator = android.view.animation.OvershootInterpolator(0.85f)
                    addUpdateListener { a -> applyFrame(a.animatedValue as Float) }
                    start()
                }
            }
        }
        val delegate = object : KuiklyRenderViewBaseDelegatorDelegate {
            override fun registerExternalRenderView(export: com.tencent.kuikly.core.render.android.IKuiklyRenderExport) {
                export.renderViewExport("XLRRealtimeFog", { context -> com.xlr.k.fog.RealtimeFogView(context) })
                export.renderViewExport("XLRDrawerBlur", { context -> com.xlr.k.DrawerBlurView(context) })
                export.renderViewExport("XLRRecallAtmosphere", { context -> com.xlr.k.recall.RecallAtmosphereView(context) })
                export.renderViewExport("XLRRecallSeasonal", { context -> com.xlr.k.recall.RecallSeasonalView(context) })
            }
        }
        delegator = KuiklyRenderViewBaseDelegator(delegate)
        // contextCode 传 ""，即 JVM 模式：共享模块的 Kotlin 代码直接编进 APK
        delegator.onAttach(container, "", PAGE_NAME, mapOf<String, Any>("appId" to 1))
        // 这三组自检仅输出诊断信息，使用固定样本。让首帧先排版，检查在后台按原顺序执行。
        container.doOnPreDraw {
            kotlin.concurrent.thread(name = "xlr-check", isDaemon = true) {
                android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
                android.util.Log.i("XLRCHECK", com.xlr.k.judge.selfCheck())
                android.util.Log.i("XLRCHECK", com.xlr.k.judge.quickSelfCheck())
                android.util.Log.i("XLRCHECK", com.xlr.k.judge.extrasSelfCheck())
            }
        }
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
        contentResolver.registerContentObserver(android.provider.Settings.Global.getUriFor(motionSetting), false, motionObserver)
        syncMotion(active = true)
        com.xlr.k.pages.setRecallReminderForeground(true)
        RecallSystemReminder.refresh(this)
        syncRecallNotificationSwitch()
        /* 小组件原地换肤后，主 App 回前台同步最新皮肤 */
        com.xlr.k.pages.widgetSyncSkinFromHost(com.xlr.k.pages.widgetCurrentSkin())
        if (::delegator.isInitialized) delegator.onResume()
    }

    override fun onPause() {
        contentResolver.unregisterContentObserver(motionObserver)
        syncMotion(active = false)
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
        handleWidgetIntent(intent)
    }

    private fun handleRecallNotificationIntent(intent: android.content.Intent?) {
        if (intent?.getBooleanExtra("xlr_recall_tap", false) == true) {
            val monthly = intent.getBooleanExtra("xlr_recall_monthly", false)
            intent.removeExtra("xlr_recall_tap")
            com.xlr.k.pages.requestRecallReminderFromNotification(monthly)
        }
    }

    private fun handleWidgetIntent(intent: android.content.Intent?) {
        val uri = intent?.data ?: return
        if (!uri.scheme.equals("suiwen", ignoreCase = true)) return
        val host = uri.host.orEmpty().lowercase()
        when (host) {
            "now", "" -> com.xlr.k.pages.requestWidgetRoute("now")
            "ask" -> com.xlr.k.pages.requestWidgetRoute("ask")
            "recent" -> com.xlr.k.pages.requestWidgetRoute("recent", uri.getQueryParameter("id").orEmpty())
            else -> return
        }
        intent.data = null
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
        // 仅 API 30+ 的全屏窗口需要底部避让。返回原始 insets，键盘仍由下方的可见区实测驱动。
        v.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            val density = view.resources.displayMetrics.density
            SystemBarSpace.update(bars.top / density + 4f, bars.bottom / density)
            insets
        }
        v.requestApplyInsets()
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

    private var recallBackdrop = false

    private fun setRecallStatusBar(darkBackdrop: Boolean) {
        recallBackdrop = darkBackdrop
        syncSystemBars()
    }

    // 从回观看完返回时，图标恢复到当前皮肤。系统栏在深色页面也保持足够的对比度。
    private fun syncSystemBars() {
        val lightSurface = !recallBackdrop && pageBgInt != 0 && ColorUtils.calculateLuminance(pageBgInt) > 0.4
        val bars = WindowCompat.getInsetsController(window, window.decorView)
        bars.isAppearanceLightStatusBars = lightSurface
        bars.isAppearanceLightNavigationBars = lightSurface
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) syncSystemBars()
    }

    private fun setupImmersiveMode() {
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility =
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        }
        syncSystemBars()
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
