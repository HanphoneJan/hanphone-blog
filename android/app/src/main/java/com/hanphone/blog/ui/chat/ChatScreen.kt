package com.hanphone.blog.ui.chat

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.view.inputmethod.InputMethodManager
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Call
import androidx.compose.material.icons.outlined.People
import androidx.compose.material.icons.outlined.Send
import androidx.compose.material.icons.outlined.Videocam
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.hanphone.blog.data.auth.TokenRefresher
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.cache.ContentStore
import com.hanphone.blog.data.chat.ChatConnectionState
import com.hanphone.blog.data.chat.ChatFiles
import com.hanphone.blog.data.chat.ChatFileException
import com.hanphone.blog.data.chat.ChatSendState
import com.hanphone.blog.data.chat.ChatSocket
import com.hanphone.blog.data.chat.ChatUser
import com.hanphone.blog.data.chat.PrivateChatMessage
import com.hanphone.blog.data.call.CallMedia
import com.hanphone.blog.data.call.CallPeer
import com.hanphone.blog.ui.call.rememberCallLauncher
import com.hanphone.blog.data.chat.PublicChatMessage
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.util.Jwt
import com.hanphone.blog.ui.components.Avatar
import com.hanphone.blog.ui.components.RowListSkeleton
import com.hanphone.blog.ui.components.imeLiftAboveKeyboard
import com.hanphone.blog.util.MediaPicker
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.hanphone.blog.ui.components.rememberToast
import com.hanphone.blog.ui.theme.AppButtonShape

/**
 * 消息页（Hub）：统一会话列表（公共聊天室排第一项 + 私信）。
 * 点击会话进入独立导航页面（与微信/QQ 一致，聊天页不显示应用底部 Tab）。
 */
@Composable
fun ChatScreen(
    onLogin: () -> Unit,
    onOpenPublic: () -> Unit,
    onOpenAdmin: () -> Unit,
    onOpenUser: (ChatUser) -> Unit
) {
    val toast = rememberToast()
    val token by TokenStore.token.collectAsState()
    val userType by TokenStore.userType.collectAsState()
    val repo = remember { BlogRepository() }
    var adminProfile by remember { mutableStateOf<ChatUser?>(null) }

    // 连接/断连（token 变化即切换；单例已连接则忽略重复 connect）
    LaunchedEffect(token) {
        var t = token
        // access 只有 30 分钟：进入消息页时先续期，避免 socket/REST 带着过期令牌
        if (t != null && Jwt.isExpired(t, skewSeconds = 120)) {
            t = TokenRefresher.refresh(t) ?: t
        }
        if (t != null) ChatSocket.connect(t) else ChatSocket.disconnect()
    }

    // 普通用户：拉取博主资料用于列表头像/在线状态
    LaunchedEffect(token, userType) {
        val t = token
        if (t != null && userType == "0") {
            runCatching { repo.chatAdmin(t) }.getOrNull()
                ?.takeIf { it.success }
                ?.user
                ?.let { adminProfile = it }
        } else {
            adminProfile = null
        }
    }

    // socket 提示（服务端 notification 事件）；drop(1) 避免每次进入消息页重弹上次的通知
    LaunchedEffect(Unit) {
        ChatSocket.notice.drop(1).collect { n ->
            if (n != null) toast(n)
        }
    }

    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        Text(
            "消息",
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold
        )
        HairlineDivider()
        Box(Modifier.fillMaxWidth().weight(1f)) {
            if (token == null) {
                Column(
                    Modifier.fillMaxSize(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text("登录后可查看消息", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(shape = AppButtonShape, onClick = onLogin, modifier = Modifier.padding(top = 16.dp)) { Text("去登录") }
                }
            } else {
                ConversationList(
                    adminProfile = adminProfile,
                    onOpenPublic = onOpenPublic,
                    onOpenAdmin = onOpenAdmin,
                    onOpenUser = onOpenUser
                )
            }
        }
    }
}

/** 独立会话页：公共聊天室（外层导航无底部 Tab） */
@Composable
fun ChatPublicScreen(onLogin: () -> Unit, onBack: () -> Unit) {
    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        PublicRoomContent(onLogin = onLogin, onBack = onBack)
    }
}

/** 独立会话页：私信会话；targetUserId=null 表示普通用户与博主(1000)的会话 */
@Composable
fun ChatUserScreen(
    targetUserId: Long?,
    peerName: String? = null,
    peerAvatar: String? = null,
    onLogin: () -> Unit,
    onBack: () -> Unit
) {
    val adminUsers by ChatSocket.adminUsers.collectAsState()
    val userList by ChatSocket.userList.collectAsState()
    val cached = remember(targetUserId, adminUsers, userList) {
        val id = targetUserId ?: return@remember null
        adminUsers.firstOrNull { it.id == id } ?: userList.firstOrNull { it.id == id }
    }
    val resolvedName = if (targetUserId == null) {
        "寒枫（博主）"
    } else {
        peerName?.takeIf { it.isNotBlank() }
            ?: cached?.let { it.nickname.ifBlank { it.username } }
            ?: "用户$targetUserId"
    }
    val resolvedAvatar = peerAvatar?.takeIf { it.isNotBlank() } ?: cached?.avatar
    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        AdminThreadContent(
            onLogin = onLogin,
            peerName = resolvedName,
            targetUserId = targetUserId,
            peerAvatar = resolvedAvatar,
            onBack = onBack
        )
    }
}

