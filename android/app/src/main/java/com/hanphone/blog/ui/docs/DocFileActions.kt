package com.hanphone.blog.ui.docs

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.OpenInNew
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.hanphone.blog.BuildConfig
import com.hanphone.blog.ui.components.rememberToast
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.IOException
import java.util.Locale
import java.util.concurrent.TimeUnit

/** 文库文件类型 → MIME（下载与「用其他应用打开」共用） */
fun docMimeType(type: String): String = when (type.removePrefix(".").lowercase(Locale.ROOT)) {
    "pdf" -> "application/pdf"
    "html", "htm" -> "text/html"
    "md", "markdown" -> "text/markdown"
    "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    "doc" -> "application/msword"
    "txt" -> "text/plain"
    "png" -> "image/png"
    "jpg", "jpeg" -> "image/jpeg"
    else -> "application/octet-stream"
}

/** 清理文件名中的非法字符（保留中文与常见标点） */
fun sanitizeDocFileName(name: String): String {
    val cleaned = name.replace(Regex("""[\\/:*?"<>|\u0000-\u001f]"""), "_").trim().trim('.')
    return cleaned.ifBlank { "document" }
}

private class DocFileActionState(
    val downloading: Boolean,
    val download: () -> Unit,
    val openWithOtherApp: () -> Unit
)

@Composable
private fun rememberDocFileActionState(docId: String, fileName: String, mimeType: String): DocFileActionState {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val toast = rememberToast()
    var downloading by remember { mutableStateOf(false) }
    val client = remember {
        OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(90, TimeUnit.SECONDS)
            .build()
    }
    val safeName = remember(fileName) { sanitizeDocFileName(fileName) }

    suspend fun fetchBytes(): ByteArray = withContext(Dispatchers.IO) {
        val url = "${BuildConfig.API_BASE_URL}docs/${Uri.encode(docId)}/file?download=1"
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "hanphone-blog-android/${BuildConfig.VERSION_NAME}")
            .build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw IOException("HTTP ${response.code}")
            response.body?.bytes() ?: throw IOException("响应为空")
        }
    }

    return DocFileActionState(
        downloading = downloading,
        download = {
            if (!downloading) {
                scope.launch {
                    downloading = true
                    try {
                        val bytes = fetchBytes()
                        val saved = withContext(Dispatchers.IO) {
                            saveDocToDownloads(context, safeName, mimeType, bytes)
                        }
                        toast("已保存到下载：$saved")
                    } catch (e: Exception) {
                        toast("下载失败：${e.message ?: "请稍后重试"}")
                    } finally {
                        downloading = false
                    }
                }
            }
        },
        openWithOtherApp = {
            scope.launch {
                try {
                    val bytes = fetchBytes()
                    val file = withContext(Dispatchers.IO) {
                        val dir = File(context.cacheDir, "docs").apply { mkdirs() }
                        File(dir, safeName).apply { writeBytes(bytes) }
                    }
                    openDocFileWithChooser(context, file, mimeType)
                } catch (e: ActivityNotFoundException) {
                    toast("没有可用于打开该文件的应用")
                } catch (e: Exception) {
                    toast("打开失败：${e.message ?: "请稍后重试"}")
                }
            }
        }
    )
}

/** 阅读页顶栏统一的两个操作：下载到系统「下载」+ 用其他应用打开 */
@Composable
fun DocFileActionButtons(docId: String, fileName: String, mimeType: String) {
    val state = rememberDocFileActionState(docId, fileName, mimeType)
    IconButton(
        onClick = state.openWithOtherApp,
        modifier = Modifier.size(40.dp)
    ) {
        Icon(Icons.Outlined.OpenInNew, "用其他应用打开", modifier = Modifier.size(22.dp))
    }
    IconButton(
        onClick = state.download,
        enabled = !state.downloading,
        modifier = Modifier.size(40.dp)
    ) {
        if (state.downloading) {
            CircularProgressIndicator(
                modifier = Modifier.size(18.dp),
                strokeWidth = 2.dp
            )
        } else {
            Icon(Icons.Outlined.Download, "下载到本机", modifier = Modifier.size(22.dp))
        }
    }
}

private fun saveDocToDownloads(
    context: Context,
    fileName: String,
    mimeType: String,
    bytes: ByteArray
): String {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("无法创建下载文件")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IOException("无法写入下载文件")
            val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
            return "Downloads/$fileName"
        } catch (t: Throwable) {
            runCatching { resolver.delete(uri, null, null) }
            throw t
        }
    }
    // Android 8/9：写入应用专属 Downloads 目录（免存储权限）
    val dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: context.filesDir
    dir.mkdirs()
    var target = File(dir, fileName)
    if (target.exists()) {
        val base = fileName.substringBeforeLast('.', fileName)
        val ext = fileName.substringAfterLast('.', "").let { if (it.isBlank()) "" else ".$it" }
        target = File(dir, "${base}_${System.currentTimeMillis()}$ext")
    }
    target.writeBytes(bytes)
    return target.absolutePath
}

private fun openDocFileWithChooser(context: Context, file: File, mimeType: String) {
    val uri = FileProvider.getUriForFile(
        context,
        "${context.packageName}.fileprovider",
        file
    )
    val view = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, mimeType)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    context.startActivity(Intent.createChooser(view, "用其他应用打开").apply {
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    })
}
