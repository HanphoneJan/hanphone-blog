package com.hanphone.blog.data.call

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.hanphone.blog.R

/**
 * 通话期间的前台服务：保持进程与麦克风/摄像头在后台仍可用。
 * 只负责通知栏常驻，不承载 WebRTC 信令（PeerConnection 由进程级单例 [CallManager] 持有）。
 */
class CallService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }
        val media = intent?.getStringExtra(EXTRA_MEDIA)?.let { CallMedia.fromWire(it) } ?: CallMedia.AUDIO
        val peerName = intent?.getStringExtra(EXTRA_PEER_NAME).orEmpty().ifBlank { "对方" }
        createChannel()

        val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = launch?.let {
            PendingIntent.getActivity(
                this,
                9001,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        val title = if (media == CallMedia.VIDEO) "视频通话中" else "语音通话中"
        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_CALL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(peerName)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .build()

        val type = if (media == CallMedia.VIDEO) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        } else {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(NOTIF_ID, notification, type)
            } else {
                startForeground(NOTIF_ID, notification)
            }
        } catch (e: Exception) {
            // Android 12+ 后台启动前台服务或权限缺失会抛异常；通话仍尽量继续，不因通知栏失败而崩
            android.util.Log.w("CallService", "startForeground failed: ${e.message}")
        }
        return START_NOT_STICKY
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        stopForegroundCompat()
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL_CALL) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_CALL, "通话中", NotificationManager.IMPORTANCE_LOW)
                .apply { description = "语音/视频通话进行中的常驻通知" }
        )
    }

    companion object {
        private const val CHANNEL_CALL = "call_ongoing"
        private const val NOTIF_ID = 9001
        private const val ACTION_STOP = "com.hanphone.blog.action.STOP_CALL"
        private const val EXTRA_MEDIA = "media"
        private const val EXTRA_PEER_NAME = "peerName"

        fun start(context: Context, media: CallMedia, peerName: String) {
            val intent = Intent(context, CallService::class.java).apply {
                action = "com.hanphone.blog.action.START_CALL"
                putExtra(EXTRA_MEDIA, media.wire)
                putExtra(EXTRA_PEER_NAME, peerName)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, CallService::class.java)) }
        }
    }
}