/** 公共聊天室 */
@Composable
private fun PublicRoomContent(onLogin: () -> Unit, onBack: (() -> Unit)? = null) {
    val context = LocalContext.current
    val view = LocalView.current
    val token by TokenStore.token.collectAsState()
    val myUserId by TokenStore.userId.collectAsState()
    val myAvatar by TokenStore.avatar.collectAsState()
    val state by ChatSocket.state.collectAsState()
    val onlineCount by ChatSocket.onlineCount.collectAsState()
    val messages by ChatSocket.messages.collectAsState()
    var input by remember { mutableStateOf("") }
    val listState = rememberLazyListState()
    var didInitialScroll by remember { mutableStateOf(false) }

    // 进入公共聊天室即视为已读；离开后新消息重新计入未读角标
    DisposableEffect(Unit) {
        ChatSocket.setPublicRoomViewing(true)
        onDispose { ChatSocket.setPublicRoomViewing(false) }
    }

    // 冷启动秒显：连接建立前先展示本地缓存历史（socket 数据到达后自然覆盖，不重复）
    LaunchedEffect(Unit) {
        if (ChatSocket.messages.value.isEmpty()) {
            val cached = ContentStore.readPublicChat()
            if (!cached.isNullOrEmpty()) ChatSocket.restoreMessages(cached)
        }
    }

    fun send() {
        if (input.isBlank()) return
        if (ChatSocket.send(input)) {
            input = ""
            hideKeyboard(context, view)
        }
    }

    Column(Modifier.fillMaxSize().imeLiftAboveKeyboard()) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (onBack != null) {
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Outlined.ArrowBack, "返回")
                }
            }
            Box(
                Modifier.size(34.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primaryContainer),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    Icons.Outlined.People,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onPrimaryContainer,
                    modifier = Modifier.size(20.dp)
                )
            }
            Text(
                "公共聊天室",
                modifier = Modifier.padding(start = 8.dp),
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.SemiBold
            )
            Spacer(Modifier.weight(1f))
            Text(
                "在线 $onlineCount 人",
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.outline
            )
        }
        when {
            token == null -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("登录后可进入聊天室", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(shape = AppButtonShape, onClick = onLogin, modifier = Modifier.padding(top = 16.dp)) { Text("去登录") }
                }
            }

            else -> {
                Box(Modifier.fillMaxWidth().weight(1f)) {
                    if (messages.isEmpty()) {
                        Box(Modifier.fillMaxSize())
                    } else {
                        val items = remember(messages, myUserId) {
                            buildChatItems(messages.map { msg ->
                                ChatMsgLike(
                                    key = msg.clientTempId ?: msg.tempId ?: "id_${msg.id}",
                                    content = msg.content,
                                    senderId = msg.userId ?: 0,
                                    fromAi = msg.fromAi,
                                    nickname = msg.nickname,
                                    avatar = msg.avatar,
                                    timestamp = msg.timestamp,
                                    mine = msg.userId != null && msg.userId == myUserId,
                                    showRead = false,
                                    forceGroupStart = msg.tempId != null && msg.fromAi, // 仅流式 AI 气泡自成一组
                                    clientTempId = msg.clientTempId,
                                    sendState = msg.sendState
                                )
                            })
                        }
                        LaunchedEffect(items.size) {
                            if (items.isNotEmpty()) {
                                val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: -1
                                val nearBottom = lastVisible >= items.size - 3
                                val lastMine = (items.lastOrNull() as? ChatItem.Msg)?.mine == true
                                if (!didInitialScroll || nearBottom || lastMine) {
                                    listState.scrollToItem(items.size - 1)
                                    didInitialScroll = true
                                }
                            }
                        }
                        LazyColumn(
                            state = listState,
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp)
                        ) {
                            items(items, key = { it.key }) { item ->
                                when (item) {
                                    is ChatItem.DateDivider, is ChatItem.TimeDivider -> ChatDivider(item)
                                    is ChatItem.Msg -> MessageBubble(
                                        content = item.content,
                                        mine = item.mine,
                                        fromAi = item.fromAi,
                                        nickname = item.nickname,
                                        avatar = item.avatar,
                                        timestamp = item.timestamp,
                                        myAvatar = myAvatar,
                                        groupStart = item.groupStart,
                                        groupEnd = item.groupEnd,
                                        sendState = item.sendState,
                                        onRetry = if (item.sendState == ChatSendState.FAILED && item.clientTempId != null) {
                                            { ChatSocket.retryPublic(item.clientTempId) }
                                        } else null,
                                        modifier = Modifier.padding(top = 1.dp, bottom = if (item.groupEnd) 12.dp else 3.dp)
                                    )
                                }
                            }
                        }
                    }
                }
                ChatInput(value = input, onChange = { input = it }, hint = "说点什么…（@寒枫 召唤 AI）", onSend = { send() })
            }
        }
    }
}

