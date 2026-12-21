package com.hanphone.blog.data.update

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import com.hanphone.blog.MainActivity
import com.hanphone.blog.R

/**
 * 应用内更新的两条通知渠道与三种通知（进度 / 完成 / 失败）。
 *
 * - 进度：`IMPORTANCE_LOW`，不出声、不弹横幅 —— 它只是「后台下载」的常驻条，
 *   用户点了后台下载之后才需要它，平时不打扰。
 * - 完成：`IMPORTANCE_DEFAULT`，允许提醒一次。用户很可能已经切到别的 App，
 *   没有声音就完全不知道装好了。
 */
object UpdateNotifications {

    const val CHANNEL_PROGRESS = "update_progress"
    const val CHANNEL_DONE = "update_done"

    /** 常驻进度条固定 id */
    const val NOTIFICATION_PROGRESS = 0x1701

    /** 完成 / 失败通知固定 id */
    const val NOTIFICATION_DONE = 0x1702

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL_PROGRESS) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_PROGRESS,
                    "更新下载",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "应用内更新的下载进度"
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                }
            )
        }
        if (nm.getNotificationChannel(CHANNEL_DONE) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_DONE,
                    "更新完成",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "新版本下载完成，可以安装"
                    setShowBadge(true)
                }
            )
        }
    }

    private fun cancelAction(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        1,
        Intent(context, UpdateActionReceiver::class.java)
            .setAction(UpdateActionReceiver.ACTION_CANCEL),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        2,
        Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    fun progress(context: Context, st: AppUpdateManager.State.Downloading): Notification {
        val indeterminate = st.total <= 0
        val text = buildString {
            if (indeterminate) {
                append(formatSize(st.downloaded))
            } else {
                append("${st.percent}% · ")
                append(formatSize(st.downloaded))
                append(" / ")
                append(formatSize(st.total))
            }
        }
        return NotificationCompat.Builder(context, CHANNEL_PROGRESS)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("正在下载 云林有风 ${st.version}")
            .setContentText(text)
            .setProgress(100, st.percent, indeterminate)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setContentIntent(openApp(context))
            .addAction(0, "取消", cancelAction(context))
            .build()
    }

    fun ready(
        context: Context,
        st: AppUpdateManager.State.Ready,
        canInstall: Boolean
    ): Notification {
        val intent = if (canInstall) {
            AppUpdateManager.installIntent(context, st.file)
        } else {
            AppUpdateManager.installPermissionIntent(context)
        }
        val content: PendingIntent = PendingIntent.getActivity(
            context,
            3,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(context, CHANNEL_DONE)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (canInstall) "云林有风 ${st.version} 已下载" else "需要允许安装应用")
            .setContentText(
                if (canInstall) "点此安装，装好后会自动打开新版本" else "在设置里允许「云林有风」安装应用后即可安装"
            )
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
    }

    fun failed(context: Context, st: AppUpdateManager.State.Failed): Notification =
        NotificationCompat.Builder(context, CHANNEL_DONE)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(
                if (st.stage == AppUpdateManager.FailureStage.VERIFY) "更新校验失败" else "更新下载失败"
            )
            .setContentText("${st.message}（点此回到 App 重试）")
            .setAutoCancel(true)
            .setContentIntent(openApp(context))
            .build()

    private fun formatSize(bytes: Long): String = when {
        bytes >= 1024L * 1024L -> "%.1f MB".format(bytes / 1024.0 / 1024.0)
        bytes >= 1024L -> "%.0f KB".format(bytes / 1024.0)
        else -> "$bytes B"
    }
}
