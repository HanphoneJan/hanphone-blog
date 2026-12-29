package com.hanphone.blog.data.api

import com.hanphone.blog.AppDomains

import com.hanphone.blog.data.chat.ChatFileUploadResponse
import okhttp3.MultipartBody
import okhttp3.RequestBody
import retrofit2.http.Header
import retrofit2.http.Multipart
import retrofit2.http.POST
import retrofit2.http.Part

/**
 * 聊天附件上传（chat-server，`/chat-api/api/files`）。
 *
 * 独立于 [BlogApi] 的 OkHttpClient：20MB 上传需要较长的 write/read 超时，
 * 且不经过博客接口的 401 刷新拦截器（chat-api 的 401 由附件流程自行刷新重试）。
 * 鉴权用 `Authorization: Bearer <access>`，由调用方解包/续期后传入。
 */
interface ChatFileApi {

    @Multipart
    @POST(AppDomains.CHAT_API + "/api/files")
    suspend fun uploadChatFile(
        @Header("Authorization") auth: String,
        @Part("scope") scope: RequestBody,
        @Part file: MultipartBody.Part
    ): ChatFileUploadResponse
}
