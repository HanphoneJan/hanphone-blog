package com.hanphone.blog.util

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * 保存下载内容到系统「下载」目录（文库原文 / 聊天附件共用）。
 *
 * Android 10+ 走 MediaStore.Downloads（无需存储权限）；Android 8/9 写入应用专属
 * Downloads 目录（免存储权限）。返回给用户看的保存位置。
 */
fun saveBytesToDownloads(
    context: Context,
    fileName: String,
    mimeType: String,
    bytes: ByteArray
): String = saveToDownloads(context, fileName, mimeType) { it.write(bytes) }

/** 清理下载文件名中的非法字符（保留中文与常见标点），空名回退 fallback */
fun sanitizeFileName(name: String, fallback: String = "file"): String {
    val cleaned = name.replace(Regex("""[\\/:*?"<>|\u0000-\u001f]"""), "_").trim().trim('.')
    return cleaned.ifBlank { fallback }
}

/** 流式版本：聊天附件最大 20MB，直接边读边写，避免再额外拷一份 ByteArray */
fun saveStreamToDownloads(
    context: Context,
    fileName: String,
    mimeType: String,
    input: InputStream
): String = saveToDownloads(context, fileName, mimeType) { output -> input.copyTo(output) }

private fun saveToDownloads(
    context: Context,
    fileName: String,
    mimeType: String,
    write: (OutputStream) -> Unit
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
            resolver.openOutputStream(uri)?.use { write(it) }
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
    target.outputStream().use { write(it) }
    return target.absolutePath
}
