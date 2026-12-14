package cn.hanphone.hanphone_blog

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 应用内更新：Dart 侧只发起/监听，下载与通知在 [UpdateDownloadService]。
 *
 * 通道 `hanphone/updater`：
 * - canInstall / openInstallSettings / install   安装权限与安装器（原有）
 * - startDownload(url, version, name, sha256)    「后台下载」：起前台服务（sha256 用于下载后校验）
 * - cancelDownload                               取消下载并清通知
 *
 * 通道 `hanphone/updater/progress`（EventChannel）：下载状态流，
 * 字段 phase/percent/received/total/version/path/message。
 */
class MainActivity : AudioServiceActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "hanphone/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(canInstall())
                    // 后台下载靠通知栏给进度/安装入口，Android 13+ 必须先要到通知权限
                    "ensureNotifications" -> {
                        requestNotificationsIfNeeded()
                        result.success(true)
                    }
                    "openInstallSettings" -> {
                        runCatching { startActivity(installPermissionIntent()) }
                            .onFailure { result.error("no_settings", it.message, null) }
                        result.success(null)
                    }
                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "path 为空", null)
                        } else {
                            try {
                                installApk(File(path))
                                result.success(true)
                            } catch (t: Throwable) {
                                result.error("install_failed", t.message, null)
                            }
                        }
                    }
                    "startDownload" -> {
                        val url = call.argument<String>("url")
                        val version = call.argument<String>("version").orEmpty()
                        val name = call.argument<String>("name").orEmpty()
                        val sha256 = call.argument<String>("sha256").orEmpty()
                        if (url.isNullOrBlank()) {
                            result.error("bad_args", "url 为空", null)
                        } else {
                            try {
                                startDownload(url, version, name, sha256)
                                result.success(true)
                            } catch (t: Throwable) {
                                result.error("start_failed", t.message, null)
                            }
                        }
                    }
                    "cancelDownload" -> {
                        stopService(Intent(this, UpdateDownloadService::class.java))
                        NotificationManagerCompat.from(this)
                            .cancel(UpdateDownloadService.NOTIFICATION_PROGRESS)
                        NotificationManagerCompat.from(this)
                            .cancel(UpdateDownloadService.NOTIFICATION_DONE)
                        UpdateDownloadState.reset()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(messenger, "hanphone/updater/progress")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    UpdateDownloadService.sink = { data -> events?.success(data) }
                    events?.success(UpdateDownloadState.snapshot())
                }

                override fun onCancel(arguments: Any?) {
                    UpdateDownloadService.sink = null
                }
            })
    }

    private fun requestNotificationsIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (!granted) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                71
            )
        }
    }

    private fun startDownload(url: String, version: String, name: String, sha256: String) {
        UpdateDownloadService.ensureChannels(this)
        val intent = Intent(this, UpdateDownloadService::class.java).apply {
            action = UpdateDownloadService.ACTION_START
            putExtra(UpdateDownloadService.EXTRA_URL, url)
            putExtra(UpdateDownloadService.EXTRA_VERSION, version)
            putExtra(UpdateDownloadService.EXTRA_NAME, name)
            putExtra(UpdateDownloadService.EXTRA_SHA256, sha256)
        }
        ContextCompat.startForegroundService(this, intent)
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()

    private fun installPermissionIntent(): Intent = Intent(
        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        Uri.parse("package:$packageName")
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun installApk(file: File) {
        require(file.exists()) { "安装包不存在：${file.path}" }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
    }
}
