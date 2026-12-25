package com.hanphone.blog.data.call

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.chat.ChatSocket
import com.hanphone.blog.data.repo.BlogRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.Camera2Enumerator
import org.webrtc.CameraVideoCapturer
import org.webrtc.DataChannel
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RendererCommon
import org.webrtc.RtpReceiver
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.SurfaceTextureHelper
import org.webrtc.SurfaceViewRenderer
import org.webrtc.VideoCapturer
import org.webrtc.VideoSource
import org.webrtc.VideoTrack
import org.webrtc.audio.JavaAudioDeviceModule

/**
 * 1:1 语音/视频通话管理器（进程级单例）。
 *
 * - 信令复用 [ChatSocket] 的 Socket.IO 连接（call:* 事件由 ChatSocket 转发进来）
 * - 媒体由 WebRTC P2P 传输，NAT 失败时走服务端下发的 coturn 临时凭证
 * - 所有状态/信令变更都串行在主线程（WebRTC 回调 post 回主线程）
 */
object CallManager {

    private val _state = MutableStateFlow(CallUiState())
    val state: StateFlow<CallUiState> = _state

    private val _notice = MutableStateFlow<String?>(null)
    val notice: StateFlow<String?> = _notice

    private val handler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var appContext: Context? = null
    private var initialized = false

    // WebRTC 常驻对象（跨通话复用 factory / Egl）
    private var factory: PeerConnectionFactory? = null
    private var eglBase: EglBase? = null
    private var audioDeviceModule: JavaAudioDeviceModule? = null

    // 当前通话状态（只在主线程读写）
    private var currentStatus: CallStatus = CallStatus.IDLE
    private var callId: String? = null
    private var peer: CallPeer? = null
    private var media: CallMedia = CallMedia.AUDIO
    private var isCaller = false
    private var acceptedAt: Long? = null
    private var muted = false
    private var cameraOff = false
    private var speakerOn = false
    private var pendingCancel = false

    // 当前通话媒体
    private var peerConnection: PeerConnection? = null
    private var iceServers: List<PeerConnection.IceServer> = emptyList()
    private var audioSource: AudioSource? = null
    private var audioTrack: AudioTrack? = null
    private var videoSource: VideoSource? = null
    private var localVideoTrack: VideoTrack? = null
    private var videoCapturer: CameraVideoCapturer? = null
    private var surfaceTextureHelper: SurfaceTextureHelper? = null
    private var remoteVideoTrack: VideoTrack? = null
    private val pendingRemoteIce = mutableListOf<IceCandidate>()

    // 渲染器（由 Compose 生命周期绑定）
    private var localRenderer: SurfaceViewRenderer? = null
    private var remoteRenderer: SurfaceViewRenderer? = null

    // 系统资源
    private var ringtone: Ringtone? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var disconnectRunnable: Runnable? = null
    private var cancelFallbackRunnable: Runnable? = null

    private val fallbackIceUrls = listOf(
        "stun:stun.chat.bilibili.com:3478",
        "stun:stun.miwifi.com:3478",
        "stun:stun.l.google.com:19302"
    )

    fun init(context: Context) {
        if (initialized) return
        appContext = context.applicationContext
        initialized = true
    }

    fun consumeNotice() {
        _notice.value = null
    }

    val eglContext: EglBase.Context?
        get() = eglBase?.eglBaseContext

    private fun post(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else handler.post(block)
    }

    private fun requireContext(): Context {
        return appContext ?: throw IllegalStateException("CallManager 未初始化（缺少 Application 初始化）")
    }

    private fun notify(message: String) {
        _notice.value = message
    }

    private fun updateState(
        status: CallStatus = currentStatus,
        extra: (CallUiState.() -> CallUiState)? = null
    ) {
        currentStatus = status
        val base = CallUiState(
            status = currentStatus,
            callId = callId,
            peer = peer,
            media = media,
            isCaller = isCaller,
            startedAt = acceptedAt,
            muted = muted,
            cameraOff = cameraOff,
            speakerOn = speakerOn,
            localVideoReady = localVideoTrack != null,
            remoteVideoReady = remoteVideoTrack != null
        )
        _state.value = extra?.invoke(base) ?: base
    }

