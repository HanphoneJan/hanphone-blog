package cn.hanphone.hanphone_blog

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.util.Size
import android.webkit.MimeTypeMap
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
import java.util.Locale
import java.util.concurrent.Executors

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

    private val mediaExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingCameraResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private var pendingSystemPickResult: MethodChannel.Result? = null
    private var pendingAllFilesResult: MethodChannel.Result? = null
    private val cameraRequestCode = 419
    private val pickImageRequestCode = 420
    private val allFilesAccessRequestCode = 421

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

        // 私信附件：应用内相册/文件选择（MediaStore 列表 + 缩略图 + 复制到缓存）
        MethodChannel(messenger, "hanphone/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listImages" -> runMediaAsync(result) { listGalleryImages() }
                    "listFiles" -> runMediaAsync(result) { listRecentFiles() }
                    "copyUri" -> {
                        val uriStr = call.argument<String>("uri")
                        val name = call.argument<String>("name")
                        val mime = call.argument<String>("mime")
                        if (uriStr.isNullOrBlank()) {
                            result.error("bad_args", "uri 为空", null)
                        } else {
                            runMediaAsync(result) {
                                copyUriToCache(Uri.parse(uriStr), name, mime)
                            }
                        }
                    }
                    "capturePhoto" -> {
                        if (pendingCameraResult != null) {
                            result.error("busy", "相机正在打开", null)
                        } else {
                            try {
                                launchCameraForResult(result)
                            } catch (t: Throwable) {
                                result.error("camera_failed", t.message ?: "无法打开相机", null)
                            }
                        }
                    }
                    "pickSystemImage" -> {
                        if (pendingSystemPickResult != null) {
                            result.error("busy", "选择器正在打开", null)
                        } else {
                            try {
                                launchSystemImagePicker(result)
                            } catch (t: Throwable) {
                                result.error("pick_failed", t.message ?: "无法打开相册", null)
                            }
                        }
                    }
                    "canManageAllFiles" -> result.success(hasAllFilesAccess())
                    "requestAllFilesAccess" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                            result.success(true)
                        } else if (pendingAllFilesResult != null) {
                            result.error("busy", "设置页正在打开", null)
                        } else {
                            try {
                                pendingAllFilesResult = result
                                startActivityForResult(allFilesAccessIntent(), allFilesAccessRequestCode)
                            } catch (t: Throwable) {
                                pendingAllFilesResult = null
                                result.error("settings_failed", t.message ?: "无法打开设置", null)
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

    private fun runMediaAsync(result: MethodChannel.Result, block: () -> Any?) {
        mediaExecutor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (t: Throwable) {
                mainHandler.post {
                    result.error("media_error", t.message ?: "读取失败", null)
                }
            }
        }
    }

    private fun listGalleryImages(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val thumbDir = File(cacheDir, "chat_thumbs").apply { mkdirs() }
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.SIZE,
            MediaStore.Images.Media.DATE_MODIFIED
        )
        contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            projection,
            null,
            null,
            "${MediaStore.Images.Media.DATE_MODIFIED} DESC"
        )?.use { c ->
            val idIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            val nameIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
            val sizeIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
            val dateIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
            while (c.moveToNext() && out.size < 200) {
                val size = c.getLong(sizeIdx)
                if (size <= 0L) continue
                val name = c.getString(nameIdx)?.takeIf { it.isNotBlank() } ?: continue
                val id = c.getLong(idIdx)
                val date = c.getLong(dateIdx)
                val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                val thumb = File(thumbDir, "${id}_${date}.jpg")
                if (!thumb.exists() || thumb.length() == 0L) {
                    generateThumbnail(uri, thumb)
                }
                out.add(
                    mapOf(
                        "uri" to uri.toString(),
                        "thumbPath" to if (thumb.exists() && thumb.length() > 0) thumb.absolutePath else "",
                        "name" to name,
                        "size" to size,
                        "date" to date * 1000L
                    )
                )
            }
        }
        return out
    }

    private fun generateThumbnail(uri: Uri, out: File) {
        try {
            val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                contentResolver.loadThumbnail(uri, Size(240, 240), null)
            } else {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                contentResolver.openInputStream(uri)?.use {
                    BitmapFactory.decodeStream(it, null, bounds)
                }
                val longest = maxOf(bounds.outWidth, bounds.outHeight)
                var sample = 1
                while (longest / sample > 480) sample *= 2
                val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                contentResolver.openInputStream(uri)?.use {
                    BitmapFactory.decodeStream(it, null, opts)
                }
            }
            if (bitmap != null) {
                out.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 82, it) }
                bitmap.recycle()
            }
        } catch (_: Throwable) {
            out.delete()
        }
    }

    private fun fileExtension(name: String): String =
        name.substringAfterLast('.', "").lowercase(Locale.ROOT)

    private fun listRecentFiles(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val collection = MediaStore.Files.getContentUri("external")
        val projection = mutableListOf(
            MediaStore.Files.FileColumns._ID,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Files.FileColumns.MIME_TYPE,
            MediaStore.Files.FileColumns.SIZE,
            MediaStore.Files.FileColumns.DATE_MODIFIED
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.Files.FileColumns.RELATIVE_PATH)
        }
        contentResolver.query(
            collection,
            projection.toTypedArray(),
            null,
            null,
            "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC"
        )?.use { c ->
            val idIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
            val nameIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DISPLAY_NAME)
            val mimeIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.MIME_TYPE)
            val sizeIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.SIZE)
            val dateIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATE_MODIFIED)
            val pathIdx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                c.getColumnIndex(MediaStore.Files.FileColumns.RELATIVE_PATH)
            } else -1
            while (c.moveToNext() && out.size < 400) {
                val name = c.getString(nameIdx)?.takeIf { it.isNotBlank() } ?: continue
                if (name.startsWith(".")) continue
                val size = c.getLong(sizeIdx)
                if (size <= 0L) continue
                if (pathIdx >= 0) {
                    val path = c.getString(pathIdx).orEmpty()
                    if (path.startsWith("Android/data") || path.startsWith("Android/obb") ||
                        path.startsWith("Android/media")
                    ) continue
                }
                var mime = c.getString(mimeIdx).orEmpty()
                if (mime == "vnd.android.document/directory") continue
                if (mime.isBlank()) {
                    mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(fileExtension(name))
                        ?: "application/octet-stream"
                }
                val ext = fileExtension(name)
                val isImage = mime.startsWith("image/") || ext in setOf(
                    "png", "jpg", "jpeg", "gif", "webp", "bmp", "heic", "heif", "avif"
                )
                if (isImage) continue
                val id = c.getLong(idIdx)
                val uri = ContentUris.withAppendedId(collection, id)
                out.add(
                    mapOf(
                        "uri" to uri.toString(),
                        "name" to name,
                        "mime" to mime,
                        "size" to size,
                        "date" to c.getLong(dateIdx) * 1000L
                    )
                )
            }
        }
        return out
    }

    private fun queryDisplayName(uri: Uri): String? = runCatching {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (idx >= 0 && c.moveToFirst()) c.getString(idx) else null
        }
    }.getOrNull()

    private fun copyUriToCache(uri: Uri, nameArg: String?, mimeArg: String?): Map<String, Any?> {
        val name = nameArg?.takeIf { it.isNotBlank() }
            ?: queryDisplayName(uri)?.takeIf { it.isNotBlank() }
            ?: "file_${System.currentTimeMillis()}"
        val mime = mimeArg?.takeIf { it.isNotBlank() }
            ?: contentResolver.getType(uri)
            ?: "application/octet-stream"
        val parent = File(cacheDir, "chat_picked").apply { mkdirs() }
        // 单独子目录保证 basename 就是原始文件名：XFile.name 在 io 平台取路径末段，会忽略构造参数里的 name
        val dir = File(parent, System.currentTimeMillis().toString()).apply { mkdirs() }
        val safe = name.replace(Regex("""[\\/:*?"<>|\s]+"""), "_").take(80).ifBlank { "file" }
        val out = File(dir, safe)
        contentResolver.openInputStream(uri)?.use { input ->
            out.outputStream().use { output -> input.copyTo(output) }
        } ?: throw IOException("无法读取所选文件")
        return mapOf(
            "path" to out.absolutePath,
            "name" to name,
            "mime" to mime,
            "size" to out.length()
        )
    }

    private fun launchCameraForResult(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw IllegalStateException("未授予相机权限")
        }
        val dir = File(cacheDir, "chat_camera").apply { mkdirs() }
        val file = File(dir, "照片_${System.currentTimeMillis()}.jpg")
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
            putExtra(MediaStore.EXTRA_OUTPUT, uri)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            clipData = ClipData.newRawUri("", uri)
        }
        if (intent.resolveActivity(packageManager) == null) {
            throw ActivityNotFoundException("没有可用的相机应用")
        }
        pendingCameraResult = result
        pendingCameraFile = file
        startActivityForResult(intent, cameraRequestCode)
    }

    private fun hasAllFilesAccess(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.R || Environment.isExternalStorageManager()

    private fun allFilesAccessIntent(): Intent =
        Intent(
            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
            Uri.parse("package:$packageName")
        )

    private fun launchSystemImagePicker(result: MethodChannel.Result) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES).apply { setType("image/*") }
        } else {
            Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
        }
        if (intent.resolveActivity(packageManager) == null) {
            throw ActivityNotFoundException("没有可用的相册应用")
        }
        pendingSystemPickResult = result
        startActivityForResult(intent, pickImageRequestCode)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == cameraRequestCode) {
            val pending = pendingCameraResult ?: return
            pendingCameraResult = null
            val file = pendingCameraFile
            pendingCameraFile = null
            if (resultCode == Activity.RESULT_OK && file != null && file.exists() && file.length() > 0) {
                pending.success(
                    mapOf(
                        "path" to file.absolutePath,
                        "name" to file.name,
                        "mime" to "image/jpeg",
                        "size" to file.length()
                    )
                )
            } else {
                file?.delete()
                pending.success(null)
            }
        } else if (requestCode == pickImageRequestCode) {
            val pending = pendingSystemPickResult ?: return
            pendingSystemPickResult = null
            val uri = data?.data
            if (resultCode == Activity.RESULT_OK && uri != null) {
                pending.success(mapOf("uri" to uri.toString()))
            } else {
                pending.success(null)
            }
        } else if (requestCode == allFilesAccessRequestCode) {
            val pending = pendingAllFilesResult ?: return
            pendingAllFilesResult = null
            pending.success(hasAllFilesAccess())
        }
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
