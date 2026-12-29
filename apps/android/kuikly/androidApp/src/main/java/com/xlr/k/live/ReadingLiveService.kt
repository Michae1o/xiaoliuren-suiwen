package com.xlr.k.live

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * 短时前台服务（`shortService`）：
 * - 在模型流式解卦期间保活进程与网络连接，避免用户切后台后被系统冻网断流；
 * - Android 16+ 上挂载的常驻通知会自动晋升为状态栏胶囊（类灵动岛）；
 * - Android 14+ 上实现 `onTimeout` 安全退场，超时前主动停止前台服务并留存「查看结果」通知，绝不触发 ANR/Crash；
 * - 全程外包容错，若极少数 ROM 拒绝启动前台服务则静默降级为普通通知，绝不闪退。
 */
class ReadingLiveService : Service() {

    private var currentRecordId: String = ""
    private var currentStartedAt: Long = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action.orEmpty()
        val recordId = intent?.getStringExtra(EXTRA_RECORD_ID).orEmpty()
        val phase = intent?.getStringExtra(EXTRA_PHASE).orEmpty()
        val startedAt = intent?.getLongExtra(EXTRA_STARTED_AT, 0L) ?: 0L

        when (action) {
            ACTION_UPDATE -> {
                if (recordId.isNotEmpty()) currentRecordId = recordId
                if (startedAt > 0L) currentStartedAt = startedAt
                ReadingLiveNotifier.clearDismissedIfNew(currentRecordId)

                if (phase == "started" || phase == "submitted" || phase == "writing") {
                    val notif = ReadingLiveNotifier.buildNotification(
                        this,
                        currentRecordId,
                        phase,
                        currentStartedAt,
                    )
                    val ok = runCatching {
                        if (Build.VERSION.SDK_INT >= 34) {
                            startForeground(
                                ReadingLiveNotifier.NOTIF_ID,
                                notif,
                                ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE,
                            )
                        } else {
                            startForeground(ReadingLiveNotifier.NOTIF_ID, notif)
                        }
                        true
                    }.getOrDefault(false)
                    if (!ok) {
                        ReadingLiveNotifier.notifyResult(this, currentRecordId, phase, currentStartedAt)
                    }
                } else {
                    finishAndLeaveResult(phase)
                }
            }
            ACTION_STOP -> {
                stopForegroundCompat(removeNotification = true)
                stopSelf()
            }
            else -> {
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    /** Android 14+ shortService 达到最长时限（约 3 分钟）时的系统回调：优雅退场不崩。 */
    override fun onTimeout(startId: Int) {
        finishAndLeaveResult("waiting")
    }

    private fun finishAndLeaveResult(phase: String) {
        val keepResult = phase == "completed" || phase == "interrupted" || phase == "waiting"
        stopForegroundCompat(removeNotification = !keepResult)
        if (keepResult && !ReadingLiveNotifier.isDismissed(currentRecordId)) {
            ReadingLiveNotifier.notifyResult(this, currentRecordId, phase, currentStartedAt)
        }
        stopSelf()
    }

    private fun stopForegroundCompat(removeNotification: Boolean) {
        runCatching {
            if (Build.VERSION.SDK_INT >= 24) {
                stopForeground(if (removeNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(removeNotification)
            }
        }
    }

    companion object {
        private const val ACTION_UPDATE = "com.xlr.k.live.UPDATE"
        private const val ACTION_STOP = "com.xlr.k.live.STOP"
        private const val EXTRA_RECORD_ID = "record_id"
        private const val EXTRA_PHASE = "phase"
        private const val EXTRA_STARTED_AT = "started_at"

        @Volatile
        private var lastRecordId: String = ""

        @Volatile
        private var lastStartedAt: Long = 0L

        fun update(ctx: Context, recordId: String, phase: String, startedAtMs: Long) {
            val appCtx = ctx.applicationContext
            if (phase == "dismissed") {
                stop(appCtx)
                return
            }
            if (recordId.isNotEmpty()) lastRecordId = recordId
            if (startedAtMs > 0L) lastStartedAt = startedAtMs
            val running = phase == "started" || phase == "submitted" || phase == "writing"

            // 若用户彻底关闭了通知权限，不再拉起前台服务（避免空挂），仅保证 App 内正常解卦
            if (!ReadingLiveNotifier.hasNotificationPermission(appCtx)) {
                if (!running) stop(appCtx)
                return
            }
            if (running && ReadingLiveNotifier.isDismissed(recordId)) {
                return
            }

            val i = Intent(appCtx, ReadingLiveService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_RECORD_ID, recordId)
                putExtra(EXTRA_PHASE, phase)
                putExtra(EXTRA_STARTED_AT, if (startedAtMs > 0L) startedAtMs else lastStartedAt)
            }
            val started = runCatching {
                if (running && Build.VERSION.SDK_INT >= 26) {
                    appCtx.startForegroundService(i)
                } else {
                    appCtx.startService(i)
                }
                true
            }.getOrDefault(false)

            // 极少数 ROM 若在切后台瞬间拒启前台服务，降级为普通通知发布，绝不崩溃
            if (!started) {
                ReadingLiveNotifier.notifyResult(appCtx, recordId, phase, lastStartedAt)
            }
        }

        fun stop(ctx: Context) {
            val appCtx = ctx.applicationContext
            runCatching { appCtx.stopService(Intent(appCtx, ReadingLiveService::class.java)) }
            ReadingLiveNotifier.cancel(appCtx)
        }
    }
}
