# 私信 1:1 语音 / 视频通话实施计划

## 范围

- 复用现有「普通用户 ↔ 管理员」私信关系，不做任意用户互聊。
- Web（`apps/chat-client`）、Android 原生（`android/`）、Flutter Android（`flutter/`）三端支持。
- 1:1 语音和视频，WebRTC P2P；NAT 穿透失败时经自建 coturn 中继。
- 第一版被叫需要在线（存在已认证 Socket）；App 被杀后的离线来电推送留到后续。
- 通话结束在私信中写入一条通话记录消息；不做录音、群聊、屏幕共享。
- Flutter 桌面端第一版隐藏通话入口。

## 服务端（chat-server）

### 信令协议（Socket.IO，复用 `/chat-api/socket.io`）

客户端 → 服务端：

- `call:invite` `{ toUserId: number, media: 'audio' | 'video' }`
- `call:accept` `{ callId: string }`
- `call:reject` `{ callId: string }`
- `call:cancel` `{ callId: string }`
- `call:offer` `{ callId: string, sdp: string }`
- `call:answer` `{ callId: string, sdp: string }`
- `call:ice` `{ callId: string, candidate: object }`
- `call:hangup` `{ callId: string }`

服务端 → 客户端：

- `call:ringing` `{ callId, toUserId, media, expiresAt }`（发给呼叫方）
- `call:incoming` `{ callId, fromUser, media, expiresAt }`（发给被叫所有在线设备）
- `call:accepted` `{ callId }`
- `call:offer` `{ callId, sdp }`
- `call:answer` `{ callId, sdp }`
- `call:ice` `{ callId, candidate }`
- `call:rejected` `{ callId }`
- `call:cancelled` `{ callId, reason? }`
- `call:ended` `{ callId, reason, durationSec }`
- `call:busy` `{ callId? }`
- `call:unavailable` `{ callId }`
- `call:timeout` `{ callId }`
- `call:error` `{ callId?, message }`

规则：

- `callId` 由服务端生成；呼叫方身份只取 `socket.data.user`。
- 允许的关系：普通用户只能呼叫管理员，管理员只能呼叫普通用户；不能呼叫自己。
- 每个用户同一时间只允许一个活动通话；忙线返回 `call:busy`。
- 振铃超时 45 秒；超时后双方收到终止事件并记录未接。
- 多设备：被叫所有在线设备收到 `call:incoming`，第一个 `call:accept` 生效，其余设备收到 `call:ended`（`reason=answered_elsewhere`）。
- `offer` / `answer` / `ice` 只转发给已绑定的对端 socket。
- 呼叫/接听 socket 断开时结束通话并通知对端；短暂网络抖动由客户端重连，但服务端保证状态可清理。
- 邀请频率限制：每用户每分钟最多 5 次。

### REST

- `GET /chat-api/api/rtc/ice`（Bearer）→ `{ iceServers, ttl }`。
- 使用 coturn TURN REST API 临时凭证：用户名 `${expiresAt}:${userId}`，密码 `base64(HMAC-SHA1(TURN_AUTH_SECRET, username))`。
- 未配置 `TURN_AUTH_SECRET` 时返回 STUN 列表并打印警告，方便本地开发。
- 环境变量：`TURN_HOST`、`TURN_PORT`、`TURN_TLS_PORT`、`TURN_AUTH_SECRET`、`TURN_TTL_SECONDS`。

### 数据与消息

- `messages` 增加 `kind varchar(16) not null default 'text'`、`meta jsonb`（`ALTER TABLE ... ADD COLUMN IF NOT EXISTS`）。
- 新增 `call_sessions` 表：`call_id`、`caller_id`、`callee_id`、`media`、`status`、`end_reason`、`started_at`、`accepted_at`、`ended_at`、`duration_sec`。
- 通话结束后写入一条 `kind='call'` 的消息，`content` 为可读文本（旧客户端可显示），`meta` 存 `callId/media/status/durationSec`。
- `PrivateMessage` 增加 `kind?`、`meta?`。

### 代码结构

- 新增 `chat-server/src/callState.ts`：纯状态机与事件校验（可单测）。
- 新增 `chat-server/src/rtcCredentials.ts`：ICE/TURN 凭证生成。
- 新增 `chat-server/src/callHandler.ts`：Socket.IO 通话事件接入。
- 修改 `server.ts`、`postgresService.ts`、`types.ts`。
- 新增 `chat-server/test/callState.test.ts` + `test` 脚本。

## Web（apps/chat-client）

- 新增 `src/contexts/CallContext.tsx`：信令、`RTCPeerConnection`、媒体流、计时与状态。
- 新增 `src/components/CallOverlay.tsx`：来电/拨号/语音/视频全屏通话层与控制按钮。
- `App.tsx` 根部挂载 CallProvider + CallOverlay，覆盖用户聊天页和管理员页。
- `ChatPage.tsx`（用户呼叫管理员）与 `AdminPage.tsx`（管理员呼叫所选用户）会话头加入语音/视频按钮。
- `MessageBubble.tsx` 按 `kind === 'call'` 渲染通话记录。
- 更新 `types.ts`、`config/api.ts`。
- 浏览器权限失败、自动播放、ICE candidate 提前到达、断线/连接失败都要处理。

## Android 原生（android/）

- 引入 `io.getstream:stream-webrtc-android`。
- Manifest 增加录音/相机/蓝牙/音频设置/通话前台服务权限和 service。
- 新增 `data/call/CallManager.kt`、`data/call/CallService.kt`、`ui/call/CallOverlay.kt`。
- 修改 `ChatSocket.kt`、`ChatModels.kt`，接入 `call:*` 事件与消息字段。
- `ChatScreen.kt` 会话头加入语音/视频按钮、渲染通话记录。
- 在 `AppNav.kt` 根部挂载全局通话覆盖层。
- 处理运行时权限、音频路由、前台服务、摄像头切换。

## Flutter（flutter/）

- 引入 `flutter_webrtc`。
- Android Manifest 增加录音/相机权限。
- 修改 `chat_socket.dart`、`chat.dart`：接入 `call:*` 和消息字段。
- 新增 `lib/features/call/call_controller.dart`、`call_overlay.dart`。
- `app.dart` 根部挂载全局通话层；`chat_screen.dart` 会话头加入按钮与通话记录渲染。
- 新增文案走 i18n（中文 key + 英文词条）。
- 桌面平台隐藏通话入口。

## coturn 与文档

- 新增 `deploy/coturn/turnserver.conf.example` 与部署说明。
- 更新 `chat-server/.env.example`、`docs/chat/android-protocol.md`、`docs/chat/DEPLOYMENT.md`。
- 域名解析直连（不走 Cloudflare 代理）；开放 3478 UDP/TCP、5349 TCP、relay UDP 端口段。

## 验收

- `chat-server` 单测通过、构建通过。
- Web 类型检查/构建通过。
- Android `assembleDebug` 通过。
- Flutter `analyze` / `test` 通过。
- Web / Android / Flutter 两两可完成语音和视频通话。
- 接听、拒接、取消、超时、忙线、多设备、断线清理、通话记录均正确。
- 直连失败时能走 TURN 中继。
