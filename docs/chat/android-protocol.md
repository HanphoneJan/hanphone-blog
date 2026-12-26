# Android / Flutter 客户端（云林有风 App）对接协议要点

> 消费方：`android/` 的 `ChatSocket.kt` / `ChatScreen.kt`，`flutter/` 的 `chat_socket.dart` / `chat_screen.dart`。
> 修改本服务的 socket 事件、鉴权流程、超时参数前，务必核对本文档，避免悄悄打破 App 端。

## 连接参数

| 项 | 值 | 说明 |
|----|-----|------|
| URL | `https://hanphone.cn` | |
| path | `/chat-api/socket.io` | |
| 认证 | 连接成功后 emit `authenticate`（**裸 token**，不带 Bearer 前缀） | 服务端 10s 内未认证成功会断开（`authTimeout`）。access 只有 30 分钟：**每次 connect/重连前先检查 `Jwt.isExpired`，过期则先 `/auth/refresh` 再 authenticate**；否则服务端返回 `jwt expired`，客户端会收到 `notification: 认证失败，无效的令牌` |
| 心跳 | 认证成功后每 **25s** emit `heartbeat` | 服务端 60s 无心跳强制断连（`HEARTBEAT_TIMEOUT_MS`）；Web 端同为 25s |
| 重连 | socket.io 自动重连（1~5s 退避） | 每次 `connect` 后需重新 `authenticate` + `requestPublicHistory`；重连时必须用**当前有效** access，不要复用已过期 token |

> **Flutter 端注意**：`socket_io_client 3.1.x` 在 native 端 `Transports` 只实现了 WebSocket，但默认 transports 以 polling 开头，会构造 `transport=polling` 的 WebSocket 握手并被服务端挂起。Flutter 必须显式 `.setTransports(['websocket'])`。

## 使用的事件（App 端已实现）

### 聊天室（公共房间）
- `requestPublicHistory` `{limit: 100}` → `publicHistory`（数组，snake_case 字段：`user_id`/`from_ai`/`kind`/`meta`...）
- `publicMessage`（发消息，`content, clientTempId, fileId?`）：
  - 发送者收 `publicMessageAck` `{clientTempId, message}`；
  - 房间内其他人收 `publicMessageBroadcast`（普通 PublicMessage，不含 clientTempId）；
  - 旧客户端不再收到自己的广播回显（协议不向后兼容）。
- `@AI` 流式：`publicAiStreamStart` / `publicAiStreamChunk` / `publicAiStreamEnd` / `publicAiStreamError`
- `publicOnlineCount` `{count}`
- `messageDeleted` `{messageId}`
- `sendFailed` `{clientTempId?, scope: 'public'|'private', message}`（客户端把对应乐观消息标失败）
- `notification`（服务端提示，App 以 toast 展示）

### 私信
- 普通用户发：`userMessage`（`content, clientTempId, toAi?, fileId?`）：
  - 发送者收 `messageAck` `{clientTempId, message}`；
  - `ADMIN_ROOM` 收普通 `message`。
- 管理员发：`adminMessage`（`userId, content, clientTempId, fileId?`）：
  - 发送者收 `messageAck` `{clientTempId, message}`；
  - 接收方（`io.to(userId).except(socket.id)`）收普通 `message`；自聊同样只给发送 socket 回 ack，其他设备收 message。
- 乐观消息去重规则：客户端只能按 `clientTempId`（pending）与服务端 `id`（confirmed）匹配，**严禁按 senderId + content 等内容匹配**；收到 ack 按 `clientTempId` 原位替换 pending，收到普通消息按 id 去重；pending/failed 消息不落缓存、不计未读。
- 幂等：服务端按用户/会话 + `clientTempId` 缓存最近 10 分钟的成功消息，重试复用同一 `clientTempId` 时直接重发 ack，不重复落库。
- 管理员可与自己对话：`adminMessage(1000, ...)` 合法，会话写入 `conv_1000_1000`，历史走 `GET /messages/1000`；`/users/all`、`/users/sorted` 均包含管理员自身。自聊消息保存时直接 `is_read = true`（发送者即接收者），发送者只收 ack，其他设备收 message。客户端不能只用 `peer == 1000` 判断是否普通用户会话，必须按当前用户身份分支：管理员自聊仍走 `adminMessage`；会话消息归属要按 `(myId, peerId)` 双向配对过滤（否则其他用户发给管理员的 `receiverId=1000` 消息会串进自聊）；自聊不显示语音/视频通话按钮。
- 接收：`message`（PrivateMessage，camelCase：`senderId`/`receiverId`/`fromAi`/`isRead`...）
- 失败：`sendFailed` `{clientTempId?, scope:'private', message}`；客户端失败停 10 秒超时兜底。

