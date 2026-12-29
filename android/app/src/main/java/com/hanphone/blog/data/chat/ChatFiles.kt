package com.hanphone.blog.data.chat

import com.hanphone.blog.AppDomains

import android.content.Context
import android.net.Uri
import com.hanphone.blog.BuildConfig
import com.hanphone.blog.data.auth.TokenRefresher
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.util.Jwt
import com.hanphone.blog.util.saveStreamToDownloads
import com.hanphone.blog.util.sanitizeFileName
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * 聊天附件（私信文件/图片）传输与鉴权。
 *
 * 契约见 docs/chat/android-protocol.md：
 * - 上传 `POST /chat-api/api/files`（scope=private + file，Bearer access）；
 * - 预览 `GET /chat-api/api/files/{fileId}/preview`（位图 webp，最长边 1600）；
 * - 原文件 `GET /chat-api/api/files/{fileId}?download=1`。
 *
 * access 只有 30 分钟：所有请求前先看 [Jwt.isExpired]（120s 提前量），过期先
 * [TokenRefresher.refresh]；原文件下载遇到 401 会刷新一次再重试。
 */
object ChatFiles {

    const val MAX_UPLOAD_BYTES = 20L * 1024 * 1024
    private const val BASE = AppDomains.CHAT_API + "/api/files"

    private val http: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(120, TimeUnit.SECONDS)
            .build()
    }

    fun previewUrl(fileId: String): String = "$BASE/${Uri.encode(fileId)}/preview"

    fun originalUrl(fileId: String): String = "$BASE/${Uri.encode(fileId)}?download=1"

    /** 取当前可用 access：未过期直接返回，过期（或 120s 内将过期）先静默续期 */
    suspend fun freshToken(): String? {
        val current = TokenStore.token.value ?: return null
        if (!Jwt.isExpired(current, skewSeconds = 120)) return current
        return TokenRefresher.refresh(current)
    }

    /**
     * 上传附件并拿到服务端元数据（fileId 等）。401 时刷新 access 重试一次；
     * 其余错误由 [BlogRepository.uploadChatFile] 抛出可读的 [ChatFileException]。
     */
    suspend fun uploadFile(
        repo: BlogRepository,
        file: File,
        mimeType: String,
        fileName: String = file.name
    ): CallMessageMeta {
        val first = freshToken() ?: throw ChatFileException(message = "登录已过期，请重新登录")
        return try {
            repo.uploadChatFile(first, file, mimeType, fileName)
        } catch (e: ChatFileException) {
            if (e.statusCode != 401) throw e
            val refreshed = TokenRefresher.refresh(first)
                ?: throw ChatFileException(message = "登录已过期，请重新登录")
            repo.uploadChatFile(refreshed, file, mimeType, fileName)
        }
    }

    /**
     * 下载原文件并保存到系统「下载」目录，返回保存位置文案。
     * 全程在 IO 线程执行；流式写入，不把整份文件读进内存。
     */
    suspend fun downloadOriginal(
        context: Context,
        fileId: String,
        fileName: String,
        mimeType: String?
    ): String = withContext(Dispatchers.IO) {
        val safeName = sanitizeFileName(fileName.ifBlank { "file" })
        val mime = mimeType?.takeIf { it.isNotBlank() } ?: "application/octet-stream"
        val first = freshToken() ?: throw ChatFileException(message = "登录已过期，请重新登录")
        try {
            val saved = downloadOnce(context.applicationContext, fileId, safeName, mime, first)
            if (saved != null) return@withContext saved
            val refreshed = TokenRefresher.refresh(first)
                ?: throw ChatFileException(statusCode = 401, message = "登录已过期，请重新登录")
            val retried = downloadOnce(context.applicationContext, fileId, safeName, mime, refreshed)
                ?: throw ChatFileException(statusCode = 401, message = "登录已过期，请重新登录")
            retried
        } catch (e: ChatFileException) {
            throw e
        } catch (e: IOException) {
            val msg = e.message.orEmpty()
            throw ChatFileException(
                message = if (msg.startsWith("无法")) msg
                else "网络异常，下载失败：${msg.ifBlank { "请检查网络" }}"
            )
        }
    }

    /** @return 保存路径；401 返回 null 交由调用方刷新 token 重试一次 */
    private fun downloadOnce(
        context: Context,
        fileId: String,
        safeName: String,
        mime: String,
        token: String
    ): String? {
        val request = Request.Builder()
            .url(originalUrl(fileId))
            .header("Authorization", "Bearer $token")
            .header("User-Agent", "hanphone-blog-android/${BuildConfig.VERSION_NAME}")
            .build()
        http.newCall(request).execute().use { response ->
            if (response.code == 401) return null
            if (!response.isSuccessful) {
                val serverMessage = runCatching {
                    val text = response.body?.string().orEmpty()
                    if (text.isBlank()) null
                    else JSONObject(text).optString("message").takeIf { it.isNotBlank() }
                }.getOrNull()
                throw ChatFileException(
                    statusCode = response.code,
                    message = serverMessage ?: when (response.code) {
                        403 -> "无权下载该附件"
                        404 -> "附件不存在或已失效"
                        else -> "下载失败（HTTP ${response.code}）"
                    }
                )
            }
            val body = response.body ?: throw ChatFileException(message = "下载失败：响应为空")
            body.byteStream().use { input ->
                return saveStreamToDownloads(context, safeName, mime, input)
            }
        }
    }
}