/** 私信会话：普通用户=与管理员单聊；管理员=与指定用户 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AdminThreadContent(
    onLogin: () -> Unit,
    peerName: String,
    targetUserId: Long?,
    peerAvatar: String? = null,
    onBack: (() -> Unit)? = null
) {
    val context = LocalContext.current
    val view = LocalView.current
    val callLauncher = rememberCallLauncher()
    val token by TokenStore.token.collectAsState()
    val myUserId by TokenStore.userId.collectAsState()
    val myAvatar by TokenStore.avatar.collectAsState()
    val state by ChatSocket.state.collectAsState()
    val socketPrivates by ChatSocket.privateMessages.collectAsState()
    val pendingByConv by ChatSocket.pendingPrivate.collectAsState()
    val lastPrivate by ChatSocket.lastPrivate.collectAsState()
    val cacheRevision by ChatSocket.privateCacheRevision.collectAsState()
    val repo = remember { BlogRepository() }

    // 本地缓存 key：普通用户与管理员=admin；管理员与某用户=u{userId}
    val convKey = remember(targetUserId) { if (targetUserId != null) "u$targetUserId" else "admin" }

    // 普通用户：拉取博主（管理员）头像——私信历史不带对方资料，否则标题与气泡无头像
    var resolvedPeerAvatar by remember(convKey) { mutableStateOf(peerAvatar) }
    LaunchedEffect(token, targetUserId, convKey) {
        val t = token
        if (t == null || targetUserId != null) return@LaunchedEffect
        runCatching { repo.chatAdmin(t) }.getOrNull()?.let { resp ->
            if (resp.success) {
                resp.user?.avatar?.takeIf { it.isNotBlank() }?.let { resolvedPeerAvatar = it }
            }
        }
    }

    var history by remember(convKey) {
        mutableStateOf<List<PrivateChatMessage>>(ChatSocket.restorePrivateHistory(convKey) ?: emptyList())
    }
    var historyError by remember(convKey) { mutableStateOf<String?>(null) }
    // 历史请求序号：忽略过期响应，避免快速切会话/连续发送时旧响应覆盖新历史
    var historyFetchSeq by remember(convKey) { mutableIntStateOf(0) }
    // 发送后防抖触发一次 REST 确认刷新
    var refreshTick by remember(convKey) { mutableIntStateOf(0) }
    var input by remember { mutableStateOf("") }
    val listState = rememberLazyListState()
    val toast = rememberToast()
    val scope = rememberCoroutineScope()
    var uploading by remember { mutableStateOf(false) }

    // 私信附件：应用内底部面板 → 相册（MediaStore 网格）/ 拍摄（FileProvider）/ 文件（MediaStore 列表）
    // 选中后压缩/复制到缓存 → 校验大小 → Bearer 上传 → 等认证完成再 fileId 发 socket
    var showAttachSheet by remember { mutableStateOf(false) }
    var galleryOpen by remember { mutableStateOf(false) }
    var filePickerOpen by remember { mutableStateOf(false) }
    var fileAccessRevision by remember { mutableIntStateOf(0) }
    var cameraUri by remember { mutableStateOf<Uri?>(null) }
    var cameraName by remember { mutableStateOf<String?>(null) }

    fun startUpload(uri: Uri, displayName: String? = null) {
        if (uploading) return
        uploading = true
        scope.launch {
            var picked: MediaPicker.PickedMedia? = null
            try {
                val media = try {
                    MediaPicker.prepare(context, uri, displayName)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    toast("无法读取文件：${e.message ?: "请稍后重试"}")
                    return@launch
                }
                picked = media
                val file = media.file
                val size = withContext(Dispatchers.IO) { file.length() }
                if (!file.isFile || size <= 0L) {
                    toast("不能发送空文件")
                    return@launch
                }
                if (size > ChatFiles.MAX_UPLOAD_BYTES) {
                    toast("文件不能超过 20MB")
                    return@launch
                }
                val meta = ChatFiles.uploadFile(repo, file, media.mimeType, media.name)
                meta.fileId?.takeIf { it.isNotBlank() }
                    ?: throw ChatFileException(message = "上传响应缺少文件 ID")
                // 刚从选择器返回时 socket 可能还在后台重连，等认证完成再发消息
                if (!ChatSocket.awaitConnected()) {
                    toast("连接已断开，文件未发送，请稍后重试")
                    return@launch
                }
                val sent = if (targetUserId != null) {
                    ChatSocket.sendAdminFile(targetUserId, meta)
                } else {
                    ChatSocket.sendPrivateFile(meta)
                }
                if (!sent) {
                    toast("连接已断开，文件未发送，请稍后重试")
                    return@launch
                }
                hideKeyboard(context, view)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast(e.message?.takeIf { it.isNotBlank() } ?: "发送失败，请稍后重试")
            } finally {
                uploading = false
                MediaPicker.cleanup(picked?.file)
            }
        }
    }

    val photoFallbackPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) startUpload(uri)
    }
    val fileFallbackPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) startUpload(uri)
    }
    val allFilesAccessLauncher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        fileAccessRevision++
    }
    val galleryPermission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.READ_MEDIA_IMAGES
    } else {
        Manifest.permission.READ_EXTERNAL_STORAGE
    }
    val galleryPermissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            galleryOpen = true
        } else {
            toast("未授予相册权限，已打开系统相册")
            photoFallbackPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        }
    }
    val cameraLauncher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val uri = cameraUri
        val name = cameraName
        cameraUri = null
        cameraName = null
        if (ok && uri != null) startUpload(uri, name)
    }
    fun launchCamera() {
        try {
            val dir = File(context.cacheDir, "chat_camera").apply { mkdirs() }
            val file = File(dir, "照片_${System.currentTimeMillis()}.jpg")
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
            cameraUri = uri
            cameraName = file.name
            cameraLauncher.launch(uri)
        } catch (e: Exception) {
            toast("无法打开相机：${e.message ?: "请稍后重试"}")
        }
    }
    val cameraPermissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) launchCamera() else toast("未授予相机权限")
    }

    // 冷启动秒显：单例内存缓存 → 磁盘缓存（写入内存缓存但不污染 REST 节流时间）
    LaunchedEffect(convKey) {
        if (history.isEmpty()) {
            val cached = ContentStore.readPrivateChat(convKey)
            if (!cached.isNullOrEmpty()) {
                history = cached
                historyError = null
                ChatSocket.cachePrivateHistory(convKey, cached)
            }
        }
    }

    // 进入会话即视为已读：socket 标记已读 + 记录当前会话，离开时复位；
    // state 变化（重连成功）会再次标记，避免冷启动 socket 未就绪时漏标记
    LaunchedEffect(convKey, token, state) {
        ChatSocket.activeConversationUserId = targetUserId ?: 1000L
        if (token != null && state == ChatConnectionState.CONNECTED) {
            ChatSocket.markConversationRead(targetUserId ?: 1000L)
        }
    }
    DisposableEffect(convKey) {
        onDispose {
            if (ChatSocket.activeConversationUserId == (targetUserId ?: 1000L)) {
                ChatSocket.activeConversationUserId = null
            }
        }
    }

    // 历史加载（连接就绪后按 30s 节流拉取；重建/切 Tab 不再重复拉）
    LaunchedEffect(token, state, refreshTick, targetUserId) {
        val t = token
        if (t != null && state == ChatConnectionState.CONNECTED && ChatSocket.needsPrivateRefresh(convKey)) {
            val seq = ++historyFetchSeq
            try {
                val resp = if (targetUserId != null) repo.chatMessagesWithUser(t, targetUserId) else repo.adminMessages(t)
                if (seq != historyFetchSeq) return@LaunchedEffect
                if (resp.success) {
                    // 历史响应与请求期间实时到达的当前会话消息合并，避免覆盖丢消息
                    val merged = resp.messages.filter { it.id > 0 }.toMutableList()
                    if (targetUserId != null) {
                        val myId = myUserId ?: 0L
                        val lp = ChatSocket.lastPrivate.value
                        val maxId = merged.maxOfOrNull { it.id } ?: 0L
                        if (lp != null && lp.id > maxId &&
                            ((lp.senderId == myId && lp.receiverId == targetUserId) ||
                                (lp.senderId == targetUserId && lp.receiverId == myId))
                        ) merged.add(lp)
                    }
                    history = merged
                    historyError = null
                    ChatSocket.cachePrivateHistory(convKey, merged, fromRemote = true) // 权威历史落内存 + 记节流
                    if (merged.isEmpty()) {
                        ContentStore.writePrivateChat(convKey, emptyList()) // 服务端已无消息，清掉磁盘缓存（避免已删消息冷启动闪现）
                    } else {
                        ContentStore.writePrivateChat(convKey, merged) // 权威历史落盘
                    }
                } else historyError = "历史消息加载失败，点击重试"
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                if (seq == historyFetchSeq) {
                    historyError = e.message?.ifBlank { null } ?: "历史消息加载失败，点击重试"
                }
            }
        }
    }
    // 实时合并（socket 事件追加 + 已读回执覆盖）。管理员只依赖当前会话最后一条；普通用户用累计私信列表
    val liveMessagesKey: Any? = if (targetUserId != null) lastPrivate else socketPrivates
    val pending = pendingByConv[convKey].orEmpty()
    val all = remember(history, liveMessagesKey, pending, myUserId, targetUserId, cacheRevision) {
        val map = LinkedHashMap<Long, PrivateChatMessage>()
        history.forEach { if (it.id > 0) map[it.id] = it }
        // 已读回执（markOwnSentRead 更新缓存后）：只把缓存里的 isRead 覆盖到已有消息上，
        // 不追加缓存中已不存在（如服务端已删）的消息——成员关系以 history（REST/Disk 权威）为准
        ChatSocket.restorePrivateHistory(convKey)?.forEach { cached ->
            val existing = map[cached.id]
            if (existing != null) map[cached.id] = existing.copy(isRead = cached.isRead)
        }
        if (targetUserId != null) {
            val lp = lastPrivate
            val myId = myUserId ?: 0L
            // 必须按会话对端双向匹配：管理员自聊 target=1000 时，普通用户发给管理员的消息 receiverId 也是 1000
            if (lp != null && lp.id != 0L &&
                ((lp.senderId == myId && lp.receiverId == targetUserId) ||
                    (lp.senderId == targetUserId && lp.receiverId == myId))
            ) map[lp.id] = lp
        } else {
            socketPrivates.forEach { if (it.id != 0L) map[it.id] = it }
        }
        map.values.toList() + pending
    }

    // 会话变化：滚动到底 + 节流落盘（5s 一次）。items 已含日期/时间分隔，用 items.size 定位底端
    val items = remember(all, myUserId, peerName, resolvedPeerAvatar) {
        buildChatItems(all.map { m ->
            val mine = m.senderId == myUserId
            ChatMsgLike(
                key = m.clientTempId?.let { "p_$it" } ?: "p_${m.id}_${m.timestamp}",
                content = m.content,
                senderId = m.senderId,
                fromAi = m.fromAi,
                nickname = if (m.fromAi) "AI" else (if (mine) "我" else peerName),
                avatar = if (m.fromAi || mine) null else resolvedPeerAvatar,
                timestamp = m.timestamp,
                mine = mine,
                showRead = mine && m.isRead && m.id != 0L && (m.kind ?: "text") != "call",
                kind = m.kind ?: "text",
                callMedia = m.meta?.media,
                fileMeta = if ((m.kind ?: "text") == "file") m.meta else null,
                clientTempId = m.clientTempId,
                sendState = m.sendState
            )
        })
    }
    var lastPrivatePersist by remember { mutableStateOf(0L) }
    var didInitialScroll by remember(convKey) { mutableStateOf(false) }
    LaunchedEffect(items.size) {
        if (items.isNotEmpty()) {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: -1
            val nearBottom = lastVisible >= items.size - 3
            val lastMine = (items.lastOrNull() as? ChatItem.Msg)?.mine == true
            if (!didInitialScroll || nearBottom || lastMine) {
                listState.scrollToItem(items.size - 1)
                didInitialScroll = true
            }
            val now = System.currentTimeMillis()
            if (now - lastPrivatePersist >= 5_000) {
                lastPrivatePersist = now
                ContentStore.writePrivateChat(convKey, all.filter { it.id > 0 && it.sendState == ChatSendState.SENT })
            }
        }
    }

    fun send() {
        val content = input.trim()
        if (content.isEmpty() || token == null) return
        if (state != ChatConnectionState.CONNECTED) {
            toast("连接已断开，消息未发送")
            return
        }
        val sent = if (targetUserId != null) ChatSocket.sendAdminMessage(targetUserId, content)
        else ChatSocket.sendPrivate(content)
        if (sent) {
            input = ""
            hideKeyboard(context, view)
        } else {
            toast("连接已断开，消息未发送")
        }
    }

    val callPeer = CallPeer(
        id = targetUserId ?: 1000L,
        nickname = peerName,
        avatar = resolvedPeerAvatar
    )
    var showCallPicker by remember { mutableStateOf(false) }
    val callSheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    Box(Modifier.fillMaxSize()) {
    Column(Modifier.fillMaxSize().imeLiftAboveKeyboard()) {
        when {
            token == null -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("登录后可给博主发私信", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(shape = AppButtonShape, onClick = onLogin, modifier = Modifier.padding(top = 16.dp)) { Text("去登录") }
                }
            }

            else -> {
                // 会话标题（单个通话按钮 → 底部弹层选择语音/视频）
                Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (onBack != null) IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "返回") }
                    Avatar(url = resolvedPeerAvatar, name = peerName.firstOrNull()?.toString() ?: "友", size = 34.dp)
                    Text("  $peerName", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    val isSelfChat = targetUserId != null && targetUserId == myUserId
                    if (!isSelfChat) {
                        IconButton(onClick = { showCallPicker = true }) {
                            Icon(Icons.Outlined.Call, contentDescription = "通话", tint = MaterialTheme.colorScheme.primary)
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().weight(1f)) {
                    if (all.isEmpty()) {
                        if (historyError == null) {
                            Box(Modifier.fillMaxSize())
                        } else {
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(
                                        historyError!!,
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = MaterialTheme.colorScheme.error
                                    )
                                    TextButton(onClick = { historyError = null; ChatSocket.markPrivateDirty(convKey); refreshTick++ }, modifier = Modifier.padding(top = 6.dp)) { Text("重试") }
                                }
                            }
                        }
                    } else {
                        LazyColumn(
                            state = listState,
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp)
                        ) {
                            items(items, key = { it.key }) { item ->
                                when (item) {
                                    is ChatItem.DateDivider, is ChatItem.TimeDivider -> ChatDivider(item)
                                    is ChatItem.Msg -> MessageBubble(
                                        content = item.content,
                                        mine = item.mine,
                                        fromAi = item.fromAi,
                                        nickname = item.nickname,
                                        avatar = item.avatar,
                                        timestamp = item.timestamp,
                                        myAvatar = myAvatar,
                                        showRead = item.mine && item.groupEnd && item.showRead,
                                        groupStart = item.groupStart,
                                        groupEnd = item.groupEnd,
                                        callRecord = item.callRecord,
                                        callMedia = item.callMedia,
                                        fileMeta = item.fileMeta,
                                        sendState = item.sendState,
                                        onRetry = if (item.sendState == ChatSendState.FAILED && item.clientTempId != null) {
                                            { ChatSocket.retryPrivate(item.clientTempId) }
                                        } else null,
                                        modifier = Modifier.padding(top = 1.dp, bottom = if (item.groupEnd) 12.dp else 3.dp)
                                    )
                                }
                            }
                        }
                    }
                }
                ChatInput(
                    value = input,
                    onChange = { input = it },
                    hint = when {
                        targetUserId == null -> "给博主留言…"
                        targetUserId == myUserId -> "给自己留言…"
                        else -> "回复 $peerName…"
                    },
                    onSend = { send() },
                    uploading = uploading,
                    onPickFile = { if (!uploading) showAttachSheet = true }
                )
            }
        }
    }
    if (showCallPicker) {
        ModalBottomSheet(
            onDismissRequest = { showCallPicker = false },
            sheetState = callSheetState
        ) {
            Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 8.dp)) {
                Row(
                    Modifier.fillMaxWidth().clickable {
                        showCallPicker = false
                        callLauncher.start(callPeer, CallMedia.AUDIO)
                    }.padding(horizontal = 20.dp, vertical = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    Icon(Icons.Outlined.Call, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                    Text("语音通话", style = MaterialTheme.typography.bodyLarge)
                }
                HorizontalDivider(
                    modifier = Modifier.padding(horizontal = 20.dp),
                    color = MaterialTheme.colorScheme.outlineVariant
                )
                Row(
                    Modifier.fillMaxWidth().clickable {
                        showCallPicker = false
                        callLauncher.start(callPeer, CallMedia.VIDEO)
                    }.padding(horizontal = 20.dp, vertical = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    Icon(Icons.Outlined.Videocam, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                    Text("视频通话", style = MaterialTheme.typography.bodyLarge)
                }
            }
        }
    }
    if (showAttachSheet) {
        ModalBottomSheet(
            onDismissRequest = { showAttachSheet = false },
            sheetState = callSheetState
        ) {
            AttachSourceSheetContent(
                onGallery = {
                    showAttachSheet = false
                    val granted = ContextCompat.checkSelfPermission(context, galleryPermission) == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        galleryOpen = true
                    } else {
                        galleryPermissionLauncher.launch(galleryPermission)
                    }
                },
                onCamera = {
                    showAttachSheet = false
                    val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
                    if (granted) launchCamera() else cameraPermissionLauncher.launch(Manifest.permission.CAMERA)
                },
                onFile = {
                    showAttachSheet = false
                    filePickerOpen = true
                }
            )
        }
    }
    if (galleryOpen) {
        GalleryPickerDialog(
            onDismiss = { galleryOpen = false },
            onConfirm = { uri ->
                galleryOpen = false
                startUpload(uri)
            },
            onSystemGallery = {
                galleryOpen = false
                photoFallbackPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
            }
        )
    }
    if (filePickerOpen) {
        LocalFilePickerDialog(
            reloadKey = fileAccessRevision,
            onRequestFileAccess = {
                runCatching { allFilesAccessLauncher.launch(allFilesAccessIntent(context)) }
                    .onFailure { toast("无法打开设置：${it.message ?: "请稍后重试"}") }
            },
            onDismiss = { filePickerOpen = false },
            onConfirm = { item ->
                filePickerOpen = false
                startUpload(item.uri, item.name)
            },
            onBrowseAll = {
                filePickerOpen = false
                fileFallbackPicker.launch(arrayOf("*/*"))
            }
        )
    }
    }
}

