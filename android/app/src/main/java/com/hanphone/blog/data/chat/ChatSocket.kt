package com.hanphone.blog.data.chat

import com.hanphone.blog.AppDomains

import io.socket.client.IO
import io.socket.client.Socket
import com.hanphone.blog.data.auth.TokenRefresher
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.call.CallManager
import com.hanphone.blog.data.cache.ContentStore
import com.hanphone.blog.util.Jwt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong

/**
 * 原生聊天 Socket 服务（socket.io-client）。
 * - 连接 https://hanphone.cn + path /chat-api/socket.io
 * - 使用博客 JWT 通过 authenticate 事件认证
 * - 对接公共聊天室：publicMessage / requestPublicHistory / AI 流式 / 在线人数
 *
 * 单例常驻，切换页面不断连；线程安全（StateFlow）。
 */
object ChatSocket {

    private var socket: Socket? = null

    private val _state = MutableStateFlow(ChatConnectionState.DISCONNECTED)
    val state: StateFlow<ChatConnectionState> = _state

    /** 服务端认证是否完成：transport CONNECTED 早于 authenticate 成功，发消息/附件必须等这个为 true */
    private val _authenticated = MutableStateFlow(false)
    val authenticated: StateFlow<Boolean> = _authenticated

    private val _messages = MutableStateFlow<List<PublicChatMessage>>(emptyList())
    val messages: StateFlow<List<PublicChatMessage>> = _messages

    private val _onlineCount = MutableStateFlow(0)
    val onlineCount: StateFlow<Int> = _onlineCount

    /**
     * 公共聊天室未读数：按账号在本地记录最后阅读到的消息 id，
     * 统计之后到达的他人消息（含 AI）。公共房间服务端无已读接口。
     */
    private val _publicUnread = MutableStateFlow(0)
    val publicUnread: StateFlow<Int> = _publicUnread
    private val publicUnreadScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val publicReadMutex = Mutex()
    private var publicReadId: Long? = null
    private var publicReadUserId: Long = 0L
    private var publicReadLoaded = false
    @Volatile
    private var publicRoomViewing = false

    /** 最近的提示/错误（弹窗 toast 用） */
    private val _notice = MutableStateFlow<String?>(null)
    val notice: StateFlow<String?> = _notice

    /** 私信消息（与管理员对话，实时接收追加） */
    private val _privateMessages = MutableStateFlow<List<PrivateChatMessage>>(emptyList())
    val privateMessages: StateFlow<List<PrivateChatMessage>> = _privateMessages

    /** 最新一条私信（管理员会话联动用） */
    private val _lastPrivate = MutableStateFlow<PrivateChatMessage?>(null)
    val lastPrivate: StateFlow<PrivateChatMessage?> = _lastPrivate

    /** 私信本地乐观消息（按会话 key 分组：admin / u{userId}），不进磁盘缓存、不计未读 */
    private val _pendingPrivate = MutableStateFlow<Map<String, List<PrivateChatMessage>>>(emptyMap())
    val pendingPrivate: StateFlow<Map<String, List<PrivateChatMessage>>> = _pendingPrivate
    private val pendingTimeouts = ConcurrentHashMap<String, Job>()

    /** 在线用户列表（管理员收件箱用，userListUpdated 事件） */
    private val _userList = MutableStateFlow<List<ChatUser>>(emptyList())
    val userList: StateFlow<List<ChatUser>> = _userList

    /**
     * 私信会话历史内存缓存（单例常驻）：消息页 Tab 切换/收件箱进出不再重建即丢，
     * 进入会话先吃内存缓存秒显；REST 历史按 30s 节流刷新，避免重复拉取。
     * key：普通用户与管理员 "admin"、管理员与某用户 "u{userId}"（与 ContentStore 一致）。
     */
    private val privateHistoryCache = ConcurrentHashMap<String, List<PrivateChatMessage>>()
    private val privateFetchedAt = ConcurrentHashMap<String, Long>()
    private const val PRIVATE_REFRESH_MS = 30_000L

    /**
     * 私信缓存修订号：conversationRead 已读回执更新缓存时自增一次。
     * UI 收集后在 remember 依赖里带上，收到"对方已读"回执后能即时刷新已读标记。
     */
    private val _privateCacheRevision = MutableStateFlow(0L)
    val privateCacheRevision: StateFlow<Long> = _privateCacheRevision

    /** 管理员是否在线（adminOnlineStatus 实时广播；null 表示未知，用 profile.isOnline 兜底） */
    private val _adminOnline = MutableStateFlow<Boolean?>(null)
    val adminOnline: StateFlow<Boolean?> = _adminOnline

    /** 管理员收件箱未读数（userId → 未读条数），REST /users/unread + socket 实时增量维护 */
    private val _adminUnread = MutableStateFlow<Map<Long, Int>>(emptyMap())
    val adminUnread: StateFlow<Map<Long, Int>> = _adminUnread
    private val unreadFetchedAt = AtomicLong(0L)
    private const val UNREAD_REFRESH_MS = 60_000L

    /** 当前正在查看的会话对方 ID（null = 不在会话；决定新消息计入未读还是即时标记已读） */
    @Volatile
    var activeConversationUserId: Long? = null

    /** 进入会话时取内存缓存（无则 null，由页面兜底读磁盘缓存） */
    fun restorePrivateHistory(key: String): List<PrivateChatMessage>? = privateHistoryCache[key]