### 附件消息（`kind = 'file'`）
- 上传与消息发送分离：先用 `POST /chat-api/api/files` 上传，拿到 `fileId`，再在发送事件里带 `fileId`（`content` 传空即可，服务端会写入可读占位文本并生成 `meta`）。
- 消息字段：`kind: 'file'`，`meta: { fileId, name, size, mime, image, width?, height? }`；`content` 为占位文本：位图 `[图片]`，其他 `[文件] 原文件名`。客户端按 `kind='file'` 渲染图片/文件卡片，并在上传拿到 meta 后先插入带 `clientTempId` 的乐观消息，再从 ack 拿权威消息替换。
- 私信附件需要会话双方（上传者或 `peer_id`）带 Bearer 访问；公共聊天室附件为公开资源。
- `toAi=true` 的私信暂不支持附件（服务端拒绝并回 `notification`）；当前每用户上传配额 30 次/小时、200MB/24h。
- 同一条消息只绑定一个附件；未绑定消息的上传文件 24 小时后由定时任务清理。位图生成最长边 1600 的 webp 预览（`/preview`，已去 EXIF），原图保留用于下载；非位图（含 SVG/HTML）一律 `Content-Disposition: attachment`，绝不 inline 返回。
- 当前客户端进度：Web、Android、Flutter 均已支持**私信**（含管理员与用户会话）发送文件——Web 支持粘贴截图/拖拽与加号附件菜单（图片/文件）；Android/Flutter 点击输入栏发送按钮右侧的圆边加号弹出应用内底部面板（相册 / 拍摄 / 文件），相册走 MediaStore 缩略图网格、文件走 MediaStore 最近文件分类页（Android 11+ 需在系统设置里开启「所有文件访问」才能看到其他应用写入的文档，页面内提供引导；保留弱化的「浏览全部文件…」SAF 兜底）；上传有进度/加载态，图片带 Bearer 加载 `/preview` 并可点开大图（图片消息与文件卡片不使用消息气泡，文件卡片为独立中性卡片），其余文件显示下载卡片（Android 保存到系统 Downloads，Flutter 用 `saveDocFile`：Android MediaStore / 桌面保存对话框 / iOS 文档目录）。**上传完成后发送 `userMessage`/`adminMessage` 前必须等 socket 认证成功（`notification: 认证成功…`），transport CONNECTED 早于 `authenticate` 完成，提前发送会被服务端以未认证/不是管理员拒绝。** 公共聊天室附件发送入口三端暂未开放。

### 已读回执
- 客户端「进入会话即标记已读」：emit `markConversationRead(peerUserId)`（`peerUserId` = 对方用户 ID。
  普通用户与管理员会话传 `1000`；管理员与某用户会话传该用户 ID）
- 服务端处理：把「对方发给本人」的消息在 DB 置 `is_read = true`，并向**对方**的房间广播：
  - `conversationRead` `{ peerUserId, readUpToMessageId }` —— 对方据此把自己发出的、`id <= readUpToMessageId`
    的消息标记为已读（断线/延迟补拉历史时由 REST 的 `isRead` 兜底）

### REST
| 接口 | 鉴权 | 说明 |
|------|------|------|
| `GET /chat-api/api/messages/admin` | Bearer | 普通用户取与管理员的历史（`requireRegularUser`，管理员调用返回 403）；支持 `?limit=`（1~500，默认 200，返回最近 N 条）。消息 `isRead` 为 DB 真实已读状态 |
| `GET /chat-api/api/messages/{userId}` | Bearer | 管理员取与指定用户的历史（`requireAdmin`）；支持 `?limit=` 同上。`isRead` 同上 |
| `GET /chat-api/api/users/all` | Bearer | 管理员收件箱用户列表 |
| `GET /chat-api/api/users/unread` | Bearer | 管理员收件箱未读数：`{ success, unread: [{ userId, count }] }`，`count` = 该用户发给管理员且未读的消息数 |
| `POST /chat-api/api/devices` | 可选 Bearer | 上报 FCM 设备令牌（body `{ token, platform? }`）。**带 Bearer** 时关联到该用户（可收私信推送）；**匿名**上报仅收广播推送（热点更新） |
| `POST /chat-api/api/devices/remove` | 可选 Bearer | 删除 FCM 设备令牌（关闭通知 / 清除数据；body `{ token }`） |
| `GET /chat-api/api/public/history?limit=` | 无 | 公共聊天室历史（1~500，默认 100；nginx 经 `/chat-api` 反代到 chat-server） |
| `GET /chat-api/api/rtc/ice` | Bearer | 1:1 通话 ICE 配置：`{ iceServers: [{ urls, username?, credential? }], ttl }`；TURN 凭证按当前用户短时效签发（HMAC-SHA1），静态密钥不出服务端 |
| `POST /chat-api/api/files` | Bearer | 上传聊天附件（`multipart/form-data`，字段 `file`，可选 `scope=private\|public`，默认 `private`）；单文件 ≤20MB；返回 `{ success, file: { fileId, name, size, mime, image, width?, height? } }` |
| `GET /chat-api/api/files/{fileId}/preview` | 私信需 Bearer；公共可匿名 | 位图预览（最长边 ≤1600 的 webp）；私信仅上传者/会话对方可访问 |
| `GET /chat-api/api/files/{fileId}` | 私信需 Bearer；公共可匿名 | 原文件；位图默认 inline，`?download=1` 强制下载；非位图恒为 `application/octet-stream` + `attachment` |