/** 统一会话列表：公共聊天室排在列表第一项（随列表滚动，不吸顶），下面是私信会话 */
@Composable
private fun ConversationList(
    adminProfile: ChatUser?,
    onOpenPublic: () -> Unit,
    onOpenAdmin: () -> Unit,
    onOpenUser: (ChatUser) -> Unit
) {
    val token by TokenStore.token.collectAsState()
    val userType by TokenStore.userType.collectAsState()
    val onlineCount by ChatSocket.onlineCount.collectAsState()
    val publicUnread by ChatSocket.publicUnread.collectAsState()
    val adminUnread by ChatSocket.adminUnread.collectAsState()
    val adminOnline by ChatSocket.adminOnline.collectAsState()
    val userList by ChatSocket.userList.collectAsState()
    val adminUsers by ChatSocket.adminUsers.collectAsState()
    val repo = remember { BlogRepository() }
    var loading by remember { mutableStateOf(adminUsers.isEmpty()) }

    // ===== 普通用户：公共聊天室 + 博主私信 =====
    if (userType != "1") {
        val adminIsOnline = adminOnline ?: (adminProfile?.isOnline == true)
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 6.dp)
        ) {
            item(key = "public_room") {
                ConversationRow(
                    title = "公共聊天室",
                    subtitle = "在线 $onlineCount 人",
                    unread = publicUnread,
                    leading = { PublicGroupAvatar() },
                    onClick = onOpenPublic
                )
                ConversationDivider()
            }
            item(key = "admin_conversation") {
                ConversationRow(
                    title = "寒枫（博主）",
                    subtitle = if (adminIsOnline) "在线" else "离线",
                    subtitleHighlighted = adminIsOnline,
                    unread = adminUnread[1000L] ?: 0,
                    leading = {
                        UserAvatar(
                            avatar = adminProfile?.avatar,
                            name = "寒枫（博主）",
                            online = adminIsOnline
                        )
                    },
                    onClick = onOpenAdmin
                )
            }
        }
        return
    }

    // ===== 管理员：公共聊天室排第一项 + 全部用户列表 =====
    // 冷启动秒显：单例为空时读磁盘（不污染 REST 节流时间）
    LaunchedEffect(Unit) {
        if (ChatSocket.adminUsers.value.isEmpty()) {
            val cached = ContentStore.readChatUsers()
            if (!cached.isNullOrEmpty()) ChatSocket.cacheAdminUsers(cached)
        }
    }

    // REST 全量用户：60s 节流，重建/切会话不重复拉
    LaunchedEffect(token) {
        val t = token
        if (t != null && ChatSocket.needsUsersRefresh()) {
            runCatching { repo.chatUsers(t) }.onSuccess {
                if (it.success) ChatSocket.cacheAdminUsers(it.users, fromRemote = true)
            }
        }
        loading = false
    }

    // REST 收件箱未读数：60s 节流；socket 新消息实时增量在 ChatSocket 内维护
    LaunchedEffect(token) {
        val t = token
        if (t != null && ChatSocket.needsUnreadRefresh()) {
            runCatching { repo.chatUnread(t) }.onSuccess {
                if (it.success) ChatSocket.cacheAdminUnread(it.unread, fromRemote = true)
            }
        }
    }

    val merged = remember(adminUsers, userList) {
        val map = LinkedHashMap<Long, ChatUser>()
        adminUsers.forEach { map[it.id] = it }
        userList.forEach { u -> map[u.id] = map[u.id]?.copy(isOnline = true) ?: u }
        map.values.toList().sortedByDescending { it.isOnline }
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(bottom = 6.dp)
    ) {
        item(key = "public_room") {
            ConversationRow(
                title = "公共聊天室",
                subtitle = "在线 $onlineCount 人",
                unread = publicUnread,
                leading = { PublicGroupAvatar() },
                onClick = onOpenPublic
            )
            ConversationDivider()
        }
        when {
            adminUsers.isEmpty() && loading ->
                item(key = "skeleton") {
                    RowListSkeleton(Modifier.padding(top = 8.dp), count = 8)
                }
            merged.isEmpty() ->
                item(key = "empty") {
                    Box(
                        Modifier.fillMaxWidth().padding(vertical = 64.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            "还没有用户发来私信",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.outline
                        )
                    }
                }
            else -> itemsIndexed(merged, key = { _, u -> u.id }) { index, u ->
                val name = u.nickname.ifBlank { u.username }
                ConversationRow(
                    title = name,
                    subtitle = presenceLabel(u),
                    subtitleHighlighted = u.isOnline,
                    unread = adminUnread[u.id] ?: 0,
                    leading = {
                        UserAvatar(avatar = u.avatar, name = name, online = u.isOnline)
                    },
                    onClick = { onOpenUser(u) }
                )
                if (index < merged.lastIndex) ConversationDivider()
            }
        }
    }
}