    /** REST/磁盘结果写入内存缓存（空列表也要写，避免服务端清空后残留旧缓存）；fromRemote=true 才记录拉取时间 */
    fun cachePrivateHistory(key: String, messages: List<PrivateChatMessage>, fromRemote: Boolean = false) {
        privateHistoryCache[key] = messages
        if (fromRemote) privateFetchedAt[key] = System.currentTimeMillis()
    }

    /** 是否需要重新拉 REST 历史：无缓存 / 超过节流窗口 / 被 markPrivateDirty 强制 */
    fun needsPrivateRefresh(key: String): Boolean {
        val last = privateFetchedAt[key] ?: return true
        return System.currentTimeMillis() - last > PRIVATE_REFRESH_MS
    }

    /** 发送私信后标记该会话需要服务端确认（乐观消息由一次 REST 刷新替换） */
    fun markPrivateDirty(key: String) {
        privateFetchedAt.remove(key)
    }

    /** 管理员收件箱：REST /users/all 全量列表（与 socket 在线态分离），60s 节流 */
    private val _adminUsers = MutableStateFlow<List<ChatUser>>(emptyList())
    val adminUsers: StateFlow<List<ChatUser>> = _adminUsers
    private val usersFetchedAt = AtomicLong(0L)
    private const val USERS_REFRESH_MS = 60_000L

    /** 合并 REST 全量用户进 adminUsers（保留当前在线标记）；fromRemote=true 记录节流时间 */
    fun cacheAdminUsers(users: List<ChatUser>, fromRemote: Boolean = false) {
        if (users.isEmpty()) return
        if (fromRemote) usersFetchedAt.set(System.currentTimeMillis())
        val onlines = _userList.value.associateBy { it.id }
        _adminUsers.value = users.map { u -> onlines[u.id]?.let { u.copy(isOnline = true) } ?: u }
    }

    fun needsUsersRefresh(): Boolean {
        val now = System.currentTimeMillis()
        return _adminUsers.value.isEmpty() || now - usersFetchedAt.get() > USERS_REFRESH_MS
    }

    /** 管理员收件箱未读数：REST 结果合并进 adminUnread；fromRemote=true 记录节流时间 */
    fun cacheAdminUnread(list: List<ChatUnreadItem>, fromRemote: Boolean = false) {
        if (fromRemote) unreadFetchedAt.set(System.currentTimeMillis())
        // REST 以 DB 为权威（未读消息 is_read=false 已在库），直接替换；保留 0 也清除旧计数
        val merged = LinkedHashMap<Long, Int>()
        list.forEach { item -> if (item.count > 0) merged[item.userId] = item.count }
        _adminUnread.value = merged
    }

    fun needsUnreadRefresh(): Boolean {
        val now = System.currentTimeMillis()
        return _adminUnread.value.isEmpty() || now - unreadFetchedAt.get() > UNREAD_REFRESH_MS
    }

    // AI 流式临时状态
    private var aiTempId: String? = null
    private val aiBuilder = StringBuilder()

    /** 是否为主动断开（登出）。断线重连期间不算错误 */
    @Volatile
    private var manuallyClosed = false

    /** 消息页是否处于可见状态（可见时不发系统通知）。由 ChatScreen 挂载/卸载时设置 */
    @Volatile
    var chatUiVisible: Boolean = false
        set(value) {
            field = value
            schedulePublicUnreadSync()
        }

    /** App 是否处于前台。由 MainActivity onResume/onPause 维护 */
    @Volatile
    var appInForeground: Boolean = true
        set(value) {
            field = value
            schedulePublicUnreadSync()
        }

    // 心跳：服务端 60s 无 'heartbeat' 事件会强制断开（与 Web 端一致，25s 一次）
    private val heartbeatScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var heartbeatJob: Job? = null

    // ===== 本地缓存（消息页首进秒显，连接后台刷新）=====
    private var lastPublicPersistAt = 0L

    /** 冷启动恢复：socket 尚未产出数据时，先用本地缓存秒显（已有更新则不覆盖） */
    fun restoreMessages(list: List<PublicChatMessage>) {
        if (!list.isNullOrEmpty() && _messages.value.isEmpty()) {
            _messages.value = list.map { it.copy(sendState = ChatSendState.SENT) }
            schedulePublicUnreadSync()
        }
    }

    /** 进入/离开公共聊天室时由页面调用：进入即视为已读，离开后新消息重新累计未读 */
    fun setPublicRoomViewing(viewing: Boolean) {
        publicRoomViewing = viewing
        schedulePublicUnreadSync()
    }

    /** 公共房间是否正被用户实际查看（用于决定新消息算已读还是未读） */
    private fun isPublicRoomActive(): Boolean =
        publicRoomViewing && appInForeground && chatUiVisible

    private fun maxPublicMessageId(): Long =
        _messages.value.maxOfOrNull {
            if (it.id > 0 && it.tempId == null && it.sendState == ChatSendState.SENT) it.id else 0L
        } ?: 0L