    private fun emitCall(event: String, payload: JSONObject) {
        ChatSocket.emitCall(event, payload)
    }

    // ==================== 对外入口（UI 调用，权限已由 Compose 层申请） ====================

    fun startCall(peerArg: CallPeer, mediaArg: CallMedia) {
        post {
            if (currentStatus != CallStatus.IDLE) {
                notify("当前正在通话中")
                return@post
            }
            val token = TokenStore.token.value
            if (token.isNullOrBlank()) {
                notify("请先登录")
                return@post
            }
            if (!ChatSocket.isConnected()) {
                notify("聊天服务未连接，请稍后再试")
                return@post
            }
            resetCallFields()
            peer = peerArg
            media = mediaArg
            isCaller = true
            currentStatus = CallStatus.OUTGOING
            updateState(CallStatus.OUTGOING)
            scope.launch {
                val servers = fetchIceServers(token)
                if (currentStatus != CallStatus.OUTGOING || !isCaller) return@launch
                try {
                    iceServers = servers
                    ensureLocalMedia(media)
                    setupAudio(media)
                    acquireWakeLock()
                    startCallService()
                    updateState(CallStatus.OUTGOING)
                    emitCall(
                        "call:invite",
                        JSONObject()
                            .put("toUserId", peerArg.id)
                            .put("media", mediaArg.wire)
                    )
                } catch (e: Exception) {
                    notify(e.message?.ifBlank { "无法开始通话" } ?: "无法开始通话")
                    cleanup()
                }
            }
        }
    }

    fun acceptCall() {
        post {
            if (currentStatus != CallStatus.INCOMING || callId == null) return@post
            val cid = callId
            val token = TokenStore.token.value
            if (token.isNullOrBlank()) {
                notify("请先登录")
                rejectCall()
                return@post
            }
            stopRingtone()
            currentStatus = CallStatus.CONNECTING
            updateState(CallStatus.CONNECTING)
            scope.launch {
                val servers = fetchIceServers(token)
                if (currentStatus != CallStatus.CONNECTING || callId != cid) return@launch
                try {
                    iceServers = servers
                    ensureLocalMedia(media)
                    setupAudio(media)
                    acquireWakeLock()
                    ensurePeerConnection()
                    updateState(CallStatus.CONNECTING)
                    startCallService()
                    emitCall("call:accept", JSONObject().put("callId", cid))
                } catch (e: Exception) {
                    if (callId != null) emitCall("call:reject", JSONObject().put("callId", callId))
                    notify(e.message?.ifBlank { "无法接听通话" } ?: "无法接听通话")
                    cleanup()
                }
            }
        }
    }

    fun rejectCall() {
        post {
            if (currentStatus != CallStatus.INCOMING) return@post
            val cid = callId
            if (cid != null) emitCall("call:reject", JSONObject().put("callId", cid))
            cleanup()
        }
    }

    fun cancelCall() {
        post {
            when (currentStatus) {
                CallStatus.INCOMING -> rejectCall()
                CallStatus.CONNECTING, CallStatus.ACTIVE -> hangup()
                CallStatus.OUTGOING -> {
                    val cid = callId
                    if (cid != null) {
                        emitCall("call:cancel", JSONObject().put("callId", cid))
                        cleanup()
                    } else {
                        // invite 已发出但 call:ringing 未到：等 ringing 到达后立刻取消
                        pendingCancel = true
                        cancelFallbackRunnable?.let { handler.removeCallbacks(it) }
                        val fallback = Runnable { cleanup() }
                        cancelFallbackRunnable = fallback
                        handler.postDelayed(fallback, 3000)
                    }
                }
                CallStatus.IDLE -> Unit
            }
        }
    }

