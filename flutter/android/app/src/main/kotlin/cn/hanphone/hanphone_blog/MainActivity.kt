package cn.hanphone.hanphone_blog

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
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
import java.io.IOException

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

        // 文库：下载到系统「下载」目录 + 用其他应用打开（缓存文件经 FileProvider 授权）
        MethodChannel(messenger, "hanphone/docs")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val path = call.argument<String>("path")
                        val fileName = call.argument<String>("fileName").orEmpty().ifBlank { "document" }
                        val mime = call.argument<String>("mime").orEmpty().ifBlank { "application/octet-stream" }
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "path 为空", null)
                        } else {
                            try {
                                val saved = saveDocToDownloads(File(path), fileName, mime)
                                result.success(saved)
                            } catch (t: Throwable) {
                                result.error("save_failed", t.message ?: "保存失败", null)
                            }
                        }
                    }
                    "openWith" -> {
                        val path = call.argument<String>("path")
                        val mime = call.argument<String>("mime").orEmpty().ifBlank { "*/*" }
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "path 为空", null)
                        } else {
                            try {
                                openDocWithChooser(File(path), mime)
                                result.success(true)
                            } catch (t: ActivityNotFoundException) {
                                result.error("no_app", "没有可用于打开该文件的应用", null)
                            } catch (t: Throwable) {
                                result.error("open_failed", t.message ?: "打开失败", null)
                            }
                        }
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

    /** 复制临时文件到系统 Downloads（Android 10+ 走 MediaStore，旧版本落应用专属 Downloads） */
    private fun saveDocToDownloads(source: File, fileName: String, mime: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("无法创建下载文件")
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    source.inputStream().use { input -> input.copyTo(out) }
                } ?: throw IOException("无法写入下载文件")
                val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                resolver.update(uri, done, null, null)
                return "Downloads/$fileName"
            } catch (t: Throwable) {
                runCatching { resolver.delete(uri, null, null) }
                throw t
            }
        }
        val dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
        dir.mkdirs()
        var target = File(dir, fileName)
        if (target.exists()) {
            val base = fileName.substringBeforeLast('.', fileName)
            val ext = fileName.substringAfterLast('.', "").let { if (it.isBlank()) "" else ".$it" }
            target = File(dir, "${base}_${System.currentTimeMillis()}$ext")
        }
        source.inputStream().use { input -> target.outputStream().use { input.copyTo(it) } }
        return target.absolutePath
    }

    private fun openDocWithChooser(file: File, mime: String) {
        val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
        val view = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mime)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(Intent.createChooser(view, "用其他应用打开").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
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
