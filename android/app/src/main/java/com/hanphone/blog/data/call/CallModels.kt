package com.hanphone.blog.data.call

/** 通话媒体类型 */
enum class CallMedia(val wire: String) {
    AUDIO("audio"),
    VIDEO("video");

    companion object {
        fun fromWire(value: String?): CallMedia = if (value == "video") VIDEO else AUDIO
    }
}

/** 通话对端 */
data class CallPeer(
    val id: Long,
    val nickname: String,
    val avatar: String? = null
)

enum class CallStatus { IDLE, OUTGOING, INCOMING, CONNECTING, ACTIVE }

/** 通话 UI 状态（StateFlow 驱动全局来电/通话覆盖层） */
data class CallUiState(
    val status: CallStatus = CallStatus.IDLE,
    val callId: String? = null,
    val peer: CallPeer? = null,
    val media: CallMedia = CallMedia.AUDIO,
    val isCaller: Boolean = false,
    val startedAt: Long? = null,
    val muted: Boolean = false,
    val cameraOff: Boolean = false,
    val speakerOn: Boolean = false,
    val localVideoReady: Boolean = false,
    val remoteVideoReady: Boolean = false
)
