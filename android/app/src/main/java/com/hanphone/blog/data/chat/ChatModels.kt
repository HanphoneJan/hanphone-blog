package com.hanphone.blog.data.chat

/** 聊天连接状态 */
enum class ChatConnectionState { DISCONNECTED, CONNECTING, CONNECTED, ERROR }

/**
 * 公共聊天室消息（对应 server 端 PublicMessage：snake_case 字段）。
 * timestamp 为 ISO 字符串，UI 层格式化显示。
 */
data class PublicChatMessage(
    val id: Long = 0,
    val userId: Long? = null,
    val nickname: String = "匿名",
    val avatar: String? = null,
    val content: String = "",
    val fromAi: Boolean = false,
    val timestamp: String = "",
    val tempId: String? = null
)

/** 通话记录消息附加信息（messages.meta jsonb） */
data class CallMessageMeta(
    val callId: String? = null,
    val media: String? = null,
    val status: String? = null,
    val durationSec: Int = 0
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
    val meta: CallMessageMeta? = null
) {
    val isCallRecord: Boolean get() = kind == "call"
}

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