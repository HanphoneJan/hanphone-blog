package com.hanphone.blog.data.chat

/** 聊天连接状态 */
enum class ChatConnectionState { DISCONNECTED, CONNECTING, CONNECTED, ERROR }

/** 本地乐观消息状态 */
enum class ChatSendState { SENT, SENDING, FAILED }

/**
 * 公共聊天室消息（对应 server 端 PublicMessage：snake_case 字段）。
 * timestamp 为 ISO 字符串，UI 层格式化显示。
 * tempId 仅用于 AI 流式临时气泡；clientTempId 用于用户乐观消息与其服务端回执匹配。
 */
data class PublicChatMessage(
    val id: Long = 0,
    val userId: Long? = null,
    val nickname: String = "匿名",
    val avatar: String? = null,
    val content: String = "",
    val fromAi: Boolean = false,
    val timestamp: String = "",
    val tempId: String? = null,
    val clientTempId: String? = null,
    val sendState: ChatSendState = ChatSendState.SENT,
    val kind: String? = null,
    val meta: CallMessageMeta? = null
)

/**
 * 消息 meta（messages.meta jsonb）：通话记录与文件附件共用同一列。
 * - 通话（kind=call）：callId / media / status / durationSec；
 * - 附件（kind=file）：fileId / name / size / mime / image / width / height。
 *
 * 所有字段都有默认值：旧缓存里只有通话字段时仍能反序列化，通话侧 `meta?.media` 不受影响。
 */
data class CallMessageMeta(
    val callId: String? = null,
    val media: String? = null,
    val status: String? = null,
    val durationSec: Int = 0,
    val fileId: String? = null,
    val name: String? = null,
    val size: Long = 0L,
    val mime: String? = null,
    val image: Boolean = false,
    val width: Int? = null,
    val height: Int? = null
)

/** 私信消息（与管理员/个人的对话） */
data class PrivateChatMessage(
    val id: Long = 0,
    val senderId: Long = 0,
    val receiverId: Long = 0,
    val content: String = "",
    val timestamp: String = "",
    val isRead: Boolean = false,
    val toAi: Boolean = false,
    val fromAi: Boolean = false,
    val kind: String? = null,
    val meta: CallMessageMeta? = null,
    val clientTempId: String? = null,
    val sendState: ChatSendState = ChatSendState.SENT
) {
    val isCallRecord: Boolean get() = kind == "call"
    val isFileRecord: Boolean get() = kind == "file"
}

/** 聊天附件上传响应（POST /chat-api/api/files） */
data class ChatFileUploadResponse(
    val success: Boolean = false,
    val file: CallMessageMeta? = null,
    val message: String? = null
)

/** 聊天附件接口/下载失败（message 可直接展示给用户） */
class ChatFileException(
    val statusCode: Int? = null,
    message: String
) : Exception(message)

/** 1:1 通话 ICE 服务器（GET /chat-api/api/rtc/ice） */
data class IceServerDto(
    val urls: List<String>? = null,
    val username: String? = null,
    val credential: String? = null
)

data class CallIceConfigResponse(
    val success: Boolean? = null,
    val iceServers: List<IceServerDto>? = null,
    val ttl: Int = 3600
)

/** GET /chat-api/api/messages/admin 返回结构 */
data class ChatMessagesResponse(
    val success: Boolean = false,
    val messages: List<PrivateChatMessage> = emptyList()
)

/** 聊天用户（管理员收件箱用） */
data class ChatUser(
    val id: Long = 0,
    val username: String = "",
    val nickname: String = "",
    val avatar: String? = null,
    val isOnline: Boolean = false,
    val lastSeenAt: Long? = null // 最后活跃时间（epoch ms），离线时展示「最后在线」
)

/** GET /chat-api/api/users/all 返回结构（管理员） */
data class ChatUsersResponse(
    val success: Boolean = false,
    val users: List<ChatUser> = emptyList()
)

/** GET /chat-api/api/users/unread 返回结构（管理员收件箱未读数） */
data class ChatUnreadResponse(
    val success: Boolean = false,
    val unread: List<ChatUnreadItem> = emptyList()
)

/** 单个用户未读数 */
data class ChatUnreadItem(
    val userId: Long = 0,
    val count: Int = 0
)

/** FCM 设备令牌上报请求体（hanphone-chat /chat-api/api/devices） */
data class DeviceTokenBody(
    val token: String,
    val platform: String = "android"
)

/** 设备令牌上报响应 */
data class DeviceAck(
    val success: Boolean = false
)

/** GET /chat-api/api/user/admin 返回结构（普通用户私信页展示博主昵称/头像） */
data class ChatAdminResponse(
    val success: Boolean = false,
    val user: ChatUser? = null
)