/** 细分隔线：1.5 物理像素，比 1px 稍粗一点、又远细于 1dp */
@Composable
private fun HairlineDivider() {
    val density = LocalDensity.current
    HorizontalDivider(
        thickness = with(density) { 1.5f.toDp() },
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)
    )
}

@Composable
private fun ConversationDivider() {
    HairlineDivider()
}

@Composable
private fun ConversationRow(
    title: String,
    subtitle: String,
    unread: Int,
    leading: @Composable () -> Unit,
    onClick: () -> Unit,
    subtitleHighlighted: Boolean = false
) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(Modifier.size(44.dp)) { leading() }
        Column(Modifier.weight(1f)) {
            Text(
                title,
                style = MaterialTheme.typography.bodyLarge.copy(fontSize = 16.sp, lineHeight = 21.sp),
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                subtitle,
                style = MaterialTheme.typography.labelSmall.copy(lineHeight = 17.sp),
                color = if (subtitleHighlighted) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline
            )
        }
        if (unread > 0) {
            Box(
                Modifier.size(width = 20.dp, height = 20.dp)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.primary),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    if (unread > 99) "99+" else "$unread",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onPrimary,
                    fontSize = 10.sp
                )
            }
        }
    }
}

@Composable
private fun PublicGroupAvatar() {
    Box(
        Modifier.size(44.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primaryContainer),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            Icons.Outlined.People,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onPrimaryContainer,
            modifier = Modifier.size(24.dp)
        )
    }
}