    fun hangup() {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = callId
            if (cid != null) emitCall("call:hangup", JSONObject().put("callId", cid))
            cleanup()
        }
    }

    fun toggleMute() {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            muted = !muted
            audioTrack?.setEnabled(!muted)
            updateState()
        }
    }

    fun toggleCamera() {
        post {
            if (currentStatus == CallStatus.IDLE || media != CallMedia.VIDEO) return@post
            cameraOff = !cameraOff
            localVideoTrack?.setEnabled(!cameraOff)
            updateState()
        }
    }

    fun toggleSpeaker() {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            speakerOn = !speakerOn
            audioManager?.isSpeakerphoneOn = speakerOn
            updateState()
        }
    }

    fun switchCamera() {
        post {
            if (media != CallMedia.VIDEO) return@post
            val capturer = videoCapturer ?: return@post
            capturer.switchCamera(object : CameraVideoCapturer.CameraSwitchHandler {
                override fun onCameraSwitchDone(isFrontCamera: Boolean) = Unit
                override fun onCameraSwitchError(errorDescription: String?) {
                    if (!errorDescription.isNullOrBlank()) notify("切换摄像头失败")
                }
            })
        }
    }

    // ==================== 渲染器绑定（Compose AndroidView） ====================

    fun bindLocalRenderer(renderer: SurfaceViewRenderer) {
        localRenderer?.let { old -> localVideoTrack?.removeSink(old) }
        localRenderer = renderer
        localVideoTrack?.addSink(renderer)
    }

    fun unbindLocalRenderer(renderer: SurfaceViewRenderer) {
        localVideoTrack?.removeSink(renderer)
        if (localRenderer === renderer) localRenderer = null
    }

    fun bindRemoteRenderer(renderer: SurfaceViewRenderer) {
        remoteRenderer?.let { old -> remoteVideoTrack?.removeSink(old) }
        remoteRenderer = renderer
        remoteVideoTrack?.addSink(renderer)
    }

    fun unbindRemoteRenderer(renderer: SurfaceViewRenderer) {
        remoteVideoTrack?.removeSink(renderer)
        if (remoteRenderer === renderer) remoteRenderer = null
    }

    // ==================== Socket 事件入口（ChatSocket 调用） ====================

    fun onSocketDisconnected() {
        post {
            if (currentStatus != CallStatus.IDLE) {
                notify("连接已断开，通话结束")
                cleanup()
            }
        }
    }

    fun onRinging(data: JSONObject) {
        post {
            if (currentStatus != CallStatus.OUTGOING || !isCaller) return@post
            val cid = data.optString("callId")
            if (cid.isBlank()) return@post
            callId = cid
            media = CallMedia.fromWire(data.optString("media"))
            if (pendingCancel) {
                pendingCancel = false
                cancelFallbackRunnable?.let { handler.removeCallbacks(it) }
                cancelFallbackRunnable = null
                emitCall("call:cancel", JSONObject().put("callId", cid))
                cleanup()
                return@post
            }
            updateState(CallStatus.OUTGOING)
        }
    }

    fun onIncoming(data: JSONObject) {
        post {
            if (currentStatus != CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (cid.isBlank()) return@post
            val from = data.optJSONObject("fromUser") ?: return@post
            resetCallFields()
            callId = cid
            media = CallMedia.fromWire(data.optString("media"))
            isCaller = false
            peer = CallPeer(
                id = from.optLong("id"),
                nickname = from.optString("nickname").ifBlank { from.optString("username") }.ifBlank { "对方" },
                avatar = from.optString("avatar").takeIf { it.isNotBlank() }
            )
            updateState(CallStatus.INCOMING)
            startRingtone()
        }
    }

    fun onAccepted(data: JSONObject) {
        post {
            val cid = data.optString("callId")
            if (currentStatus != CallStatus.OUTGOING || !isCaller || callId != cid) return@post
            stopRingtone()
            currentStatus = CallStatus.CONNECTING
            updateState(CallStatus.CONNECTING)
            try {
                val pc = ensurePeerConnection()
                val constraints = MediaConstraints()
                pc.createOffer(object : SdpObserver {
                    override fun onCreateSuccess(desc: SessionDescription?) {
                        if (desc == null) return
                        post {
                            if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                            pc.setLocalDescription(object : SdpObserver {
                                override fun onSetSuccess() {
                                    post {
                                        if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                                        emitCall("call:offer", JSONObject().put("callId", cid).put("sdp", desc.description))
                                    }
                                }
                                override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                                override fun onCreateSuccess(d: SessionDescription?) = Unit
                                override fun onCreateFailure(error: String?) = Unit
                            }, desc)
                        }
                    }
                    override fun onSetSuccess() = Unit
                    override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                    override fun onCreateFailure(error: String?) = signalingFailed(cid, error)
                }, constraints)
            } catch (e: Exception) {
                notify(e.message?.ifBlank { "无法建立通话连接" } ?: "无法建立通话连接")
                emitCall("call:hangup", JSONObject().put("callId", cid))
                cleanup()
            }
        }
    }

    fun onOffer(data: JSONObject) {
        post {
            val cid = data.optString("callId")
            val sdp = data.optString("sdp")
            if (currentStatus != CallStatus.CONNECTING || isCaller || callId != cid || sdp.isBlank()) return@post
            try {
                val pc = ensurePeerConnection()
                pc.setRemoteDescription(object : SdpObserver {
                    override fun onSetSuccess() {
                        post {
                            if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                            flushPendingRemoteIce(pc)
                            pc.createAnswer(object : SdpObserver {
                                override fun onCreateSuccess(desc: SessionDescription?) {
                                    if (desc == null) return
                                    post {
                                        if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                                        pc.setLocalDescription(object : SdpObserver {
                                            override fun onSetSuccess() {
                                                post {
                                                    if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                                                    emitCall("call:answer", JSONObject().put("callId", cid).put("sdp", desc.description))
                                                }
                                            }
                                            override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                                            override fun onCreateSuccess(d: SessionDescription?) = Unit
                                            override fun onCreateFailure(error: String?) = Unit
                                        }, desc)
                                    }
                                }
                                override fun onSetSuccess() = Unit
                                override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                                override fun onCreateFailure(error: String?) = signalingFailed(cid, error)
                            }, MediaConstraints())
                        }
                    }
                    override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                    override fun onCreateSuccess(d: SessionDescription?) = Unit
                    override fun onCreateFailure(error: String?) = Unit
                }, SessionDescription(SessionDescription.Type.OFFER, sdp))
            } catch (e: Exception) {
                notify(e.message?.ifBlank { "无法建立通话连接" } ?: "无法建立通话连接")
                emitCall("call:hangup", JSONObject().put("callId", cid))
                cleanup()
            }
        }
    }

    fun onAnswer(data: JSONObject) {
        post {
            val cid = data.optString("callId")
            val sdp = data.optString("sdp")
            if (currentStatus != CallStatus.CONNECTING || !isCaller || callId != cid || sdp.isBlank()) return@post
            val pc = peerConnection ?: return@post
            pc.setRemoteDescription(object : SdpObserver {
                override fun onSetSuccess() {
                    post {
                        if (callId != cid || currentStatus == CallStatus.IDLE) return@post
                        flushPendingRemoteIce(pc)
                    }
                }
                override fun onSetFailure(error: String?) = signalingFailed(cid, error)
                override fun onCreateSuccess(d: SessionDescription?) = Unit
                override fun onCreateFailure(error: String?) = Unit
            }, SessionDescription(SessionDescription.Type.ANSWER, sdp))
        }
    }

    fun onIce(data: JSONObject) {
        post {
            val cid = data.optString("callId")
            if (callId != cid) return@post
            val raw = data.optJSONObject("candidate") ?: return@post
            val cand = raw.optString("candidate")
            if (cand.isBlank()) return@post
            val ice = IceCandidate(
                raw.optString("sdpMid", ""),
                raw.optInt("sdpMLineIndex", 0),
                cand
            )
            val pc = peerConnection
            if (pc?.remoteDescription == null) {
                pendingRemoteIce.add(ice)
            } else {
                pc.addIceCandidate(ice)
            }
        }
    }

    fun onRejected(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            notify("对方已拒绝通话")
            cleanup()
        }
    }

    fun onCancelled(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            if (currentStatus == CallStatus.INCOMING) notify("对方已取消通话")
            cleanup()
        }
    }

    fun onEnded(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            when (data.optString("reason")) {
                "answered_elsewhere" -> if (currentStatus == CallStatus.INCOMING) notify("已在其他设备接听")
                "missed" -> if (currentStatus == CallStatus.INCOMING) notify("未接来电")
                "disconnected" -> notify("通话已中断")
            }
            cleanup()
        }
    }

    fun onTimeout(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            notify("对方无人接听")
            cleanup()
        }
    }

    fun onUnavailable(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            notify("对方不在线，暂时无法接通")
            cleanup()
        }
    }

    fun onBusy(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            notify("对方正在通话中")
            cleanup()
        }
    }

    fun onError(data: JSONObject) {
        post {
            if (currentStatus == CallStatus.IDLE) return@post
            val cid = data.optString("callId")
            if (callId != null && cid.isNotBlank() && callId != cid) return@post
            notify(data.optString("message").ifBlank { "通话出错" })
            val id = callId
            if (id != null) emitCall("call:hangup", JSONObject().put("callId", id))
            cleanup()
        }
    }

    // ==================== 内部：WebRTC 初始化与媒体 ====================

    private fun ensureFactory(): PeerConnectionFactory {
        factory?.let { return it }
        val ctx = requireContext()
        PeerConnectionFactory.initialize(
            PeerConnectionFactory.InitializationOptions.builder(ctx)
                .setEnableInternalTracer(false)
                .createInitializationOptions()
        )
        val egl = EglBase.create()
        eglBase = egl
        val adm = JavaAudioDeviceModule.builder(ctx)
            .setUseHardwareAcousticEchoCanceler(true)
            .setUseHardwareNoiseSuppressor(true)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .createAudioDeviceModule()
        audioDeviceModule = adm
        val encoder = DefaultVideoEncoderFactory(egl.eglBaseContext, true, true)
        val decoder = DefaultVideoDecoderFactory(egl.eglBaseContext)
        val f = PeerConnectionFactory.builder()
            .setOptions(PeerConnectionFactory.Options())
            .setAudioDeviceModule(adm)
            .setVideoEncoderFactory(encoder)
            .setVideoDecoderFactory(decoder)
            .createPeerConnectionFactory()
        factory = f
        return f
    }

    private fun ensureLocalMedia(mediaType: CallMedia) {
        val f = ensureFactory()
        if (audioTrack == null) {
            val src = f.createAudioSource(MediaConstraints())
            audioSource = src
            audioTrack = f.createAudioTrack("audio0", src)
        }
        if (mediaType == CallMedia.VIDEO && localVideoTrack == null) {
            val ctx = requireContext()
            val enumerator = Camera2Enumerator(ctx)
            val names = enumerator.deviceNames
            if (names.isEmpty()) throw IllegalStateException("未找到可用的摄像头")
            val front = names.firstOrNull { enumerator.isFrontFacing(it) }
            val chosen = front ?: names.first()
            val capturer = enumerator.createCapturer(chosen, null)
                ?: throw IllegalStateException("无法打开摄像头")
            val helper = SurfaceTextureHelper.create("CallCaptureThread", eglBase!!.eglBaseContext)
            val source = f.createVideoSource(capturer.isScreencast)
            capturer.initialize(helper, ctx, source.capturerObserver)
            capturer.startCapture(1280, 720, 30)
            val track = f.createVideoTrack("video0", source)
            videoCapturer = capturer
            surfaceTextureHelper = helper
            videoSource = source
            localVideoTrack = track
            localRenderer?.let { track.addSink(it) }
        }
    }

    private fun ensurePeerConnection(): PeerConnection {
        peerConnection?.let { return it }
        val f = ensureFactory()
        val config = PeerConnection.RTCConfiguration(iceServers).apply {
            sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
            continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_CONTINUALLY
        }
        val observer = object : PeerConnection.Observer {
            override fun onSignalingChange(newState: PeerConnection.SignalingState?) = Unit
            override fun onIceConnectionChange(newState: PeerConnection.IceConnectionState?) {
                post { handleIceState(newState) }
            }
            override fun onConnectionChange(newState: PeerConnection.PeerConnectionState?) {
                post {
                    when (newState) {
                        PeerConnection.PeerConnectionState.CONNECTED -> markActive()
                        PeerConnection.PeerConnectionState.FAILED -> connectionFailed()
                        PeerConnection.PeerConnectionState.DISCONNECTED -> scheduleDisconnectCheck()
                        else -> Unit
                    }
                }
            }
            override fun onIceConnectionReceivingChange(receiving: Boolean) = Unit
            override fun onIceGatheringChange(newState: PeerConnection.IceGatheringState?) = Unit
            override fun onIceCandidate(candidate: IceCandidate?) {
                if (candidate == null) return
                val cid = callId ?: return
                val cand = JSONObject()
                    .put("candidate", candidate.sdp)
                    .put("sdpMid", candidate.sdpMid ?: "")
                    .put("sdpMLineIndex", candidate.sdpMLineIndex)
                ChatSocket.emitCall(
                    "call:ice",
                    JSONObject().put("callId", cid).put("candidate", cand)
                )
            }
            override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>?) = Unit
            override fun onAddStream(stream: MediaStream?) {
                stream?.videoTracks?.forEach { handleRemoteTrack(it) }
            }
            override fun onRemoveStream(stream: MediaStream?) = Unit
            override fun onDataChannel(channel: DataChannel?) = Unit
            override fun onRenegotiationNeeded() = Unit
            override fun onAddTrack(receiver: RtpReceiver?, streams: Array<out MediaStream>?) {
                receiver?.track()?.let { handleRemoteTrack(it) }
            }
            override fun onTrack(transceiver: RtpTransceiver?) {
                transceiver?.receiver?.track()?.let { handleRemoteTrack(it) }
            }
        }
        val pc = f.createPeerConnection(config, observer)
            ?: throw IllegalStateException("创建 PeerConnection 失败")
        peerConnection = pc
        audioTrack?.let { pc.addTrack(it) }
        localVideoTrack?.let { pc.addTrack(it) }
        return pc
    }

    private fun handleRemoteTrack(track: MediaStreamTrack) {
        if (track is VideoTrack) {
            post {
                if (remoteVideoTrack === track) return@post
                remoteVideoTrack?.let { old -> remoteRenderer?.let { old.removeSink(it) } }
                remoteVideoTrack = track
                remoteRenderer?.let { track.addSink(it) }
                updateState()
            }
        }
        // 远端音频由 WebRTC 音频设备自动播放，不需要渲染器
    }

    private fun flushPendingRemoteIce(pc: PeerConnection) {
        if (pendingRemoteIce.isEmpty()) return
        val list = pendingRemoteIce.toList()
        pendingRemoteIce.clear()
        list.forEach { pc.addIceCandidate(it) }
    }

    private fun handleIceState(state: PeerConnection.IceConnectionState?) {
        when (state) {
            PeerConnection.IceConnectionState.CONNECTED,
            PeerConnection.IceConnectionState.COMPLETED -> markActive()
            PeerConnection.IceConnectionState.FAILED -> connectionFailed()
            PeerConnection.IceConnectionState.DISCONNECTED -> scheduleDisconnectCheck()
            else -> Unit
        }
    }

    private fun markActive() {
        if (currentStatus == CallStatus.IDLE) return
        if (currentStatus != CallStatus.ACTIVE) {
            if (acceptedAt == null) acceptedAt = System.currentTimeMillis()
            currentStatus = CallStatus.ACTIVE
            updateState(CallStatus.ACTIVE)
        }
    }

    private fun scheduleDisconnectCheck() {
        if (currentStatus != CallStatus.ACTIVE && currentStatus != CallStatus.CONNECTING) return
        if (disconnectRunnable != null) return
        val runnable = Runnable {
            disconnectRunnable = null
            if (currentStatus == CallStatus.ACTIVE || currentStatus == CallStatus.CONNECTING) {
                connectionFailed("通话连接已断开")
            }
        }
        disconnectRunnable = runnable
        handler.postDelayed(runnable, 8000)
    }

    private fun connectionFailed(message: String = "通话连接失败") {
        if (currentStatus == CallStatus.IDLE) return
        val cid = callId
        if (cid != null) emitCall("call:hangup", JSONObject().put("callId", cid))
        notify(message)
        cleanup()
    }

    private fun signalingFailed(cid: String, error: String?) {
        post {
            if (callId != cid || currentStatus == CallStatus.IDLE) return@post
            notify(error?.ifBlank { "无法建立通话连接" } ?: "无法建立通话连接")
            emitCall("call:hangup", JSONObject().put("callId", cid))
            cleanup()
        }
    }

    private suspend fun fetchIceServers(token: String): List<PeerConnection.IceServer> {
        val response = runCatching {
            withIo { BlogRepository().rtcIce(token) }
        }.getOrNull()
        val servers = response?.iceServers.orEmpty().mapNotNull { dto ->
            val urls = dto.urls.orEmpty().filter { it.isNotBlank() }
            if (urls.isEmpty()) null else {
                val builder = PeerConnection.IceServer.builder(urls)
                dto.username?.takeIf { it.isNotBlank() }?.let { builder.setUsername(it) }
                dto.credential?.takeIf { it.isNotBlank() }?.let { builder.setPassword(it) }
                builder.createIceServer()
            }
        }
        return servers.ifEmpty {
            fallbackIceUrls.map { PeerConnection.IceServer.builder(it).createIceServer() }
        }
    }

    private suspend fun <T> withIo(block: suspend () -> T): T {
        return kotlinx.coroutines.withContext(Dispatchers.IO) { block() }
    }

    // ==================== 内部：音频、铃声、前台服务、清理 ====================

    @SuppressLint("MissingPermission")
    private fun setupAudio(mediaType: CallMedia) {
        val ctx = requireContext()
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        audioManager = am
        if (am != null) {
            requestAudioFocus(am)
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            speakerOn = mediaType == CallMedia.VIDEO
            am.isSpeakerphoneOn = speakerOn
        }
    }

    private fun requestAudioFocus(am: AudioManager) {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attrs)
                .setAcceptsDelayedFocusGain(false)
                .setWillPauseWhenDucked(false)
                .build()
            audioFocusRequest = req
            am.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(null, AudioManager.STREAM_VOICE_CALL, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        }
    }

    private fun abandonAudioFocus(am: AudioManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            am.abandonAudioFocus(null)
        }
    }

    @SuppressLint("WakelockTimeout")
    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = requireContext().getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "HanphoneBlog:Call").apply {
            setReferenceCounted(false)
            acquire(4 * 60 * 60 * 1000L)
        }
    }

    private fun releaseWakeLock() {
        runCatching { if (wakeLock?.isHeld == true) wakeLock?.release() }
        wakeLock = null
    }

    private fun startCallService() {
        val p = peer ?: return
        runCatching { CallService.start(requireContext(), media, p.nickname) }
    }

    private fun stopCallService() {
        appContext?.let { CallService.stop(it) }
    }

    private fun startRingtone() {
        stopRingtone()
        runCatching {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            val r = RingtoneManager.getRingtone(requireContext(), uri)
            ringtone = r
            r?.play()
        }
    }

    private fun stopRingtone() {
        runCatching { ringtone?.stop() }
        ringtone = null
    }

    private fun resetCallFields() {
        callId = null
        peer = null
        media = CallMedia.AUDIO
        isCaller = false
        acceptedAt = null
        muted = false
        cameraOff = false
        speakerOn = false
        pendingCancel = false
        pendingRemoteIce.clear()
        currentStatus = CallStatus.IDLE
    }

    private fun cleanup() {
        stopRingtone()
        stopCallService()
        disconnectRunnable?.let { handler.removeCallbacks(it) }
        disconnectRunnable = null
        cancelFallbackRunnable?.let { handler.removeCallbacks(it) }
        cancelFallbackRunnable = null

        audioManager?.let { am ->
            runCatching { abandonAudioFocus(am) }
            runCatching { am.isSpeakerphoneOn = false }
            runCatching { am.mode = AudioManager.MODE_NORMAL }
        }
        audioManager = null
        releaseWakeLock()

        localRenderer?.let { r -> runCatching { localVideoTrack?.removeSink(r) } }
        remoteRenderer?.let { r -> runCatching { remoteVideoTrack?.removeSink(r) } }
        localRenderer = null
        remoteRenderer = null
        remoteVideoTrack = null

        runCatching { peerConnection?.close() }
        runCatching { peerConnection?.dispose() }
        peerConnection = null

        runCatching { videoCapturer?.stopCapture() }
        runCatching { videoCapturer?.dispose() }
        videoCapturer = null
        runCatching { surfaceTextureHelper?.dispose() }
        surfaceTextureHelper = null
        runCatching { localVideoTrack?.dispose() }
        localVideoTrack = null
        runCatching { videoSource?.dispose() }
        videoSource = null
        runCatching { audioTrack?.dispose() }
        audioTrack = null
        runCatching { audioSource?.dispose() }
        audioSource = null

        resetCallFields()
        _state.value = CallUiState()
    }
}
