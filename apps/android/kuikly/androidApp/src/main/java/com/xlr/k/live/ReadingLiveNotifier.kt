package com.xlr.k.live

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.xlr.k.MainActivity
import com.xlr.k.R

/**
 * 后台解卦实时态（对齐 iOS Live Activity / 灵动岛）：
 * - 单 APK 渐进增强：
 *   1) Android 16 (API 36)+ 且允许实时更新（含 One UI 8 Now Bar / ColorOS 16 流体云等标准协议机型）：
 *      自动附带 `android.requestPromotedOngoing` + `setShortCriticalText`（两字胶囊态）+ `Notification.ProgressStyle`，
 *      晋升为状态栏左侧胶囊 + 锁屏实时进度卡片；
 *   2) Android 7–15（或未开启胶囊权限）：自动降级为高优先级常驻进度通知 + 实时计时器；
 *   3) 用户关闭通知权限：静默跳过，绝不打扰或崩溃。
 * - 隐私口径与 iOS 一致：锁屏/胶囊仅显示阶段与计时，绝不暴露用户所问内容。
 */
internal object ReadingLiveNotifier {

    const val CHANNEL_ID = "suiwen_reading_live"
    const val NOTIF_ID = 9401
    const val ACTION_DISMISSED = "com.xlr.k.live.ACTION_DISMISSED"
    const val EXTRA_RECORD_ID = "record_id"

    private const val EXTRA_REQUEST_PROMOTED_ONGOING = "android.requestPromotedOngoing"
    private const val COLOR_SAND = 0xFFF0CC91.toInt()
    private const val COLOR_JADE = 0xFF8FDBC2.toInt()

    @Volatile
    private var dismissedRecordId: String = ""

    fun markDismissed(recordId: String) {
        if (recordId.isNotEmpty()) dismissedRecordId = recordId
    }

    fun isDismissed(recordId: String): Boolean =
        recordId.isNotEmpty() && dismissedRecordId == recordId

    fun clearDismissedIfNew(recordId: String) {
        if (recordId.isNotEmpty() && dismissedRecordId != recordId) {
            dismissedRecordId = ""
        }
    }

