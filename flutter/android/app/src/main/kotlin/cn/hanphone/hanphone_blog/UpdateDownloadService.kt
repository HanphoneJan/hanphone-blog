package cn.hanphone.hanphone_blog

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import java.io.EOFException
import java.io.File
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.HttpURLConnection
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.util.concurrent.CopyOnWriteArrayList
import javax.net.ssl.SSLException

/**
 * 应用内更新的下载状态。Dart 侧通过 EventChannel `hanphone/updater/progress` 消费。
 *
 * 下载跑在 Kotlin 里、不依赖 Flutter 引擎 —— 用户划掉任务时 Flutter 引擎会被销毁，
 * 但前台服务（`stopWithTask=false`）会继续把包下完，完成后照样能点通知安装。
 */
object UpdateDownloadState {
    @Volatile var phase: String = "idle" // idle / downloading / ready / failed
    @Volatile var percent: Int = 0
    @Volatile var received: Long = 0
    @Volatile var total: Long = 0
    @Volatile var version: String = ""
    @Volatile var filePath: String? = null
    @Volatile var message: String? = null

    private val listeners = CopyOnWriteArrayList<(Map<String, Any?>) -> Unit>()

    fun snapshot(): Map<String, Any?> = mapOf(
        "phase" to phase,
        "percent" to percent,
        "received" to received,
        "total" to total,
        "version" to version,
        "path" to filePath,
        "message" to message
    )

    fun reset(phase: String = "idle") {
        this.phase = phase
        percent = 0
        received = 0
        total = 0
        filePath = null
        message = null
    }

    fun addListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.add(listener)
        listener(snapshot())
    }

    fun removeListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.remove(listener)
    }

    fun notifyListeners() {
        val data = snapshot()
        for (listener in listeners) listener(data)
    }
}

/**
 * 「后台下载」前台服务：下载 APK、把进度放进通知栏、完成后给一条「点此安装」。
 *
 * 与原生 Android 端同构：服务只负责保活与通知，真正的下载在 [UpdateDownloadService] 的
 * 工作线程里。区别是原生端的下载在 AppUpdateManager 的协程里，这里必须在 Kotlin 里，
 * 否则 Flutter 引擎一销毁下载就断了。
 */
class UpdateDownloadService : Service() {