    private fun schedulePublicUnreadSync(initMarkerIfEmpty: Boolean = false) {
        val userId = TokenStore.userId.value ?: return
        publicUnreadScope.launch {
            publicReadMutex.withLock {
                if (TokenStore.userId.value != userId) return@withLock
                if (!publicReadLoaded || publicReadUserId != userId) {
                    publicReadId = ContentStore.readPublicReadId(userId)
                    publicReadUserId = userId
                    publicReadLoaded = true
                }
                syncPublicUnreadLocked(userId, initMarkerIfEmpty)
            }
        }
    }

    private suspend fun syncPublicUnreadLocked(userId: Long, initMarkerIfEmpty: Boolean) {
        val messages = _messages.value.filter {
            it.id > 0 && it.tempId == null && it.sendState == ChatSendState.SENT
        }
        val maxId = messages.maxOfOrNull { it.id } ?: 0L
        val active = isPublicRoomActive()
        if (active) {
            if (maxId > 0 && (publicReadId == null || maxId > publicReadId!!)) {
                publicReadId = maxId
                ContentStore.writePublicReadId(userId, maxId)
            } else if (publicReadId == null && initMarkerIfEmpty) {
                publicReadId = 0L
                ContentStore.writePublicReadId(userId, 0L)
            }
            _publicUnread.value = 0
            return
        }
        val marker = publicReadId
        if (marker == null) {
            // 首次使用/升级：把当前历史当作已读起点，避免第一次打开就出现满屏未读
            if (messages.isNotEmpty() || initMarkerIfEmpty) {
                publicReadId = maxId
                ContentStore.writePublicReadId(userId, maxId)
            }
            _publicUnread.value = 0
            return
        }
        val myId = TokenStore.userId.value
        val unread = messages.count { it.id > marker && (myId == null || it.userId != myId) }
        _publicUnread.value = unread
    }

    /** 持久化公共聊天室（节流 5s；force 用于断线/退出时立即落盘） */
    private fun persistPublic(force: Boolean = false) {
        val now = System.currentTimeMillis()
        if (!force && now - lastPublicPersistAt < 5_000) return
        lastPublicPersistAt = now
        heartbeatScope.launch {
            ContentStore.writePublicChat(_messages.value.filter {
                it.tempId == null && it.sendState == ChatSendState.SENT && it.id > 0
            })
        }
    }

    private fun startHeartbeat(s: Socket) {
        heartbeatJob?.cancel()
        heartbeatJob = heartbeatScope.launch {
            while (isActive) {
                runCatching { s.emit("heartbeat") }
                delay(25_000)
            }
        }
    }

    private fun stopHeartbeat() {
        heartbeatJob?.cancel()
        heartbeatJob = null
    }