    fun hasNotificationPermission(ctx: Context): Boolean {
        val enabled = runCatching { NotificationManagerCompat.from(ctx).areNotificationsEnabled() }.getOrDefault(false)
        if (!enabled) return false
        if (Build.VERSION.SDK_INT >= 33) {
            return ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    /** Android 16+ 实时更新（类灵动岛胶囊）是否可用（反射调用，不提高 compileSdk 门槛）。 */
    fun canPostPromoted(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 36) return false
        return runCatching {
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return false
            val m = NotificationManager::class.java.getMethod("canPostPromotedNotifications")
            (m.invoke(nm) as? Boolean) == true
        }.getOrDefault(false)
    }

    fun ensureChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        // Live Updates 要求渠道不能为 IMPORTANCE_MIN；DEFAULT + 静音震动可保证置顶且不扰民
        val ch = NotificationChannel(CHANNEL_ID, "解卦实时进度", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "后台解卦期间在状态栏与锁屏显示实时进度"
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        runCatching { nm.createNotificationChannel(ch) }
    }

    private fun phaseTitle(phase: String): String = when (phase) {
        "started" -> "正在推演"
        "submitted" -> "已提交，等待断辞"
        "writing" -> "正在生成断辞"
        "completed" -> "断辞已保存"
        "interrupted" -> "解卦中断"
        "waiting" -> "打开遂问查看结果"
        else -> "解卦已结束"
    }

    private fun phaseShort(phase: String): String = when (phase) {
        "started", "submitted" -> "推演"
        "writing" -> "落笔"
        "completed" -> "已解"
        "interrupted" -> "中断"
        "waiting" -> "查看"
        else -> "结束"
    }

    private fun phaseProgress(phase: String): Int = when (phase) {
        "started" -> 18
        "submitted" -> 40
        "writing" -> 76
        "completed" -> 100
        else -> 100
    }

    private fun isRunning(phase: String): Boolean =
        phase == "started" || phase == "submitted" || phase == "writing"

    fun buildNotification(
        ctx: Context,
        recordId: String,
        phase: String,
        startedAtMs: Long,
    ): Notification {
        ensureChannel(ctx)
        val running = isRunning(phase)
        val title = phaseTitle(phase)
        val shortChip = phaseShort(phase)
        val progress = phaseProgress(phase)
        val accent = if (phase == "completed") COLOR_JADE else COLOR_SAND
        val subText = if (running) "后台解卦中，轻触返回卦台" else "轻触查看本卦断辞"

        val openUri = if (recordId.isNotEmpty()) {
            Uri.parse("suiwen://recent?id=${Uri.encode(recordId)}")
        } else {
            Uri.parse("suiwen://now")
        }
        val contentPi = PendingIntent.getActivity(
            ctx,
            9402,
            Intent(Intent.ACTION_VIEW, openUri, ctx, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val dismissPi = PendingIntent.getBroadcast(
            ctx,
            9403,
            Intent(ctx, ReadingLiveDismissReceiver::class.java).apply {
                action = ACTION_DISMISSED
                putExtra(EXTRA_RECORD_ID, recordId)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // Android 16 (API 36)+：走原生 Notification.Builder + Live Updates（状态栏胶囊 + ProgressStyle）
        if (Build.VERSION.SDK_INT >= 36) {
            val promoted = buildApi36LiveUpdate(
                ctx = ctx,
                title = title,
                subText = subText,
                shortChip = shortChip,
                progress = progress,
                running = running,
                startedAtMs = startedAtMs,
                accent = accent,
                contentPi = contentPi,
                dismissPi = dismissPi,
            )
            if (promoted != null) return promoted
        }

        // Android 7–15（或兜底）：标准常驻进度通知 + 原生计时器
        val builder = NotificationCompat.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_suiwen)
            .setContentTitle("遂问 · $title")
            .setContentText(subText)
            .setContentIntent(contentPi)
            .setDeleteIntent(dismissPi)
            .setOngoing(running)
            .setAutoCancel(!running)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setColor(accent)

        if (running && startedAtMs > 0L) {
            builder.setWhen(startedAtMs)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setProgress(100, progress, phase == "started")
        } else {
            builder.setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .setUsesChronometer(false)
                .setProgress(0, 0, false)
        }
        return builder.build()
    }

    /**
     * 通过安全反射构建 Android 16 Live Updates 通知：
     * - 不依赖 compileSdk 36，保持本仓 Windows 本机 SDK 34 直接可编；
     * - 严格满足官方晋升条件：ongoing + contentTitle + ProgressStyle + 无 customContentView + 无 colorized。
     */
    private fun buildApi36LiveUpdate(
        ctx: Context,
        title: String,
        subText: String,
        shortChip: String,
        progress: Int,
        running: Boolean,
        startedAtMs: Long,
        accent: Int,
        contentPi: PendingIntent,
        dismissPi: PendingIntent,
    ): Notification? = runCatching {
        val b = Notification.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_suiwen)
            .setContentTitle("遂问 · $title")
            .setContentText(subText)
            .setContentIntent(contentPi)
            .setDeleteIntent(dismissPi)
            .setOngoing(running)
            .setAutoCancel(!running)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setColor(accent)

        if (running && startedAtMs > 0L) {
            b.setWhen(startedAtMs)
                .setShowWhen(true)
                .setUsesChronometer(true)
        } else {
            b.setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .setUsesChronometer(false)
        }

        // 请求系统晋升为 Live Update 状态栏胶囊（Android 16 标准 Extra 键）
        if (running) {
            val extras = Bundle().apply {
                putBoolean(EXTRA_REQUEST_PROMOTED_ONGOING, true)
            }
            b.addExtras(extras)
        }

        // setShortCriticalText(CharSequence)：状态栏左侧胶囊文字（两字：推演 / 落笔 / 已解）
        runCatching {
            val m = Notification.Builder::class.java.getMethod("setShortCriticalText", CharSequence::class.java)
            m.invoke(b, shortChip)
        }

        // Notification.ProgressStyle：锁屏与通知栏原生进度轨
        if (running) {
            runCatching {
                val styleCls = Class.forName("android.app.Notification\$ProgressStyle")
                val style = styleCls.getDeclaredConstructor().newInstance()
                runCatching {
                    styleCls.getMethod("setStyledByProgress", Boolean::class.javaPrimitiveType)
                        .invoke(style, true)
                }
                runCatching {
                    styleCls.getMethod("setProgress", Int::class.javaPrimitiveType)
                        .invoke(style, progress)
                }
                val segCls = Class.forName("android.app.Notification\$ProgressStyle\$Segment")
                val segCtor = segCls.getDeclaredConstructor(Int::class.javaPrimitiveType)
                val segSetColor = segCls.getMethod("setColor", Int::class.javaPrimitiveType)
                val s1 = segCtor.newInstance(34).also { segSetColor.invoke(it, COLOR_SAND) }
                val s2 = segCtor.newInstance(33).also { segSetColor.invoke(it, COLOR_SAND) }
                val s3 = segCtor.newInstance(33).also { segSetColor.invoke(it, COLOR_JADE) }
                styleCls.getMethod("setProgressSegments", List::class.java)
                    .invoke(style, listOf(s1, s2, s3))
                b.setStyle(style as Notification.Style)
            }
        }
        b.build()
    }.getOrNull()

    fun notifyResult(ctx: Context, recordId: String, phase: String, startedAtMs: Long) {
        if (!hasNotificationPermission(ctx) || isDismissed(recordId)) return
        val n = buildNotification(ctx, recordId, phase, startedAtMs)
        runCatching { NotificationManagerCompat.from(ctx).notify(NOTIF_ID, n) }
    }

    fun cancel(ctx: Context) {
        runCatching { NotificationManagerCompat.from(ctx).cancel(NOTIF_ID) }
    }
}

/** 记录用户主动划掉实时通知，避免后续进度更新反复重推打扰用户。 */
class ReadingLiveDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ReadingLiveNotifier.ACTION_DISMISSED) {
            val id = intent.getStringExtra(ReadingLiveNotifier.EXTRA_RECORD_ID).orEmpty()
            ReadingLiveNotifier.markDismissed(id)
        }
    }
}