## 1:1 语音/视频通话（call:* 信令）

媒体走 WebRTC P2P，NAT 穿透失败时经 coturn TURN 中继；信令复用现有 `/chat-api/socket.io`。
所有 call 事件 payload 都是单个 JSON 对象；`call:offer` / `call:answer` / `call:ice` 只由服务端在参与方之间转发。

### 客户端 → 服务端

| 事件 | payload | 说明 |
|------|---------|------|
| `call:invite` | `{ toUserId, media: 'audio'\|'video' }` | 发起呼叫；普通用户只能 `toUserId=1000`，管理员只能呼叫普通用户。服务端生成 `callId` 并下发 `call:ringing` |
| `call:accept` | `{ callId }` | 被叫接听；多设备第一个接听生效，其余设备收到 `call:ended`（`reason=answered_elsewhere`） |
| `call:reject` | `{ callId }` | 被叫拒接 |
| `call:cancel` | `{ callId }` | 主叫在振铃阶段取消 |
| `call:offer` | `{ callId, sdp }` | 主叫在收到 `call:accepted` 后发送 |
| `call:answer` | `{ callId, sdp }` | 被叫在收到 `call:offer` 后发送 |
| `call:ice` | `{ callId, candidate: { candidate, sdpMid, sdpMLineIndex } }` | 双方逐条交换 ICE candidate（允许 candidate 先于 SDP 到达，客户端需缓存） |
| `call:hangup` | `{ callId }` | 任意参与方结束已接听/连接中的通话 |

### 服务端 → 客户端

| 事件 | payload | 说明 |
|------|---------|------|
| `call:ringing` | `{ callId, toUserId, media, expiresAt }` | 发给主叫当前 socket，回传 `callId` |
| `call:incoming` | `{ callId, fromUser: { id, username, nickname, avatar, type }, media, expiresAt }` | 发给被叫所有在线设备（普通用户呼叫管理员时发 `ADMIN_ROOM`；管理员呼叫用户时发该用户房间） |
| `call:accepted` | `{ callId }` | 发给主叫设备，随即发送 `call:offer` |
| `call:offer` / `call:answer` / `call:ice` | `{ callId, sdp? / candidate? }` | 只转发给对端已绑定该通话的 socket |
| `call:rejected` | `{ callId }` | 被叫拒接，通知主叫 |
| `call:cancelled` | `{ callId, reason? }` | 主叫取消，通知被叫所有在线设备 |
| `call:ended` | `{ callId, reason, durationSec }` | `reason`：`completed` / `disconnected` / `answered_elsewhere` / `missed` / `rejected` / `cancelled` |
| `call:timeout` | `{ callId }` | 振铃 45 秒无人接听（同时被叫设备收到 `call:ended` `reason=missed`） |
| `call:unavailable` | `{ callId }` | 被叫当前无在线 socket |
| `call:busy` | `{ callId? }` | 主叫或目标用户已在其他通话中 |
| `call:error` | `{ callId?, message }` | 参数/权限/频率（每用户每分钟最多 5 次邀请）或信令错误 |

### 通话记录

- 通话结束（接听、未接、拒接、取消、离线、断线）后，服务端往 `messages` 写一条 `kind='call'` 的消息：
  `content` 是可读摘要（如 `[语音通话] 已结束 02:13`），`meta` 为 `{ callId, media, status, durationSec }`。
- 旧客户端忽略未知字段仍按 `content` 文本展示；新客户端按 `kind='call'` 渲染通话气泡。
- `call_sessions` 表记录完整会话状态（`call_id`、主被叫、媒体、状态、结束原因、时间、时长），用于排障和后续统计。

### App / Web 端注意