    fun connect(token: String) {
        val existing = socket
        if (existing != null) {
            // 实例已存在：幂等补连（已连接时调用无害），不重复注册事件
            manuallyClosed = false
            existing.connect()
            return
        }
        manuallyClosed = false
        _authenticated.value = false
        _state.value = ChatConnectionState.CONNECTING
        _notice.value = null

        val options = IO.Options().apply {
            path = "/chat-api/socket.io"
            reconnection = true
            reconnectionDelay = 1000
            reconnectionDelayMax = 5000
            timeout = 20000
        }
        val s = IO.socket(AppDomains.SITE, options)
        socket = s

        s.on(Socket.EVENT_CONNECT) {
            _authenticated.value = false
            _state.value = ChatConnectionState.CONNECTED
            // 每次（重）连都取当前 token；access 只有 30 分钟，过期时先静默续期再认证，
            // 否则服务端会回「认证失败，无效的令牌」，用户看到的就是「令牌过期」。
            val current = TokenStore.token.value ?: token
            if (Jwt.isExpired(current, skewSeconds = 120)) {
                heartbeatScope.launch {
                    val fresh = TokenRefresher.refresh(current) ?: current
                    s.emit("authenticate", fresh)
                    s.emit("requestPublicHistory", JSONObject().put("limit", 100))
                    startHeartbeat(s)
                }
            } else {
                s.emit("authenticate", current)
                s.emit("requestPublicHistory", JSONObject().put("limit", 100))
                startHeartbeat(s)
            }
        }
        s.on(Socket.EVENT_DISCONNECT) {
            // 非手动断开时 socket.io 会自动重连，此间视为"重连中"而非失败
            _authenticated.value = false
            stopHeartbeat()
            persistPublic(force = true) // 断线前把最新消息落盘
            CallManager.onSocketDisconnected()
            _state.value = if (manuallyClosed) ChatConnectionState.DISCONNECTED else ChatConnectionState.CONNECTING
        }
        s.on("reconnect_attempt") {
            _authenticated.value = false
            _state.value = ChatConnectionState.CONNECTING
        }
        s.on(Socket.EVENT_CONNECT_ERROR) {
            // UI 已有重连提示条/状态展示，这里不再弹 toast
            _authenticated.value = false
            _state.value = ChatConnectionState.ERROR
        }
        s.on("notification") { args ->
            args.firstOrNull()?.let {
                val text = it.toString()
                // 「认证成功」是每次连接都发的例行状态，弹 toast 只产生干扰——不进 notice 通道；
                // 其余为错误/操作类notification，仍会 toast 提示
                if (text.startsWith("认证成功")) {
                    _authenticated.value = true
                } else {
                    _notice.value = text
                }
            }
        }
        s.on("publicHistory") { args ->
            val arr = args.firstOrNull() as? JSONArray ?: return@on
            val server = (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.let(::parse) }
            val existing = _messages.value
            val merged = LinkedHashMap<Long, PublicChatMessage>()
            server.forEach { merged[it.id] = it }
            // 保留请求期间实时到达的新消息（服务端历史可能尚未包含）与本地 pending / AI 临时气泡
            existing.forEach { item ->
                if (item.id > 0 && item.sendState == ChatSendState.SENT) {
                    if (!merged.containsKey(item.id)) merged[item.id] = item
                }
            }
            val localOnly = existing.filter { it.id <= 0 }
            _messages.value = merged.values.sortedBy { it.id } + localOnly
            persistPublic()
            schedulePublicUnreadSync(initMarkerIfEmpty = _messages.value.isEmpty())
        }
        s.on("publicMessageBroadcast") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val msg = parse(obj)
            if (_messages.value.none { it.id == msg.id }) {
                _messages.value = _messages.value + msg
                persistPublic()
                schedulePublicUnreadSync()
            }
        }
        s.on("publicMessageAck") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val clientTempId = obj.optString("clientTempId")
            val msgObj = obj.optJSONObject("message") ?: return@on
            val msg = parse(msgObj)
            applyPublicAck(clientTempId, msg)
        }
        s.on("sendFailed") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val clientTempId = obj.optString("clientTempId")
            if (clientTempId.isBlank()) return@on
            if (obj.optString("scope") == "public") markPublicFailed(clientTempId)
            else markPrivateFailed(clientTempId)
        }
        s.on("publicOnlineCount") { args ->
            (args.firstOrNull() as? JSONObject)?.optInt("count")?.let { _onlineCount.value = it }
        }
        s.on("messageDeleted") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val id = obj.optLong("messageId")
            _messages.value = _messages.value.filterNot { it.id == id }
            persistPublic(force = true)
            schedulePublicUnreadSync()
        }
        // AI 流式
        s.on("publicAiStreamStart") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val tempId = obj.optString("tempId", "temp_${System.currentTimeMillis()}")
            aiTempId = tempId
            aiBuilder.setLength(0)
            _messages.value = _messages.value + PublicChatMessage(
                id = -tempId.hashCode().toLong(),
                nickname = obj.optString("nickname", "寒枫"),
                avatar = if (obj.isNull("avatar")) null else obj.optString("avatar"),
                content = "",
                fromAi = true,
                timestamp = "",
                tempId = tempId
            )
        }
        s.on("publicAiStreamChunk") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val tempId = obj.optString("tempId")
            if (aiTempId != tempId) return@on
            aiBuilder.append(obj.optString("content"))
            val content = aiBuilder.toString()
            _messages.value = _messages.value.map {
                if (it.tempId == tempId) it.copy(content = content) else it
            }
        }
        s.on("publicAiStreamEnd") { _ ->
            // 终态由 publicMessageBroadcast 广播（含完整消息），移除临时气泡
            removeAiTemp()
        }
        s.on("publicAiStreamError") { _ ->
            val tempId = aiTempId
            if (tempId != null) {
                _messages.value = _messages.value.map {
                    if (it.tempId == tempId) it.copy(content = it.content.ifBlank { "（AI 回复生成失败）" }) else it
                }
            }
            aiTempId = null
        }
        // ===== 私信（与管理员）=====
        s.on("message") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val m = parsePrivate(obj)
            val myId = TokenStore.userId.value
            val peerId = if (m.senderId == myId) m.receiverId else m.senderId
            if (m.id > 0) applyLivePrivate(m, peerId)
            // 已读回执/未读数：非自己发出的消息
            val isMine = m.senderId != 0L && m.senderId == myId
            if (!isMine && m.id != 0L) {
                if (activeConversationUserId == peerId) {
                    // 正在查看该会话 → 立即标记已读（对方收到回执），不累计未读
                    runCatching { s.emit("markConversationRead", peerId) }
                    _adminUnread.value = _adminUnread.value - peerId
                } else {
                    val cur = _adminUnread.value[peerId] ?: 0
                    _adminUnread.value = _adminUnread.value + (peerId to (cur + 1))
                }
            }
            // App 原生能力：不在消息页（或 App 退到后台）时收到私信 → 系统通知（自己的回显/AI 消息不通知）
            if ((!chatUiVisible || !appInForeground) && !isMine && !m.fromAi && m.content.isNotBlank()) {
                ChatNotifier.notifyPrivate("收到新私信", m.content)
            }
        }
        s.on("messageAck") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val clientTempId = obj.optString("clientTempId")
            val msgObj = obj.optJSONObject("message") ?: return@on
            val m = parsePrivate(msgObj)
            val myId = TokenStore.userId.value
            val peerId = if (m.senderId == myId) m.receiverId else m.senderId
            val convKey = privateConvKey(peerId)
            clearPendingPrivate(convKey, clientTempId)
            val confirmed = if (clientTempId.isNotBlank()) {
                m.copy(clientTempId = clientTempId, sendState = ChatSendState.SENT)
            } else m
            if (confirmed.id > 0) applyLivePrivate(confirmed, peerId)
        }
        // 已读回执：对方读了你发出的消息 → 把自己发出的旧消息标记已读
        s.on("conversationRead") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            val peerUserId = obj.optLong("peerUserId")
            val readUpTo = obj.optLong("readUpToMessageId")
            if (peerUserId <= 0) return@on
            markOwnSentRead(peerUserId, readUpTo = readUpTo)
        }
        s.on("aiStreamEnd") { _ -> /* 私信 AI 流式结束：由 message 事件补全，无需处理 */ }
        // ===== 1:1 语音/视频通话信令 =====
        s.on("call:ringing") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onRinging(it) } }
        s.on("call:incoming") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onIncoming(it) } }
        s.on("call:accepted") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onAccepted(it) } }
        s.on("call:offer") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onOffer(it) } }
        s.on("call:answer") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onAnswer(it) } }
        s.on("call:ice") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onIce(it) } }
        s.on("call:rejected") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onRejected(it) } }
        s.on("call:cancelled") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onCancelled(it) } }
        s.on("call:ended") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onEnded(it) } }
        s.on("call:timeout") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onTimeout(it) } }
        s.on("call:unavailable") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onUnavailable(it) } }
        s.on("call:busy") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onBusy(it) } }
        s.on("call:error") { args -> (args.firstOrNull() as? JSONObject)?.let { CallManager.onError(it) } }
        s.on("adminOnlineStatus") { args ->
            val obj = args.firstOrNull() as? JSONObject ?: return@on
            _adminOnline.value = obj.optBoolean("isOnline", false)
        }
        // ===== 管理员：在线用户列表 =====
        s.on("userListUpdated") { args ->
            val arr = args.firstOrNull() as? JSONArray ?: return@on
            val online = (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.let(::parseChatUser) }
            _userList.value = online
            // 同步在线标记到全量列表（在线的置 true，离线保留原值）
            val onlineIds = online.map { it.id }.toSet()
            _adminUsers.value = _adminUsers.value.map { if (it.id in onlineIds) it.copy(isOnline = true) else it }
            heartbeatScope.launch { ContentStore.writeChatUsers(_adminUsers.value) }
        }
        s.connect()
    }

    /** 设置页「数据管理」：清空聊天相关的内存态（联动删除磁盘缓存） */
    fun clearLocalData() {
        _authenticated.value = false
        _messages.value = emptyList()
        _privateMessages.value = emptyList()
        _lastPrivate.value = null
        _pendingPrivate.value = emptyMap()
        pendingTimeouts.values.forEach { it.cancel() }
        pendingTimeouts.clear()
        _userList.value = emptyList()
        _adminUsers.value = emptyList()
        _adminUnread.value = emptyMap()
        _adminOnline.value = null
        _onlineCount.value = 0
        _publicUnread.value = 0
        publicRoomViewing = false
        publicReadLoaded = false
        publicReadId = null
        publicReadUserId = 0L
        _notice.value = null
        privateHistoryCache.clear()
        privateFetchedAt.clear()
        usersFetchedAt.set(0L)
        unreadFetchedAt.set(0L)
        _privateCacheRevision.value++
        activeConversationUserId = null
    }

    // ===== 乐观消息与回执 =====
    private fun newClientTempId(): String = "m_${System.currentTimeMillis()}_${UUID.randomUUID()}"
    private fun nowIso(): String = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSSXXX", Locale.US).format(Date())
    private fun filePlaceholder(meta: CallMessageMeta): String =
        if (meta.image) "[图片]" else "[文件] ${meta.name?.takeIf { it.isNotBlank() } ?: "文件"}"

    private fun privateConvKey(peerId: Long): String {
        val myId = TokenStore.userId.value
        return if (myId != 1000L && peerId == 1000L) "admin" else "u$peerId"
    }

    private fun addPendingPrivate(convKey: String, message: PrivateChatMessage) {
        val current = _pendingPrivate.value[convKey].orEmpty()
        _pendingPrivate.value = _pendingPrivate.value + (convKey to (current + message))
    }

    private fun updatePendingPrivate(convKey: String, clientTempId: String, transform: (PrivateChatMessage) -> PrivateChatMessage): Boolean {
        val current = _pendingPrivate.value[convKey] ?: return false
        var changed = false
        val updated = current.map {
            if (it.clientTempId == clientTempId) {
                changed = true
                transform(it)
            } else it
        }
        if (changed) _pendingPrivate.value = _pendingPrivate.value + (convKey to updated)
        return changed
    }

    private fun clearPendingPrivate(convKey: String, clientTempId: String) {
        if (clientTempId.isNotBlank()) pendingTimeouts.remove(clientTempId)?.cancel()
        val current = _pendingPrivate.value[convKey] ?: return
        val updated = current.filterNot { it.clientTempId == clientTempId }
        _pendingPrivate.value = if (updated.isEmpty()) _pendingPrivate.value - convKey else _pendingPrivate.value + (convKey to updated)
    }

    private fun markPrivateFailed(clientTempId: String) {
        if (clientTempId.isBlank()) return
        val entry = _pendingPrivate.value.entries.firstOrNull { e -> e.value.any { it.clientTempId == clientTempId } } ?: return
        updatePendingPrivate(entry.key, clientTempId) {
            if (it.sendState == ChatSendState.SENDING) it.copy(sendState = ChatSendState.FAILED) else it
        }
    }

    private fun scheduleSendTimeout(clientTempId: String) {
        pendingTimeouts.remove(clientTempId)?.cancel()
        pendingTimeouts[clientTempId] = heartbeatScope.launch {
            delay(10_000)
            pendingTimeouts.remove(clientTempId)
            markPublicFailed(clientTempId)
            markPrivateFailed(clientTempId)
        }
    }

    private fun markPublicFailed(clientTempId: String) {
        if (clientTempId.isBlank()) return
        _messages.value = _messages.value.map {
            if (it.clientTempId == clientTempId && it.sendState == ChatSendState.SENDING) {
                it.copy(sendState = ChatSendState.FAILED)
            } else it
        }
    }

    private fun applyPublicAck(clientTempId: String, message: PublicChatMessage) {
        if (clientTempId.isNotBlank()) pendingTimeouts.remove(clientTempId)?.cancel()
        val confirmed = message.copy(
            clientTempId = clientTempId.ifBlank { message.clientTempId },
            sendState = ChatSendState.SENT
        )
        val list = _messages.value
        val existingIdx = if (confirmed.id > 0) list.indexOfFirst { it.id == confirmed.id } else -1
        val pendingIdx = if (clientTempId.isNotBlank()) list.indexOfFirst {
            it.clientTempId == clientTempId && it.sendState != ChatSendState.SENT
        } else -1
        _messages.value = when {
            pendingIdx >= 0 && existingIdx >= 0 -> list.mapIndexedNotNull { index, item ->
                when {
                    index == pendingIdx -> null
                    index == existingIdx -> confirmed
                    else -> item
                }
            }
            pendingIdx >= 0 -> list.mapIndexed { index, item -> if (index == pendingIdx) confirmed else item }
            existingIdx >= 0 -> list
            else -> list + confirmed
        }
        persistPublic()
        schedulePublicUnreadSync()
    }

    private fun applyLivePrivate(message: PrivateChatMessage, peerId: Long) {
        val active = activeConversationUserId
        if (active != null && active == peerId) _lastPrivate.value = message
        if (TokenStore.userType.value != "1" && _privateMessages.value.none { it.id == message.id }) {
            _privateMessages.value = _privateMessages.value + message
        }
        val convKey = privateConvKey(peerId)
        val cached = privateHistoryCache[convKey]
        if (cached != null && cached.none { it.id == message.id }) {
            privateHistoryCache[convKey] = cached + message
            _privateCacheRevision.value++
        }
    }

    fun send(content: String): Boolean {
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED) return false
        val myId = TokenStore.userId.value ?: return false
        val text = content.trim()
        if (text.isEmpty()) return false
        val clientTempId = newClientTempId()
        val pending = PublicChatMessage(
            id = -clientTempId.hashCode().toLong(),
            userId = myId,
            nickname = TokenStore.nickname.value?.takeIf { it.isNotBlank() } ?: "我",
            avatar = TokenStore.avatar.value,
            content = text,
            fromAi = false,
            timestamp = nowIso(),
            clientTempId = clientTempId,
            sendState = ChatSendState.SENDING
        )
        _messages.value = _messages.value + pending
        scheduleSendTimeout(clientTempId)
        s.emit("publicMessage", text, clientTempId)
        return true
    }

    fun retryPublic(clientTempId: String): Boolean {
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED) return false
        val target = _messages.value.firstOrNull {
            it.clientTempId == clientTempId && it.sendState == ChatSendState.FAILED
        } ?: return false
        _messages.value = _messages.value.map {
            if (it.clientTempId == clientTempId) it.copy(sendState = ChatSendState.SENDING) else it
        }
        scheduleSendTimeout(clientTempId)
        val fileId = target.meta?.fileId
        if (!fileId.isNullOrBlank()) s.emit("publicMessage", "", clientTempId, fileId)
        else s.emit("publicMessage", target.content, clientTempId)
        return true
    }

    /** 发送私信给管理员；返回是否已入队（乐观消息已显示） */
    fun sendPrivate(content: String): Boolean {
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED) return false
        val myId = TokenStore.userId.value ?: return false
        val text = content.trim()
        if (text.isEmpty()) return false
        val peer = 1000L
        val clientTempId = newClientTempId()
        val pending = PrivateChatMessage(
            id = 0,
            senderId = myId,
            receiverId = peer,
            content = text,
            timestamp = nowIso(),
            kind = "text",
            clientTempId = clientTempId,
            sendState = ChatSendState.SENDING
        )
        addPendingPrivate(privateConvKey(peer), pending)
        scheduleSendTimeout(clientTempId)
        s.emit("userMessage", text, clientTempId)
        return true
    }

    /**
     * 普通用户发送文件私信：附件先经 REST 上传拿到 fileId/meta，
     * 再发 `userMessage(content="", clientTempId, toAi=false, fileId)`。
     */
    fun sendPrivateFile(meta: CallMessageMeta): Boolean {
        val fileId = meta.fileId?.takeIf { it.isNotBlank() } ?: return false
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED || !_authenticated.value) return false
        val myId = TokenStore.userId.value ?: return false
        val peer = 1000L
        val clientTempId = newClientTempId()
        val pending = PrivateChatMessage(
            id = 0,
            senderId = myId,
            receiverId = peer,
            content = filePlaceholder(meta),
            timestamp = nowIso(),
            kind = "file",
            meta = meta,
            clientTempId = clientTempId,
            sendState = ChatSendState.SENDING
        )
        return runCatching {
            addPendingPrivate(privateConvKey(peer), pending)
            scheduleSendTimeout(clientTempId)
            s.emit("userMessage", "", clientTempId, false, fileId)
            true
        }.getOrElse {
            clearPendingPrivate(privateConvKey(peer), clientTempId)
            false
        }
    }

    fun isConnected(): Boolean = _state.value == ChatConnectionState.CONNECTED

    /**
     * 等待 socket 认证连接就绪（文件选择器等外部 Activity 返回时 socket 可能还在重连）。
     * 超时返回 false，不抛异常。
     */
    suspend fun awaitConnected(timeoutMs: Long = 10_000): Boolean {
        if (_state.value == ChatConnectionState.CONNECTED && _authenticated.value) return true
        if (socket == null) return false
        return withTimeoutOrNull(timeoutMs) {
            authenticated.first { it && _state.value == ChatConnectionState.CONNECTED }
        } != null
    }

    /** 发送 1:1 通话信令（call:* 事件，复用当前 Socket.IO 连接） */
    fun emitCall(event: String, payload: JSONObject) {
        val s = socket ?: return
        if (_state.value != ChatConnectionState.CONNECTED) return
        runCatching { s.emit(event, payload) }
    }

    /** 管理员发送文本私信（乐观消息立即显示） */
    fun sendAdminMessage(userId: Long, content: String): Boolean {
        if (userId <= 0) return false
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED) return false
        val myId = TokenStore.userId.value ?: return false
        val text = content.trim()
        if (text.isEmpty()) return false
        val clientTempId = newClientTempId()
        val pending = PrivateChatMessage(
            id = 0,
            senderId = myId,
            receiverId = userId,
            content = text,
            timestamp = nowIso(),
            isRead = userId == myId,
            kind = "text",
            clientTempId = clientTempId,
            sendState = ChatSendState.SENDING
        )
        addPendingPrivate(privateConvKey(userId), pending)
        scheduleSendTimeout(clientTempId)
        s.emit("adminMessage", userId, text, clientTempId)
        return true
    }

    /** 管理员发送文件私信：`adminMessage(userId, "", clientTempId, fileId)`。 */
    fun sendAdminFile(userId: Long, meta: CallMessageMeta): Boolean {
        val fileId = meta.fileId?.takeIf { it.isNotBlank() } ?: return false
        if (userId <= 0) return false
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED || !_authenticated.value) return false
        val myId = TokenStore.userId.value ?: return false
        val clientTempId = newClientTempId()
        val pending = PrivateChatMessage(
            id = 0,
            senderId = myId,
            receiverId = userId,
            content = filePlaceholder(meta),
            timestamp = nowIso(),
            isRead = userId == myId,
            kind = "file",
            meta = meta,
            clientTempId = clientTempId,
            sendState = ChatSendState.SENDING
        )
        val convKey = privateConvKey(userId)
        return runCatching {
            addPendingPrivate(convKey, pending)
            scheduleSendTimeout(clientTempId)
            s.emit("adminMessage", userId, "", clientTempId, fileId)
            true
        }.getOrElse {
            clearPendingPrivate(convKey, clientTempId)
            false
        }
    }

    /** 重试失败的私信/附件：复用同一个 clientTempId，服务端幂等去重 */
    fun retryPrivate(clientTempId: String): Boolean {
        if (clientTempId.isBlank()) return false
        val s = socket ?: return false
        if (_state.value != ChatConnectionState.CONNECTED) return false
        val entry = _pendingPrivate.value.entries.firstOrNull { e ->
            e.value.any { it.clientTempId == clientTempId && it.sendState == ChatSendState.FAILED }
        } ?: return false
        val convKey = entry.key
        val msg = entry.value.first { it.clientTempId == clientTempId }.copy(sendState = ChatSendState.SENDING)
        _pendingPrivate.value = _pendingPrivate.value + (convKey to entry.value.map {
            if (it.clientTempId == clientTempId) msg else it
        })
        scheduleSendTimeout(clientTempId)
        val fileId = msg.meta?.fileId
        val isAdminSender = TokenStore.userType.value == "1"
        if (isAdminSender) {
            if (!fileId.isNullOrBlank()) s.emit("adminMessage", msg.receiverId, "", clientTempId, fileId)
            else s.emit("adminMessage", msg.receiverId, msg.content, clientTempId)
        } else {
            if (!fileId.isNullOrBlank()) s.emit("userMessage", "", clientTempId, false, fileId)
            else s.emit("userMessage", msg.content, clientTempId)
        }
        return true
    }

    /**
     * 进入会话标记已读：通知服务端把「对方发给本人」的消息置已读并回执给对方；
     * 本地同步清零该会话未读、并把本人已发出的历史置已读（断线时由 REST 历史 isRead 兜底）。
     */
    fun markConversationRead(peerUserId: Long) {
        if (peerUserId <= 0) return
        val s = socket
        if (s != null && _state.value == ChatConnectionState.CONNECTED) {
            runCatching { s.emit("markConversationRead", peerUserId) }
        }
        _adminUnread.value = _adminUnread.value - peerUserId
        markOwnSentRead(peerUserId, readUpTo = Long.MAX_VALUE)
    }

    /**
     * 把发给 peerUserId 且 id <= readUpTo 的本人消息标记已读。
     * 更新私信缓存 + admin 会话 StateFlow；bump 修订号让会话页即时刷新。
     */
    private fun markOwnSentRead(peerUserId: Long, readUpTo: Long) {
        if (readUpTo <= 0) return
        val myId = TokenStore.userId.value ?: return
        // 普通用户的 1000 是博主会话（admin 缓存桶）；管理员的 1000 是「与自己的会话」（u1000）
        val key = if (myId != 1000L && peerUserId == 1000L) "admin" else "u$peerUserId"
        val cache = privateHistoryCache[key] ?: return
        var changed = false
        val updated = cache.map {
            if (!it.isRead && it.senderId == myId && it.receiverId == peerUserId && it.id in 1..readUpTo) {
                changed = true
                it.copy(isRead = true)
            } else it
        }
        if (changed) {
            privateHistoryCache[key] = updated
            _privateCacheRevision.value++
            if (key == "admin") {
                _privateMessages.value = updated
                _lastPrivate.value = updated.lastOrNull() ?: _lastPrivate.value
            }
        }
    }

    /** 手动重连：复用现有 socket（保留已注册事件与历史消息），不销毁实例 */
    fun reconnect(token: String?) {
        manuallyClosed = false
        val s = socket
        if (s == null) {
            if (token != null) connect(token)
            return
        }
        if (_state.value != ChatConnectionState.CONNECTED) {
            _state.value = ChatConnectionState.CONNECTING
            s.connect()
        }
    }

    fun disconnect() {
        manuallyClosed = true
        stopHeartbeat()
        socket?.disconnect()
        socket = null
        aiTempId = null
        aiBuilder.setLength(0)
        _messages.value = emptyList()
        _privateMessages.value = emptyList()
        _lastPrivate.value = null
        _pendingPrivate.value = emptyMap()
        pendingTimeouts.values.forEach { it.cancel() }
        pendingTimeouts.clear()
        _userList.value = emptyList()
        _adminUsers.value = emptyList()
        _adminUnread.value = emptyMap()
        _adminOnline.value = null
        _onlineCount.value = 0
        _publicUnread.value = 0
        publicRoomViewing = false
        publicReadLoaded = false
        publicReadId = null
        publicReadUserId = 0L
        CallManager.onSocketDisconnected()
        _state.value = ChatConnectionState.DISCONNECTED
        privateHistoryCache.clear()
        privateFetchedAt.clear()
        usersFetchedAt.set(0L)
        unreadFetchedAt.set(0L)
        activeConversationUserId = null
    }

    private fun removeAiTemp() {
        val tempId = aiTempId ?: return
        _messages.value = _messages.value.filterNot { it.tempId == tempId }
        aiTempId = null
    }

    private fun parse(obj: JSONObject) = PublicChatMessage(
        id = obj.optLong("id"),
        userId = if (obj.isNull("user_id")) null else obj.optLong("user_id"),
        nickname = obj.optString("nickname", "匿名"),
        avatar = if (obj.isNull("avatar")) null else obj.optString("avatar"),
        content = obj.optString("content"),
        fromAi = obj.optBoolean("from_ai", false),
        timestamp = obj.optString("timestamp", ""),
        sendState = ChatSendState.SENT
    )

    private fun parsePrivate(obj: JSONObject): PrivateChatMessage {
        val metaObj = obj.optJSONObject("meta")
        return PrivateChatMessage(
            id = obj.optLong("id"),
            senderId = obj.optLong("senderId"),
            receiverId = obj.optLong("receiverId"),
            content = obj.optString("content"),
            timestamp = obj.optString("timestamp", ""),
            isRead = obj.optBoolean("isRead", false),
            toAi = obj.optBoolean("toAi", false),
            fromAi = obj.optBoolean("fromAi", false),
            kind = obj.optString("kind", "text").ifBlank { "text" },
            sendState = ChatSendState.SENT,
            meta = metaObj?.let { m ->
                CallMessageMeta(
                    callId = m.optString("callId").takeIf { it.isNotBlank() },
                    media = m.optString("media").takeIf { it.isNotBlank() },
                    status = m.optString("status").takeIf { it.isNotBlank() },
                    durationSec = m.optInt("durationSec", 0),
                    fileId = m.optNullableString("fileId"),
                    name = m.optNullableString("name"),
                    size = m.optLong("size", 0L),
                    mime = m.optNullableString("mime"),
                    image = m.optBoolean("image", false),
                    width = m.optPositiveIntOrNull("width"),
                    height = m.optPositiveIntOrNull("height")
                )
            }
        )
    }

    private fun JSONObject.optNullableString(key: String): String? =
        if (!has(key) || isNull(key)) null else optString(key).takeIf { it.isNotBlank() }

    private fun JSONObject.optPositiveIntOrNull(key: String): Int? =
        if (!has(key) || isNull(key)) null else optInt(key, 0).takeIf { it > 0 }

    private fun parseChatUser(obj: JSONObject) = ChatUser(
        id = obj.optLong("id"),
        username = obj.optString("username"),
        nickname = obj.optString("nickname", obj.optString("username")),
        avatar = if (obj.isNull("avatar")) null else obj.optString("avatar"),
        isOnline = obj.optBoolean("isOnline", false),
        lastSeenAt = if (obj.has("lastSeenAt") && !obj.isNull("lastSeenAt")) obj.optLong("lastSeenAt") else null
    )
}