    companion object {
        const val ACTION_START = "cn.hanphone.blog.update.START"
        const val ACTION_CANCEL = "cn.hanphone.blog.update.CANCEL"
        const val EXTRA_URL = "url"
        const val EXTRA_VERSION = "version"
        const val EXTRA_NAME = "name"
        const val EXTRA_SHA256 = "sha256"

        const val CHANNEL_PROGRESS = "update_progress"
        const val CHANNEL_DONE = "update_done"
        const val NOTIFICATION_PROGRESS = 0x1701
        const val NOTIFICATION_DONE = 0x1702

        /** Dart 侧 EventChannel 的出口；未监听时为 null */
        @Volatile var sink: ((Map<String, Any?>) -> Unit)? = null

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
                    ).apply { description = "新版本下载完成，可以安装" }
                )
            }
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var worker: Thread? = null

    @Volatile
    private var connection: HttpURLConnection? = null

    @Volatile
    private var cancelled = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannels(this)
        if (intent?.action == ACTION_CANCEL) {
            cancelled = true
            connection?.disconnect()
            UpdateDownloadState.reset()
            broadcast()
            stopSelf()
            return START_NOT_STICKY
        }
        val url = intent?.getStringExtra(EXTRA_URL)
        val version = intent?.getStringExtra(EXTRA_VERSION).orEmpty()
        val name = intent?.getStringExtra(EXTRA_NAME).orEmpty()
        val expectedSha = intent?.getStringExtra(EXTRA_SHA256).orEmpty()
        if (url.isNullOrBlank()) {
            stopSelf()
            return START_NOT_STICKY
        }
        startForegroundCompat(progressNotification(0, 0, 0, version))
        if (worker == null) {
            cancelled = false
            worker = Thread({ download(url, version, name, expectedSha) }, "update-download").apply { start() }
        }
        return START_NOT_STICKY
    }

    private fun download(url: String, version: String, name: String, expectedSha: String) {
        val dir = File(cacheDir, "updates").apply { mkdirs() }
        val safeName = name.ifBlank { "hanphone-$version.apk" }
        val target = File(dir, safeName)
        val part = File(dir, "$safeName.part")
        if (part.exists()) part.delete()
        var lastPercent = -1
        var lastNotify = 0L
        try {
            val conn = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 20_000
                readTimeout = 60_000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", "hanphone-blog-flutter/$version")
            }
            connection = conn
            val code = conn.responseCode
            if (code !in 200..299) error("下载失败：HTTP $code")
            val total = conn.contentLengthLong.coerceAtLeast(0)
            var downloaded = 0L
            conn.inputStream.use { input ->
                part.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelled) error("已取消")
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        downloaded += read
                        val percent =
                            if (total > 0) ((downloaded * 100) / total).toInt().coerceIn(0, 100) else 0
                        if (percent != lastPercent) {
                            lastPercent = percent
                            UpdateDownloadState.phase = "downloading"
                            UpdateDownloadState.percent = percent
                            UpdateDownloadState.received = downloaded
                            UpdateDownloadState.total = total
                            broadcast()
                            val now = System.currentTimeMillis()
                            // 通知刷新限流，避免每 64KB 都跨进程更新
                            if (now - lastNotify > 500 || percent == 100) {
                                lastNotify = now
                                notifyProgress(percent, downloaded, total, version)
                            }
                        }
                    }
                }
            }
            // 校验：Release 的 SHA256SUMS-<版本>.txt 给了摘要就必须一致；
            // 没给摘要同样拒绝（宁可让用户去 Release 页面手动下载）。
            if (expectedSha.isBlank()) {
                part.delete()
                throw IllegalStateException("缺少安装包校验和，已拒绝安装")
            }
            val actual = sha256Hex(part)
            if (!actual.equals(expectedSha.trim(), ignoreCase = true)) {
                part.delete()
                throw IllegalStateException("安装包校验失败（SHA-256 不一致），已删除")
            }

            if (target.exists()) target.delete()
            part.renameTo(target)
            UpdateDownloadState.phase = "ready"
            UpdateDownloadState.percent = 100
            UpdateDownloadState.filePath = target.absolutePath
            UpdateDownloadState.received = target.length()
            UpdateDownloadState.total = target.length()
            broadcast()
            notifyReady(version, target)
        } catch (t: Throwable) {
            if (part.exists()) part.delete()
            val cancelledNow = cancelled
            val message = if (cancelledNow) null else downloadFailureMessage(t)
            UpdateDownloadState.phase = if (cancelledNow) "idle" else "failed"
            UpdateDownloadState.message = message
            broadcast()
            if (!cancelledNow) notifyFailed(message ?: "下载失败")
        } finally {
            connection = null
            main.post { stopSelf() }
        }
    }

    /** 下载阶段异常 → 与实际原因一致的提示，不把英文系统异常直接透给用户 */
    private fun downloadFailureMessage(t: Throwable): String {
        val msg = t.message?.trim().orEmpty()
        return when {
            t is SocketTimeoutException ||
                t is InterruptedIOException ||
                msg.contains("timeout", ignoreCase = true) ->
                "下载失败：网络连接超时，请重试"
            t is UnknownHostException -> "下载失败：无法解析服务器地址，请检查网络"
            t is ConnectException -> "下载失败：无法连接服务器，请检查网络"
            t is SSLException -> "下载失败：安全连接失败，请检查网络或系统时间"
            t is SocketException -> "下载失败：网络连接中断，请检查网络"
            t is EOFException -> "下载失败：连接被中断，请重试"
            t is IllegalStateException && msg.isNotEmpty() -> msg
            msg.isNotEmpty() -> "下载失败：$msg"
            else -> "下载失败"
        }
    }

    private fun sha256Hex(file: File): String {
        val digest = java.security.MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun broadcast() {
        val data = UpdateDownloadState.snapshot()
        main.post { sink?.invoke(data) }
    }

    private fun progressNotification(
        percent: Int,
        received: Long,
        total: Long,
        version: String
    ): android.app.Notification {
        val text = if (total > 0) "$percent% · ${size(received)} / ${size(total)}" else size(received)
        return NotificationCompat.Builder(this, CHANNEL_PROGRESS)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("正在下载 云林有风 $version")
            .setContentText(text)
            .setProgress(100, percent, total <= 0)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .addAction(0, "取消", cancelIntent())
            .build()
    }

    private fun notifyProgress(percent: Int, received: Long, total: Long, version: String) {
        NotificationManagerCompat.from(this)
            .notify(NOTIFICATION_PROGRESS, progressNotification(percent, received, total, version))
    }

    private fun notifyReady(version: String, file: File) {
        val canInstall = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()
        val intent = if (canInstall) installIntent(file) else installPermissionIntent()
        val content = PendingIntent.getActivity(
            this, 3, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, CHANNEL_DONE)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (canInstall) "云林有风 $version 已下载" else "需要允许安装应用")
            .setContentText(
                if (canInstall) "点此安装，装好后会自动打开新版本" else "在设置里允许「云林有风」安装应用后即可安装"
            )
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
        NotificationManagerCompat.from(this).notify(NOTIFICATION_DONE, notification)
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    private fun notifyFailed(message: String) {
        val openApp = PendingIntent.getActivity(
            this,
            2,
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, CHANNEL_DONE)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("更新下载失败")
            .setContentText("$message（点此回到 App 重试）")
            .setAutoCancel(true)
            .setContentIntent(openApp)
            .build()
        NotificationManagerCompat.from(this).notify(NOTIFICATION_DONE, notification)
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    private fun cancelIntent(): PendingIntent = PendingIntent.getBroadcast(
        this,
        1,
        Intent(this, UpdateActionReceiver::class.java).setAction(ACTION_CANCEL),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun installIntent(file: File): Intent {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    private fun installPermissionIntent(): Intent = Intent(
        android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        Uri.parse("package:$packageName")
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun startForegroundCompat(notification: android.app.Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_PROGRESS,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIFICATION_PROGRESS, notification)
        }
    }

    private fun size(bytes: Long): String = when {
        bytes >= 1024L * 1024L -> "%.1f MB".format(bytes / 1024.0 / 1024.0)
        bytes >= 1024L -> "%.0f KB".format(bytes / 1024.0)
        else -> "$bytes B"
    }

    override fun onDestroy() {
        // 服务被销毁（取消 / 任务被系统回收）：让下载线程尽快退出，别把半截文件留在缓存里
        cancelled = true
        runCatching { connection?.disconnect() }
        worker = null
        super.onDestroy()
    }
}

/** 通知栏「取消」按钮 */
class UpdateActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != UpdateDownloadService.ACTION_CANCEL) return
        context.stopService(Intent(context, UpdateDownloadService::class.java))
        NotificationManagerCompat.from(context)
            .cancel(UpdateDownloadService.NOTIFICATION_PROGRESS)
        NotificationManagerCompat.from(context)
            .cancel(UpdateDownloadService.NOTIFICATION_DONE)
    }
}