- 收到 `call:ended`（`reason=answered_elsewhere`）只需关闭振铃/清理本地状态，不展示「未接通」提示。
- `call:offer` 前必须先调 `createPeerConnection` 并添加本地音视频轨；被叫在 `call:accept` 前就应该把本地媒体准备好。
- ICE candidate 可能在远端描述之前到达，客户端必须缓存到 `setRemoteDescription` 后再 `addIceCandidate`。
- 客户端收到通话记录 `message` 事件时按普通私信消息处理（id 去重、写入本地缓存）。


## FCM 推送

App 杀进程后 socket 断开，靠 FCM 兜底推送：

- **令牌上报**：App 启动/登录态变化时取 FCM token → `POST /chat-api/api/devices`（登录态经 Bearer 关联用户）。登出后重新匿名上报（保留 token 收热点推送，但不再收私信推送）。
- **私信推送**：由 chat-server 发送。**接收方当前有在线 socket 时不发**（在线由 socket 通知，天然去重）；离线/杀进程才发 FCM。`data.type = "private"`。
- **热点更新推送**：blog 后端采集完成（每日 03:30 / 后台手动）调用内部接口 `POST /chat-api/internal/push` → chat-server 向**全部**设备广播。`data.type = "hot"`（Android 渠道 `hot_updates`）。鉴权头 `x-internal-key` = **chat↔blog 共享密钥**（即 chat-server 的 `BLOG_INTERNAL_KEY`，等于 blog 后端的 `INTERNAL_API_KEY`，**不是** chat-server 自己的 `INTERNAL_API_KEY`）。
- 服务端凭证：`FCM_SERVICE_ACCOUNT` 指向 Firebase 服务账号 JSON；未配置时推送整体关闭（不影响其它功能）。
- **服务端出网**：国内服务器访问 Google 必须经代理（`FCM_PROXY`，如 mihomo `http://127.0.0.1:7890`）。发送为**自实现 FCM v1 REST（HTTP/1.1 + 代理）**：`firebase-admin` 的 messaging 走 HTTP/2 直连、不支持代理，会 ETIMEDOUT。
- Android 端：`google-services.json` 缺失时 FCM 自动禁用（`BuildConfig.FCM_CONFIGURED=false`），构建仍成功。

## 在线状态

- 连接（`authenticate` 成功）即在线；多设备可同时在线，任一连接存活即在线。
- 最后一个连接断开后进入 **60s 下线宽限期**（`OFFLINE_GRACE_MS`）：期间重连则状态不变（移动弱网不闪断），
  宽限期结束仍无连接才真正下线（写 blog `online=false` + 广播离线）。
- 管理员用户来源接口（`/users/all`、`/users/sorted`）返回的 `isOnline` 以 chat-server 内存态为准，并附 **`lastSeenAt`**（epoch ms，最后活跃时间）——收件箱离线时展示「最后在线 N分钟前」。

## App 端已知约定（勿破坏）

1. `publicHistory` / 私信 REST 的消息体字段大小写不同：公共房间 snake_case、私信 camelCase（历史遗留，两端均已适配）。
2. `authenticateUser` 中间件会对**每个请求**查博客用户（现已加 60s 缓存）；若博客内部 API 长时间不可用，聊天鉴权会随之失败。
3. 服务端断连（心跳超时/网络切换）对 App 是常规事件：App 会自动重连并重拉历史，服务端无需特殊处理；但**不要**在断连时下发需登录态才能处理的紧急逻辑。

## 数据库

- PostgreSQL 位于 **blog 服务器本机**（`DB_HOST=127.0.0.1`，库/角色同名 `chat_db`）。
- **schema 唯一事实来源 = 仓库根 `init.sql`**：改表结构必须同步更新它；新库执行 `psql -U chat_db -d chat_db -f init.sql`（幂等）。
- 消息表 `messages`：`conversation_id` = `conv_{sender}_{receiver}`，`role` user/assistant 决定方向；
  **`is_read`（boolean NOT NULL DEFAULT false）** 表示接收方已读，供已读回执/收件箱未读使用；`kind`（`text`/`call`/`file`）与 `meta`（jsonb）承载通话记录和附件元数据。
- 公共聊天室消息表 `public_room_messages` 同样有 `kind` / `meta`（默认 `text`）。
- 附件表 `chat_files` 记录 `owner_id`、`scope`（`private`/`public`）、`peer_id`、存储名、原文件名、mime、大小、图片宽高、`message_scope`/`message_id`；文件本体在 chat-server 的 `CHAT_UPLOAD_DIR`（`originals/` 与 `previews/`），不在公开静态目录。
- `postgresService` 的关键读查询走 `queryWithRetry`（连接类错误自动重试最多 3 次），池开启 `keepAlive`。
- 若再出现 `Connection terminated unexpectedly` / `connection timeout` 刷屏，先确认 `DB_HOST` 是否被改回外部地址。
