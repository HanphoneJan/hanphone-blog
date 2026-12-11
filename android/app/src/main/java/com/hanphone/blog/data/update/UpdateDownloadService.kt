package com.hanphone.blog.data.update

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationManagerCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

/**
 * 「后台下载」的前台服务：让更新下载在切走 App、锁屏、甚至划掉任务之后继续。
 *
 * 它**不负责下载本身** —— 下载仍在 [AppUpdateManager] 的应用级协程里；这个服务只做三件事：
 * 1. 把进程钉住（前台服务，`stopWithTask=false`，划掉任务也不会被回收）；
 * 2. 把 [AppUpdateManager.state] 渲染成通知栏进度；
 * 3. 结束后换成「点此安装」的通知，然后自己停掉。
 *
 * 为什么下载不搬进来：下载状态（进度/文件路径）本来就在内存里，搬进服务只会多一层绑定，
 * 而前台服务已经解决了「进程会不会被杀」这个真问题。
 */
class UpdateDownloadService : Service() {

    private var job: Job? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_CANCEL) {
            AppUpdateManager.cancel()
            stopSelf()
            return START_NOT_STICKY
        }
        UpdateNotifications.ensureChannels(this)

        // 5 秒内必须进前台，哪怕当前已经是完成/失败态：先用进度条占位，随后立刻收尾
        val state = AppUpdateManager.state.value
        startForegroundCompat(
            if (state is AppUpdateManager.State.Downloading) {
                UpdateNotifications.progress(this, state)
            } else {
                UpdateNotifications.progress(
                    this,
                    AppUpdateManager.State.Downloading(
                        version = "",
                        percent = 0,
                        downloaded = 0,
                        total = 0
                    )
                )
            }
        )

        if (job == null) {
            job = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate).launch {
                AppUpdateManager.state.collectLatest { st ->
                    when (st) {
                        is AppUpdateManager.State.Downloading ->
                            NotificationManagerCompat.from(this@UpdateDownloadService)
                                .notify(
                                    UpdateNotifications.NOTIFICATION_PROGRESS,
                                    UpdateNotifications.progress(this@UpdateDownloadService, st)
                                )

                        is AppUpdateManager.State.Ready -> {
                            NotificationManagerCompat.from(this@UpdateDownloadService)
                                .notify(
                                    UpdateNotifications.NOTIFICATION_DONE,
                                    UpdateNotifications.ready(
                                        this@UpdateDownloadService,
                                        st,
                                        AppUpdateManager.canInstall(this@UpdateDownloadService)
                                    )
                                )
                            stopSelf()
                        }

                        is AppUpdateManager.State.Failed -> {
                            NotificationManagerCompat.from(this@UpdateDownloadService)
                                .notify(
                                    UpdateNotifications.NOTIFICATION_DONE,
                                    UpdateNotifications.failed(this@UpdateDownloadService, st)
                                )
                            stopSelf()
                        }

                        AppUpdateManager.State.Idle -> stopSelf()
                    }
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun startForegroundCompat(notification: android.app.Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                UpdateNotifications.NOTIFICATION_PROGRESS,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(UpdateNotifications.NOTIFICATION_PROGRESS, notification)
        }
    }

    override fun onDestroy() {
        job?.cancel()
        job = null
        super.onDestroy()
    }

    companion object {
        const val ACTION_CANCEL = "com.hanphone.blog.update.CANCEL"
    }
}

/**
 * 通知栏「取消」按钮的接收者。放在独立 BroadcastReceiver 里，是因为服务在完成/失败后
 * 已经停掉了，取消按钮仍要能清掉通知和半截文件。
 */
class UpdateActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            ACTION_CANCEL -> {
                AppUpdateManager.cancel()
                context.stopService(Intent(context, UpdateDownloadService::class.java))
                NotificationManagerCompat.from(context)
                    .cancel(UpdateNotifications.NOTIFICATION_PROGRESS)
                NotificationManagerCompat.from(context)
                    .cancel(UpdateNotifications.NOTIFICATION_DONE)
            }
        }
    }

    companion object {
        const val ACTION_CANCEL = "com.hanphone.blog.update.ACTION_CANCEL"
    }
}