@Composable
private fun UserAvatar(avatar: String?, name: String, online: Boolean) {
    Box(Modifier.size(44.dp)) {
        Avatar(url = avatar, name = name, size = 44.dp)
        Box(
            Modifier.align(Alignment.BottomEnd).size(12.dp)
                .clip(CircleShape)
                .background(if (online) Color(0xFF27AE60) else Color(0xFFB0B7C3))
                .border(2.dp, MaterialTheme.colorScheme.surface, CircleShape)
        )
    }
}

private fun presenceLabel(user: ChatUser): String {
    val lastSeen = user.lastSeenAt
    return when {
        user.isOnline -> "在线"
        lastSeen != null && lastSeen > 0 -> "最后在线 ${formatLastSeen(lastSeen)}"
        else -> "离线"
    }
}

/** 紧凑输入栏：BasicTextField 胶囊（约 44dp，M3 TextField 默认 56dp 对聊天栏偏高） */
@Composable
private fun ChatInput(
    value: String,
    onChange: (String) -> Unit,
    hint: String,
    onSend: () -> Unit,
    uploading: Boolean = false,
    onPickFile: (() -> Unit)? = null
) {
    Column(Modifier.fillMaxWidth()) {
        if (uploading) {
            Row(
                Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    "上传中…",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(end = 8.dp)
                )
                LinearProgressIndicator(
                    modifier = Modifier.weight(1f).height(3.dp),
                    color = MaterialTheme.colorScheme.primary,
                    trackColor = MaterialTheme.colorScheme.surfaceContainerHighest
                )
            }
        }
        Row(
            Modifier.fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 6.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(
                Modifier.weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .background(MaterialTheme.colorScheme.surfaceContainerHigh),
                verticalAlignment = Alignment.CenterVertically
            ) {
                BasicTextField(
                    value = value,
                    onValueChange = onChange,
                    modifier = Modifier.weight(1f).padding(start = 14.dp, end = 4.dp, top = 11.dp, bottom = 11.dp),
                    textStyle = MaterialTheme.typography.bodyMedium.copy(color = MaterialTheme.colorScheme.onSurface),
                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { onSend() }),
                    decorationBox = { inner ->
                        Box {
                            if (value.isEmpty()) {
                                Text(
                                    hint,
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.outline,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            inner()
                        }
                    }
                )
            }
            // 输入框为空显示附件按钮，开始输入后切换为发送按钮（非空时不显示附件按钮）
            if (value.isNotBlank()) {
                IconButton(
                    onClick = onSend,
                    modifier = Modifier.padding(start = 2.dp).size(40.dp)
                ) {
                    Icon(
                        Icons.Outlined.Send,
                        "发送",
                        modifier = Modifier.size(20.dp),
                        tint = MaterialTheme.colorScheme.primary
                    )
                }
            } else if (onPickFile != null) {
                IconButton(
                    onClick = onPickFile,
                    enabled = !uploading,
                    modifier = Modifier.size(40.dp)
                ) {
                    Icon(
                        Icons.Outlined.AddCircleOutline,
                        "发送文件",
                        modifier = Modifier.size(24.dp),
                        tint = if (uploading) MaterialTheme.colorScheme.outlineVariant
                        else MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

private fun hideKeyboard(context: android.content.Context, view: android.view.View) {
    try {
        (context.getSystemService(android.content.Context.INPUT_METHOD_SERVICE) as? InputMethodManager)
            ?.hideSoftInputFromWindow(view.windowToken, 0)
    } catch (_: Exception) { }
}