package com.hanphone.blog

import com.hanphone.blog.data.chat.CallMessageMeta
import com.hanphone.blog.data.chat.ChatFileUploadResponse
import com.hanphone.blog.data.chat.PrivateChatMessage
import com.squareup.moshi.Moshi
import com.squareup.moshi.kotlin.reflect.KotlinJsonAdapterFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 私信附件 meta（messages.meta jsonb 与 ContentStore 磁盘缓存）的 Moshi 解析回归：
 * - kind=file 的 fileId/name/size/mime/image/width/height 保留并可回读缓存；
 * - kind=call 的旧结构 / 旧缓存（只有 call 字段）仍能解析，meta.media 不受影响。
 */
class ChatFileMetaJsonTest {

    private val moshi = Moshi.Builder()
        .add(KotlinJsonAdapterFactory())
        .build()
    private val messageAdapter = moshi.adapter(PrivateChatMessage::class.java)
    private val metaAdapter = moshi.adapter(CallMessageMeta::class.java)
    private val uploadAdapter = moshi.adapter(ChatFileUploadResponse::class.java)

    @Test
    fun fileMessageMetaParsesAndSurvivesCacheRoundTrip() {
        val json = """
            {"id":99,"senderId":1,"receiverId":1000,"content":"[图片]",
             "timestamp":"2026-12-26T10:00:00.000+08:00","isRead":false,"toAi":false,
             "fromAi":false,"kind":"file",
             "meta":{"fileId":"abc-123","name":"桌面 截图.jpg","size":1234567,
                     "mime":"image/jpeg","image":true,"width":1600,"height":1200}}
        """.trimIndent()
        val parsed = messageAdapter.fromJson(json)
        assertNotNull(parsed)
        assertEquals("file", parsed?.kind)
        assertTrue(parsed?.isFileRecord == true)
        val meta = parsed?.meta
        assertNotNull(meta)
        assertEquals("abc-123", meta?.fileId)
        assertEquals("桌面 截图.jpg", meta?.name)
        assertEquals(1234567L, meta?.size)
        assertEquals("image/jpeg", meta?.mime)
        assertEquals(true, meta?.image)
        assertEquals(1600, meta?.width)
        assertEquals(1200, meta?.height)

        // ContentStore 写盘再读回（Moshi 序列化/反序列化）不丢字段
        val cached = messageAdapter.toJson(parsed)
        val reparsed = messageAdapter.fromJson(cached)
        assertEquals("abc-123", reparsed?.meta?.fileId)
        assertEquals("桌面 截图.jpg", reparsed?.meta?.name)
        assertEquals(1234567L, reparsed?.meta?.size)
        assertEquals("image/jpeg", reparsed?.meta?.mime)
        assertEquals(true, reparsed?.meta?.image)
        assertEquals(1600, reparsed?.meta?.width)
        assertEquals(1200, reparsed?.meta?.height)
        assertEquals(parsed?.meta, reparsed?.meta)
    }

    @Test
    fun nonImageFileWithoutWidthHeightParses() {
        val meta = metaAdapter.fromJson(
            """{"fileId":"f-2","name":"report.pdf","size":2048,"mime":"application/pdf","image":false}"""
        )
        assertNotNull(meta)
        assertEquals("f-2", meta?.fileId)
        assertEquals("report.pdf", meta?.name)
        assertEquals(2048L, meta?.size)
        assertFalse(meta?.image ?: true)
        assertNull(meta?.width)
        assertNull(meta?.height)
        assertNull(meta?.callId)
    }

    @Test
    fun callRecordOldCacheStillParsesWithMedia() {
        // 旧版本写入磁盘缓存的 call 消息：没有 file 字段
        val oldCacheJson = """
            {"id":12,"senderId":1,"receiverId":1000,"content":"[视频通话] 已结束 00:30",
             "timestamp":"2026-11-01T10:00:00.000+08:00","isRead":true,"toAi":false,
             "fromAi":false,"kind":"call",
             "meta":{"callId":"c-1","media":"video","status":"completed","durationSec":30}}
        """.trimIndent()
        val parsed = messageAdapter.fromJson(oldCacheJson)
        assertNotNull(parsed)
        assertEquals("call", parsed?.kind)
        assertEquals("video", parsed?.meta?.media)
        assertEquals("c-1", parsed?.meta?.callId)
        assertEquals(30, parsed?.meta?.durationSec)
        assertNull(parsed?.meta?.fileId)
        assertFalse(parsed?.meta?.image ?: true)
        // 重新写盘后再读回，call 字段保持
        val reparsed = messageAdapter.fromJson(messageAdapter.toJson(parsed))
        assertEquals("video", reparsed?.meta?.media)
        assertEquals("c-1", reparsed?.meta?.callId)
        assertEquals(30, reparsed?.meta?.durationSec)
    }

    @Test
    fun uploadResponseParsesFileAndErrorMessage() {
        val ok = uploadAdapter.fromJson(
            """{"success":true,"file":{"fileId":"f-3","name":"a.png","size":4096,"mime":"image/png","image":true,"width":640,"height":480}}"""
        )
        assertTrue(ok?.success == true)
        assertEquals("f-3", ok?.file?.fileId)
        assertEquals(640, ok?.file?.width)
        assertEquals(480, ok?.file?.height)

        val fail = uploadAdapter.fromJson("""{"success":false,"message":"文件不能超过 20MB"}""")
        assertFalse(fail?.success ?: true)
        assertEquals("文件不能超过 20MB", fail?.message)
        assertNull(fail?.file)
    }
}
