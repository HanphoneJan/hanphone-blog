# 云林有风 Android 客户端 — AI 交接文档（HANDOVER）

> 用途：供**新接手 AI** 快速理解项目、规避前人踩过的坑。
> 位置：`android/`。配套文件：`README.md`（构建）、本文件（经验与规矩）。
> 铁律：**改动前先读 `web/`（网站前端）与 `docs/chat/`（聊天协议，原 hanphone-chat 已并入本仓库）作为接口与交互的"唯一事实来源"，不要凭直觉假设。**

---

## 1. 项目定位

博客「云林有风」的 Android 原生客户端。Kotlin + Jetpack Compose (Material 3)，对接博客 REST API 与 hanphone-chat 实时聊天。后端代码零改动。

- 导航：**底部 4 Tab**：首页 / 随笔 / 消息 / 我的
- 子页：文章详情、随笔详情、搜索、留言板、友链（含**申请友链**）、**站内通知、我的收藏**、设置（设置→外观/数据管理/**登录设备** 为二级子页）、登录、注册、**忘记密码**、**音乐库（原生播放器）**、**隐私政策/服务条款（原生）**、关于本站（WebView）
- 深链（2026-11）：App Links 覆盖 `https://hanphone.cn/blog/*`、`/essays/*`、`/docs/*`（只注册 `hanphone.cn`）
- 聊天：原生 Socket.IO（**非 WebView**），复用博客 JWT

## 2. 代码地图（`app/src/main/java/com/hanphone/blog/`）

```
MainActivity.kt         入口（enableEdgeToEdge + BlogAppRoot）
BlogApplication.kt      Application：初始化 ContentStore / ChatNotifier
core/Settings.kt        DataStore：主题模式/自定义背景/访客身份/登录态(AuthData)
data/
  AppGraph.kt           ServiceLocator：进程级 Repository 单例（VM 层使用）
  auth/TokenStore.kt    进程内登录态：token/userId/nickname/avatar/userType
  auth/OAuthLogin.kt    第三方登录：授权 URL / hanphone:// 回跳解析 / 一次性 code 换会话
  api/ApiClient.kt      Retrofit×2：api(hanphone.cn/api, 注入 Token 头) + fileApi(file.hanphone.cn)
  api/BlogApi.kt        全部 REST（含聊天 REST 绝对路径 + Bearer + limit 参数）
  api/AdminApi.kt       后台管理接口（/admin/**，Token 拦截器自动注入，后端校验 userType=1）
  api/AdminFileApi.kt   admin-file 带 Token 的上传/删除（**不要**给公共 FileApi 加 Token）
  api/FileApi.kt        上传 /upload/avatar
  cache/MemoryCache.kt  内存缓存：返回秒显（进程存活期）
  cache/ContentStore.kt 磁盘缓存：冷启动秒显（filesDir JSON，Gson 读写）
  chat/ChatSocket.kt    socket.io 单例：聊天室/私信/AI 流式/心跳(25s)/chatUiVisible
  chat/ChatNotifier.kt  socket 私信系统通知（委托 PushNotifications）
  chat/ChatModels.kt    聊天相关模型（CallMessageMeta 同时承载 file 附件字段）
  chat/ChatFiles.kt     附件上传/预览/下载（Bearer + 过期续期；下载保存到 Downloads）
  api/ChatFileApi.kt    POST /chat-api/api/files multipart 上传接口
  ui/chat/ChatAttachments.kt  私信附件气泡（图片预览/全屏 Dialog、文件卡片）
  ui/chat/ChatScreen.kt  消息页：私信输入栏附件按钮（SAF 选文件）
  push/PushNotifications.kt    通知渠道（chat_messages / hot_updates）+ 通知展示
  push/PushRegistrar.kt        FCM token 取用/上报/注销（google-services.json 缺失则静默跳过）
  push/BlogMessagingService.kt FCM 前台消息展示 + onNewToken 上报
  repo/Repos.kt         BlogRepository / EssayRepository / MessageRepository / FileRepository
  repo/AdminRepo.kt     AdminRepository：概览/随笔/博客/标签/分类/友链/项目/文库/用户/上传
  model/AdminModels.kt  AdminStats / AdminMonthly / TagBlogCount
ui/
  App.kt                根：主题+背景层+底部导航+路由（4 Tab，200ms 淡入淡出过渡）；登录态建立即常连 ChatSocket（离开消息页也收私信通知）+ 请求通知权限 + 「消息」Tab 未读红点
  Background.kt         自定义背景层（全局）
  home/HomeScreen.kt + HomeViewModel.kt        首页（列表/筛选/归档全在 VM；分类并入筛选面板）
  essay/EssaysScreen.kt + EssaysViewModel.kt   随笔列表 VM + 详情 VM
  chat/ChatScreen.kt    消息 Hub（状态在 ChatSocket 单例，勿重复建 VM）
  detail/ArticleDetailScreen.kt + ArticleDetailViewModel.kt（key 按博客 id）
  message/MessageScreen.kt + MessageBoardViewModel.kt
  friendlinks/FriendLinksViewModel.kt  search/SearchViewModel.kt
  projects/ProjectsScreen.kt + ProjectsViewModel.kt  项目页（/projects，筛选分组卡片）
  docs/DocsScreen.kt + DocsViewModel.kt         文库页（docNamespace 文件夹树/搜索/类型筛选）
  hot/HotScreen.kt + HotFeedTab/HotLeaderboardTab/HotCompareTab/HotUi + HotViewModel 热点聚合（拆分后每个视图/共享工具各一文件；对比支持分享链接）
  docs/DocMarkdownScreen.kt                     文库 MD 预览（拉文件服务原文 → Markdown 渲染）
  webview/WebViewScreen.kt      通用 WebView（项目链接 loadUrl / 文库 HTML 文档 fetch+loadDataWithBaseURL；
                               进度条/返回/浏览器外开；主框架加载失败显示「重试/在浏览器打开」错误层）
  core/AuthBridge.kt            第一方 WebView 页（照片墙等）登录态注入 + 登出清理
  core/WebViewFixes.kt          第一方页面视口单位修正（WebView 里 vh/dvh 恒为 0 → 样式表内换算成 px）
  core/DeepLinkBus.kt           深链中转（StateFlow；MainActivity 投递，AppNav 消费）
  util/DeepLink.kt              深链解析纯函数（java.net.URI，JVM 单测可跑）
  data/cache/BookmarkStore.kt   收藏 key 集合（进程级 StateFlow，登录 refresh / 退出 clear）
  data/cache/NotificationBadge.kt 站内通知未读数（只给「我的 → 通知」入口）
  ui/notification/              NotificationsScreen + ViewModel（列表/分页/已读）
  ui/bookmark/                  BookmarksScreen + ViewModel（博客/随笔/文档 Tabs）
  profile/ProfileScreen.kt + ProfileViewModel.kt
  friendlinks/ApplyFriendLinkScreen.kt          申请友链（表单 / 文本粘贴，幂等 X-Request-Id）
  login/ForgotPasswordScreen.kt                 忘记密码（邮箱验证码 + 新密码）
  settings/SessionsScreen.kt + SessionsViewModel.kt  登录设备（列表 / 下线 / 本机退出）
  admin/AdminFilesScreen.kt + AdminFilesViewModel.kt 文件管理（浏览 / 上传 / 新建目录 / 删除，admin-file）
  admin/AdminPersonalScreen.kt + AdminPersonalViewModel.kt 个人中心（信息/技能/爱好/作品/评价/MCP 密钥，原生）
  music/MusicScreen.kt + MusicViewModel.kt     音乐库页面（歌单/歌词/进度/倍速；播放器在服务里，页面只是控制器）
  playback/MusicPlaybackService.kt             后台播放前台服务（ExoPlayer + MediaSession，通知栏/锁屏/耳机按键）
  playback/MusicQueue.kt                       队列纯逻辑：自定义播放 URI、MediaItem 构造、播放模式映射（JVM 单测）
  playback/MusicNotifications.kt               播放通知渠道（music_playback，低优先级无声）
  legal/LegalScreen.kt                         隐私政策 / 服务条款（App 版本，原生）
  components/           ArticleCard/Avatar/Skeleton(骨架屏)/Loading/Error/Empty/BottomActionItem
                      SearchField（40dp 紧凑搜索胶囊，替代 M3 OutlinedTextField 56dp）/详情底部栏=细分割线+单行图标文字
  theme/                Material3 Light/Dark 双主题
```

### ViewModel 约定（新页面照此写）

- **三层缓存**：`MemoryCache`（同步，返回秒显）→ `ContentStore`（磁盘，冷启动秒显）→ 网络（始终刷新）。
- VM 用 Compose `mutableStateOf` 暴露状态（`private set`），UI 直接 `vm.xxx` 读取；页面内不再 `remember` 业务状态。
- VM 构造参数注入 Repository（默认值 = `AppGraph.xxxRepository`），测试时可替换。
- 带 id 的详情页 VM：`viewModel(key = "article_$blogId") { ArticleDetailViewModel(blogId) }`。
- 注意：`var mode`（private set）与 `fun setMode()` 会 JVM 签名冲突，方法名换一个词。

## 3. 后端接口与「坑」（务必牢记）

### 3.1 通用
- 生产 API：`https://hanphone.cn/api/`（nginx 剥掉 `/api` 前缀）
- 所有接口返回 `Result<T>`：`{ flag, code, message, data }`
- 写接口（评论/留言/友链申请）为幂等：需带 `X-Request-Id` 头（`ApiClient.newRequestId()`）

### 3.2 认证 — 最大的坑
- **登录/注册/改密的密码协议（2026-12 起）**：同时发送明文 `password` 与 `passwordMd5 = md5(明文)` 标记（服务端新账号用 Argon2id，老账号 bcrypt(md5) 兼容并就地升级；只有缺 `passwordMd5` 且 `password` 为 32 位 hex 才按老客户端处理）。App 端工具：`util/Crypto.kt md5Hex()`，统一在 Repository 层附加。
- 登录响应 `data = { user, token, expire, refreshToken, refreshExpire, sid }`；`expire` 为 Date（毫秒数字或字符串），模型里用 **String?** 兼容两种。
- **长期登录（2026-11）**：access 只有 **30 分钟**，`refreshToken` 存 DataStore（`auth_refresh_token`），access 过期时由 `TokenRefresher` 单飞刷新（`/auth/refresh`，轮换）。启动时 `Jwt.isExpired(token, 120s)` 先刷新、失败才登出。退出登录调 `/auth/logout` 吊销会话。协议见 `docs/auth/README.md`。
- `User.type`：`"1"`=管理员、`"0"`=普通用户 —— **登录后必须存入 TokenStore.userType 并 DataStore 持久化**，消息页私信按它分流。
- **Token 头**：博客 REST 用请求头 `Token`（ApiClient 自动注入）；**聊天 REST 用 `Authorization: Bearer <token>`**（BlogApi 对应的 @GET 里手动带）。
- 401 处理（2026-11 改）：博客 API 的 401 先 `runBlocking { TokenRefresher.refresh(stale) }` 静默续期并**重放一次**；只有刷新失败才 `TokenStore.clear()`。
  `/login`、`/auth/*`、`/oauth/*`、`/chat-api/` 的 401 不触发刷新（前者无会话、后两者鉴权失败原因不同）。
  刷新必须单飞（`Mutex`），否则并发 401 会同时轮换、互相作废并触发服务端的「令牌重放」告警。
- **三个登录入口统一走 `core/LoginSession.applyLogin()`**（用户名密码 / 注册 / GitHub）。它同时写 `TokenStore`（内存，拦截器用）与 DataStore（持久化，含 refreshToken）；以前登录页和注册页各抄一份，漏字段就 30 分钟掉线。
- **GitHub 登录回跳**：`hanphone://oauth/callback?code=…&provider=github`（Manifest 里 MainActivity 的 intent-filter + `launchMode="singleTop"`）。`MainActivity.handleOAuthIntent` 只认 `OAuthLogin.isCallback`，同一枚 code 用 static 变量去重（兑换是一次性的，重复兑换必失败）；结果经 `OAuthLogin.lastResult`（StateFlow）交给 `App.kt` 弹提示并 `popBackStack` 收掉登录页。
- 分页的 0/1 起始差异：
  - `/blogs`：`pagenum` 1 起始
  - `/types/{id}`、`/tags/{id}`：Spring `page` **0 起始**
  - `/essays`、`/messages`：`page` 1 起始
  - 仓库层已统一为 1 起始（内部转 0 起始）。

### 3.3 评论 / 点赞
- 文章评论：**登录后评论**（对齐网页版 CommentForm——网页未登录时表单禁用并引导登录）。App 文章详情页底部为**输入条**（点赞 + 输入胶囊 + 发送 + 分享，键盘弹出自动上浮），未登录点发送→提示"请先登录"+去登录；请求带 `userId`（后端取本人资料），**无昵称/邮箱输入**（`repo.postCommentAsUser`）。旧匿名（nickname+email）请求仅后端兼容保留，App 不再使用。
- **文章评论回复**（对齐网页版）：**点击评论内容即回复**（无独立回复按钮，纵向更紧凑），输入条顶部出现「回复 @xxx」小条 + ✕ 取消；提交带 `parentId`（`postCommentAsUser(...parentId)`）；后端 Comment 的 `parentComment` 被 `@JsonIgnore`（列表不回传父级），新回复的「回复 @x」标签由 UI 本地 `replyHints` 记录展示，历史回复呈扁平列表（与网页 GET 行为一致）。**评论内容可长按选中复制**（`SelectionContainer` + `detectTapGestures` 共存：点=回复、长按=选择）。
- 随笔评论：**必须登录**（body `userId`）；**列表项与详情页均支持回复**（`parentCommentId` 楼层回复，弹窗「回复 @昵称」）。
- 点赞（文章/随笔）：需登录，body `{ userId, blogId/essayId, isLike }`。
- 随笔评论 POST `/essays/{id}/comments` 也需要 `X-Request-Id`。

### 3.4 上传（admin-file）
- `POST https://file.hanphone.cn/upload/avatar`（免鉴权，multipart 字段 `avatar`，≤5MB，IP 限频）→ `{ code, message, url }`。`FileApi` 独立 Retrofit（域名不同、无 /api 前缀）。

### 3.5 聊天（hanphone-chat）— 协议
- Socket：`https://hanphone.cn` + path `/chat-api/socket.io`（socket.io v4 / EIO=4）。
- 连接后 10 秒内发 `authenticate(blogJWT)`，否则被断开。
- **令牌续期（2026-12）**：access 只有 30 分钟。`ChatScreen` 进入消息页和 `ChatSocket` 每次 `EVENT_CONNECT`/自动重连前都会检查 `Jwt.isExpired(token, 120s)`，过期先 `TokenRefresher.refresh()` 再 `authenticate`；否则服务端会返回 `TokenExpiredError: jwt expired`，表现成消息页提示「令牌过期 / 认证失败，无效的令牌」。
- 公共聊天室事件：`requestPublicHistory`→`publicHistory`；`publicMessage`→`publicMessageBroadcast`；`publicOnlineCount`；AI：`publicAiStreamStart/Chunk/End/Error`（@寒枫 触发）；`messageDeleted`。
- 私信事件：`userMessage`（普通用户发给管理员）、`adminMessage(userId, content)`（管理员回）、`message`（收到私信）、`userListUpdated`（管理员在线用户）。
- **已读回执**：进入会话即 emit `markConversationRead(peerUserId)`（普通用户=1000，管理员=对方 userId）；收到 `conversationRead { peerUserId, readUpToMessageId }` 时把自己发给对方、`id<=readUpToMessageId` 的消息标已读（`ChatSocket` 单例内存缓存 + 修订号 `privateCacheRevision` 驱动 UI 刷新）。管理员收件箱未读数 = REST `GET /chat-api/api/users/unread`（60s 节流）+ socket 新消息实时增量（未在查看该会话时 +1、查看时即时标记已读）。协议见 `docs/chat/android-protocol.md`。
- **socket 常连与红点**：连接钩子在 `ui/App.kt` 的 `BlogAppRoot`（登录态变化即 `ChatSocket.connect/disconnect`），**不必先打开消息页**；`ChatSocket.adminUnread`（userId→未读数，两角色通用）非空即底部「消息」Tab 显示红点（只红点、不显数字），管理员冷启动时 `App.kt` 预取 `/users/unread` 校正。私信通知条件 =「消息页不可见 **或** App 不在前台」→ 后台/离开消息页都弹（`ChatSocket.appInForeground` 由 `MainActivity.onResume/onPause` 维护）。
- **私信附件（2026-12）**：输入栏回形针走 `ActivityResultContracts.OpenDocument()`（`*/*`，无需存储权限）→ `MediaPicker.prepare`（图片压缩/其它复制到 cache）→ 校验 ≤20MB → `ChatFiles.uploadFile`（`POST /chat-api/api/files`，`scope=private`，Bearer；过期先 `TokenRefresher.refresh`，401 重试一次）→ `ChatSocket.sendPrivateFile`/`sendAdminFile`（服务端生成占位 content 与 `meta` 并广播；客户端不伪造消息）。图片气泡用 Coil + `Authorization` 加载 `/preview`（复用 `ImageCaches.Feature.CHAT`），点击全屏 Dialog 可下载原图；非图片走 `FileAttachmentCard` 下载原文件并保存到 Downloads（`util/Downloads.kt` 的 MediaStore/Android 8-9 逻辑与文库共用）。`CallMessageMeta` 追加 file 字段并全部带默认值，兼容旧 `kind=call` 缓存与旧消息；公共聊天室不显示附件入口。
- **FCM 推送（杀进程兜底）**：`data/push/` 包。`PushRegistrar` 启动/前台恢复/`onNewToken` 时取 FCM token → 同时上报 **博客 server `POST /api/devices`**（热点推送；`Token` 头由拦截器注入关联用户）与 **chat-server `POST /chat-api/api/devices`**（私信推送；带 Bearer）；`BlogMessagingService` 收前台消息并展示。**热点更新由博客 server 直接经 FCM 广播**（`data.type=hot`，渠道 `hot_updates`；过渡期博客无 token 时兜底走 chat-server `/chat-api/internal/push`）；**私信推送由 chat-server 在「接收方无在线 socket」时才发**（与 socket 通知去重）。凭证：`android/app/google-services.json`（缺失时 `BuildConfig.FCM_CONFIGURED=false`，FCM 自动禁用、构建仍成功）+ 服务端 `FCM_SERVICE_ACCOUNT`。
- 私信 REST（**Bearer**）：普通用户 `GET /chat-api/api/messages/admin`；管理员 `GET /chat-api/api/users/all` + `GET /chat-api/api/messages/{userId}` + `GET /chat-api/api/users/unread`。
- **管理员 vs 普通用户**：`/messages/admin` 对管理员返回 403；`/users/all` 对普通用户返回 403 —— 所有这类调用必须 try/catch，否则 Retrofit HttpException 会崩掉整个 App。

### 3.6 留言板（对齐网页版：不填昵称、支持回复）
- 网页版 `useMessages.publish` 里作者 = 登录 `nickname`，未登录固定 `"匿名用户"`，**无语名输入框**。
- App 留言板**底部输入条**（同文章评论输入条，未登录时条内小字提示"将以「匿名用户」身份留言"）；作者 = 登录昵称 ?: `"匿名用户"`，头像 = 登录头像（`repo.postMessage(nickname, content, avatar, parentId)` 已支持）。
- **留言回复**（对齐网页版）：**点击留言内容即回复**（无独立回复按钮），底部输入条顶部出现「回复 @xxx」+ ✕ 取消；后端 Message 会**内嵌返回 `parentMessage`**（非 @JsonIgnore），列表直接展示「回复 @父昵称」标签。**留言内容可长按选中复制**。


## 3.7 后台管理（App 内，v1.1）

入口：**我的 → 管理**（`TokenStore.isAdmin`，即后端 token 里的 `userType=1`）。后端**零改动**，
`/admin/**` 由 `TokenInterceptor` 校验 token 中的 userType，App 的 OkHttp 拦截器已注入 `Token` 头。

页面与接口：

| 页面 | 接口 | 说明 |
|---|---|---|
| 管理中心 | — | 纯入口列表 + 发布须知 |
| 站点概览 | `/admin/get*Count`、`/admin/get*ByMonth`、`/admin/getFullTagListAndBlogNumber`、`/admin/getFullTypeList`、`/admin/visitor/area-list` | 指标卡可点选趋势线；Vico 3 折线图；标签/分类/访客区域用横向条形（手机宽度下比词云/饼图可读）；月度接口返回 `"2024-01,12"` 字符串，仓库层切分。**月度趋势补齐连续月份（缺口=0），默认显示近 7 个月，可左右滑动或点「更早/更近」翻月** |
| 访客明细 | `/admin/visitor/{overview,area-list,ip-list,clear}` | UV/PV/未知区域 + IP 明细（搜索 / 最近访问或次数排序 / 分页 20）+ 清理全部（二次确认） |
| 随笔 | `/admin/essays`、`/admin/essay`、`/admin/essays/published`、`/admin/essays/recommend`、`/admin/essay/{id}` | 含未发布；新建后需再调一次 published |
| 博客 | `/admin/getBlogList`、`/admin/blogs`、`/admin/blogs/recommend`、`/admin/blogs/{id}` | 发布状态切换 = 整篇回传 `published` 反转 |
| 评论 | `/admin/getCommentList`、`DELETE /comments/{id}` | ⚠️ 删除接口后端**无鉴权**，只靠前端藏入口 |
| 标签/分类 | `/admin/getFullTagListAndBlogNumber`、`/admin/tags`、`/admin/getFullTypeList`、`/admin/types` | 分类色由后端固定 blue |
| 友链/项目/文库 | `/admin/friendLink(s)`、`/admin/project(s)`、`/admin/doc(s)` | 文库新增 = 先传文件再登记 Doc（docId 前端生成） |
| 用户 | `/admin/users` · `/admin/user` · `/admin/user/resetPassword` | **完整管理**：改资料（昵称/邮箱/头像）、设/取消管理员、重置密码、删除；id=1 与自己不可降级/删除（对齐网页后台） |
| 聚合数据 | `/admin/hot/{status,collect,sources,runs/page,models/rebuild-normalization,settings/summary}` | 对标网页 `/admin/insight`：采集状态 + 信源健康度、采集记录（方式/结果/近 7·30 天/关键词 + 分页）、AI 摘要（启用/保存/测试）、模型归一重建（预演/执行）；采集为异步任务，触发后每 3 秒轮询直到结束 |
| 文件管理 | admin-file `GET /files`、`POST /directory`、`POST /upload/batch`、`DELETE /delete`（base `file.hanphone.cn`，手带 Token） | **原生**（不用 WebView）：根命名空间列表 → 逐级浏览、面包屑、系统返回逐级回退；上传走系统文件选择器（原片不压缩）、新建文件夹、删除（目录 recursive + 二次确认）；文件预览复用通用 WebView（文本类自动 `html=1` 规避 attachment 白屏） |
| 个人中心 | `/admin/personInfos`、`/admin/personInfo`、`DELETE /admin/personInfo/{id}`、`/admin/mcp-keys`（列表/创建/删除/启停/轮转）、`/admin/user`、`/admin/setAvatar` | **原生**（从 WebView 改回）：信息（昵称/邮箱/头像/改密）+ 技能/爱好/作品/评价（同一张 `personal_info` 表按 category 分）+ MCP 密钥（创建/轮转后明文只弹一次，可复制）。原先的 WebView 版与坑 39/40 仅作为「以后要再嵌后台页」的备查 |

附件上传（随笔/封面/文库）：`AdminFileApi`（base `https://file.hanphone.cn/`，**手动带 Token**）→
`POST /upload` 或 `/upload/batch`，`namespace=blog/essay/{标题}` / `blog/blogs` / `blog/docs`。
上传前统一走 `MediaPicker`：图片按 EXIF 转正 + 长边 1600 + JPEG 0.85 压缩（原图 10MB+ 会打爆 2C2G 服务器）；
视频不压缩，服务端异步转 HLS。返回的 `width/height/thumbPath` 要写回随笔附件，否则九宫格回退原图。

接口书写约定：所有 `@Body Map<String, Any?>` 必须写成 `Map<String, @JvmSuppressWildcards Any?>`
（见踩坑 24），无返回体用 `ApiResult<Any?>`（见踩坑 25）。

编辑页的数据交接：管理端没有「按 id 取单条」的接口（`/essays/{id}` 只返回已发布），
列表把完整对象塞进 `AdminEditBus`，编辑页直接读；进程被回收后退化为翻页查找（最多 10 页）。

## 3.8 站内通知 / 收藏 / 深链（2026-11）

### 站内通知

- 接口：`GET /notifications?page=&size=`（page 1 起始，`data={items,page,size,total,unread}`）、
  `GET /notifications/unread-count`、`POST /notifications/{id}/read`、`POST /notifications/read-all`。
- 入口：「我的 → 通知」，副标题显示未读数；未读数存 `NotificationBadge`，不并入底部「消息」红点。
- 页面：`ui/notification/NotificationsScreen.kt` + `NotificationsViewModel.kt`；点条目标记已读后按
  `targetType` 打开 `article/{id}` / `essay/{id}`；「全部已读」在顶部。
- 通知由服务端在评论/回复成功后写入；客户端不做本地推送、不做轮询。

### 收藏

- 接口：`GET /bookmarks?type=`、`GET /bookmarks/status`、`POST /bookmarks`、`DELETE /bookmarks/{type}/{key}`。
- `BookmarkStore` 只存 `Set<"BLOG:12">`；登录后 `refresh()` 一次拉全集，切换乐观更新、失败回滚；
  退出登录 `clear()`。文章详情、随笔详情、文库列表行都用它显示收藏态。
- 入口：「我的 → 我的收藏」，`ui/bookmark/BookmarksScreen.kt` 按博客/随笔/文档分 Tab；
  文档本轮点击回到文库列表（不直接打开具体文件）。

### 深链

- Manifest 在 `MainActivity` 注册 `autoVerify` 的 `hanphone.cn` App Links：`/blog/`、`/essays`、`/docs`。
  只注册非 www 域（`web/middleware.ts` 会把其他 host 301 到 `hanphone.cn`）。
- `MainActivity.handleIncomingIntent` 先排除 OAuth 回跳，再 `DeepLinkBus.handle(uri.toString())`；
  `AppNav` 收集 `pending` 后导航并 `consume()`。冷启动与 `onNewIntent` 共用同一条路径。
- `DeepLink.parse(raw: String?)` 必须保持纯函数（`java.net.URI`），**不要改成 `android.net.Uri`**，
  否则 JVM 单测会报 `Method parse not mocked`。
- `/essays/#123` 走 fragment；`/docs/*` 只到文库列表（本轮不做具体文件）。
- 另有 App 自有 scheme `hanphone://music` 打开音乐库（播放通知/锁屏封面点击用，
  由 `MusicPlaybackService` 的 `setSessionActivity` 发出），不进 App Links 校验。

## 4. 信息架构与每屏要点（含用户明确要求）

### 首页
- **首页 = 站点入口页**（2026-11 改版）：搜索栏固定在顶部，内容区自上而下 = **功能宫格 → 最近随笔 → 最新文章**（`ui/home/HomeSections.kt`）。
  - 功能宫格 `HomeEntryGrid`：3 列 2 行 = 热点 / 项目 / 文库 / 音乐库 / 照片墙 / 留言板。**这些入口原先堆在「我的」，已迁到首页，不要再放回「我的」**。
  - 最近随笔 `RecentEssaysSection`：横向 4 张预览卡（220×208 固定尺寸保证等高；有图先显示一张 `displayUrl()` 缩略图），右侧「全部 ›」切随笔 Tab；数据 `EssayRepository.essays(1, 6)` 过滤后取 4，**为空或失败整块隐藏**。
  - 两段顶部区块**只在「最新视图 + 无筛选」时显示**：有分类/标签/年份筛选或切归档视图时直接给结果列表（否则宫格/随笔会顶掉结果首屏）。
  - **站点名片（站点图标/名称/简介）已按用户要求删除（2026-11），首页不再展示身份与统计**；站点统计卡在「我的」页（见下）。不要凭旧文档把名片加回首页。
- 顶部 = 搜索单元（搜索 + 右侧漏斗 IconButton）；**无独立分类栏**——分类已并入筛选面板。
- **已选筛选行**：有激活筛选（分类/标签/年份）时漏斗按钮**主色高亮 + 右上圆点**，搜索栏下方横排**InputChips**（`分类:xx ✕` / `标签:xx ✕` / `xxxx年 ✕`，可单个移除）+「清除」SuggestionChip（无筛选时不占位）。
- 点漏斗 → **筛选面板从搜索栏下方向下展开**（AnimatedVisibility expandVertically），是**覆盖层**（`zIndex`、`offset(58.dp)`，放在内容 Box 之外）——**不参与布局、不顶动内容**。
- 面板规范：**不透明、无卡片边界（无圆角/无边框）、内部横排 chips**；打开时**下方整屏半透明遮罩（35%）盖住博客内容，点击遮罩关闭**（小红书式）。
- 面板内容按**小节标题分组横排**：视图（最新/归档）、排序（最新/最早/推荐/最多/最少阅读）、**分类（全部 + 各类型，带分类色点）**、标签、年份（归档时）；有筛选时底部「重置筛选」。
- 归档已并入首页（视图=归档时显示按年列表；选中年份过滤）。**没有独立归档页**。

### 随笔 = 朋友圈（去卡片化）
- **无 Card/容器**：扁平条目，头像（圆角方形 8dp）最左 → 蓝色昵称 → 正文（>90 字出现「全文」展开）→ 图片九宫格（单图 max 60%、2-3 一行、多图 3 列）→ 底部：小字时间 + **灰底胶囊操作条**；**条目之间以细分割线分隔**（`HorizontalDivider` 插在同一条目 item 内 `index>0` 时渲染、上下各 4dp、条目间隔 `spacedBy(6.dp)`、列表内容 padding 上下 6dp——保持紧凑的「分割页」不留太多空白）。
- **胶囊操作条三个按钮均为纯图标**（无文字，内容描述供无障碍）：赞（`Favorite/FavoriteBorder`）、写评论（`Create`）、评论折叠/展开（`Email`）。图标可点击区域 18dp/段内 8dp。**没有评论的随笔不再渲染评论区**（不显示"还没有评论"空态；评论数据经 VM `essayComments` 到达后自动出现）。
- 点「评 N」→ 评论区**默认展开加载**（LazyColumn 可见项自动拉取评论，VM 内存缓存防重复请求）；评论过多时默认折叠显示前 5 条 + 「展开全部评论（N 条）」；胶囊按钮在展开时显示「收起评论」，可整区折叠/展开。**评论输入不在评论区内部**：胶囊条另有独立「写评论」按钮（与折叠/展开按钮不同），点击后在**页面底部弹出输入条并自动拉起键盘**（复用 `CommentInputBar` + `autoFocus`），评论数据收在 VM（`essayComments` 状态 map），提交后即时回显；点某条评论同理在底部输入条进入「回复 @昵称」模式。随笔详情页仍用弹窗输入（`EssayCommentDialog`，`minLines=2`）。
- **输入草稿缓存**：文章评论 / 留言板 / 随笔内嵌与弹窗评论输入均按场景分键存入 DataStore（`core/Settings.kt` 的 `draftFlow/saveDraft`，kind 如 `article_comment_{id}` / `message_comment` / `essay_comment_{id}` / `essay_detail_comment_{id}`）；输入停顿约 400ms 落盘、发送/清空即删；**不随「数据管理 → 清除全部」删除**。
- **首进不弹下拉圈圈**：`PullToRefreshBox.isRefreshing = refreshing && userPulled`（首屏冷加载/骨架不弹 Refresh 圈，仅用户主动下拉才有）。
- **图片用缩略图，不要用原图**：`EssayFileUrl.displayUrl()` 给列表九宫格用（优先 `thumbPath`，缺失回退 `url`），`originalUrl()` 给详情页大图用。原图单张可达 12MB、单篇最多 9 张（实测合计约 40MB），直出会同时打爆 App 和 2C2G 的服务器。老数据与外链附件 `thumbPath` 为 null，自动回退原图，行为与改造前一致。
- **url_type 是大写**：`essayFileUrls` 的 `urlType` 实际取值是 `IMAGE`/`VIDEO`/`TEXT`/`OTHER`（全大写）。判断视频必须用 `equals("video", ignoreCase = true)`，写成 `!= "video"` 条件恒为真，视频会被当图片丢进 `AsyncImage`。

### 消息 = Hub
- 公告横幅（顶部）+ `TabRow[聊天室 | 私信]`。
- **私信按 `TokenStore.isAdmin` 分流**：普通用户 = 与「寒枫（博主）」单聊（`/messages/admin` + `userMessage`）；管理员 = **用户收件箱**（`/users/all` + socket `userListUpdated`，在线绿点）→ 点入用户会话（`/messages/{userId}` + `adminMessage`，带返回）。
- 断连/异常时给「重新连接」按钮。
- **本地缓存**：聊天室历史（`chat_public.json`）+ 私信会话（`chat_private_{admin|u{id}}.json`）+ **私信用户列表**（`chat_users.json`，管理员收件箱秒显）存 ContentStore；进入消息页先秒显缓存，socket 连接在后台刷新（`ChatSocket.restoreMessages` + 写缓存节流 5s、断线强制落盘）。**首进不再全屏「连接中」**，仅顶部细横幅提示。
- **notification toast 过滤**：服务端每次连接都会发 `notification:"认证成功，已连接到聊天服务器"`（server.ts:519），已在 `ChatSocket` 源头过滤（`startsWith("认证成功")` 不进入 notice），避免每次进消息页/重连都弹认证成功 toast；其余错误/操作类 notification 仍会保留提示。

### 搜索（类型筛选，2026-11）

- 搜索框下方 `FilterChip`：全部 / 博客 / 随笔 / 项目 / 文档 → `/search?type=BLOG|ESSAY|PROJECT|DOC`（**服务端过滤**）。
- 缓存键必须是「关键词 + 类型」（`MemoryCache.searchKey`）；只按关键词缓存会让「全部」的结果冒充「博客」。
- 切换类型立即重搜（跳过 350ms 防抖，但走同一套取消/去重）；空结果文案按类型区分。

### 文章详情（相关推荐，2026-11）

- 正文与评论之后追加「相关推荐」3 条（紧凑行 + 56dp 缩略图），数据优先 `/blogs/random?excludeId=&size=3`，
  失败或为空回退 `/getRecommendBlogList`；排除当前文章、未发布、空标题，去重后取 3 条；空则整块隐藏。
- 推荐不写磁盘缓存（每次随机才有意义）；快速切文章用 `relatedJob.cancel()` 防串页。
- ⚠️ **跳转不要加 `launchSingleTop`**：Navigation 对「同 destination、不同参数」也会判为已在栈顶而不入栈，
  表现为「点推荐毫无反应」（2026-11 实测）。直接 `navigate("article/$id")`。

### 我的 / 设置
- 「我的」= **账号页**（2026-11 瘦身）：身份区（头像→编辑资料）+ **站点统计卡**（博客/随笔/项目/留言/文档 + 累计访问量，`ProfileViewModel` 拉 `/site/stats`、`/visit/count`，冷启动先读 `site_stats.json` 秒显）+ 账号相关入口 **通知 / 我的收藏 / 友链 / 设置** + 管理员「管理中心」。**内容/工具型入口（热点/项目/文库/音乐库/照片墙/留言板）已迁到首页宫格，这里不要再加回来**。退出登录在「设置」页底部的账号区。
- **热点页（入口「首页 → 宫格 → 热点」，页面标题也是「热点」）**：原生页 `ui/hot/`（对标 web `/insight`）。三视图：**热点**（分类 chips 全部/GitHub 热门/HF 趋势/AI 要闻 + 中文优先卡片，点击开链接）、**榜单**（模态 chips，**高密度行**：排名/变化 + 模型 + 厂商·价格·上下文 + 各榜单分数，细分割线分隔 + Canvas 手绘近 30 天折线趋势；**排名=排序位置**，无排名时用序号兜底；**每个模态独立 `LazyListState`**，切换领域从头开始、不带着旧滚动位置跳到同名模型）、**对比**（紧凑工具栏 + 底部弹层选择器 **按榜单 / 按公司 / 搜索**，可选模型全部来自 `/hot/leaderboards` 与 `/hot/models`，最多 6 个；**默认选六家代表厂商各自最强**：DeepSeek/Z.ai(Kimi 之外)/Kimi/Anthropic/OpenAI/Google（取自文本榜 AA 智能指数排序）；「指标 × 模型」逐行高亮最优值、只显示至少一个模型有分的口径；分享走系统 Intent → `hanphone.cn/insight/?view=compare&models=...`）。顶部有**「名称归一」开关（默认开）**：关闭时厂商名与模型行变体/日期后缀按信源原始展示（`Alibaba-ATH`、`z-ai`、`claude-opus-4-5-20251101`），实体合并不受影响。公开接口 `/hot/*`（无需登录），三层缓存（`hot_*.json`）并入数据管理「热点聚合（洞察）」分项。
- **设置 → 检查更新**：弹窗的 Release 说明用 `MarkdownContent` 渲染（原先是纯文本，Markdown 不显示）；正文高亮/标题正常。
- ⚠️ **不再使用写死的「精选代表模型」**：web/App 的选择器都改为从榜单实时构建（按榜单/按公司/搜索）。后端 `FeaturedModelRegistry` 与 `/hot/models/featured` 已**彻底删除**（`FeaturedGroupVO`/`FeaturedModelVO` 一并移除）。
- **厂商归一（后端 `hot/model/VendorRegistry`）**：`/hot/vendors` 返回归一后的公司（大小写/连字符/子品牌别名合并，如 Alibaba/Alibaba-ATH/Qwen → Alibaba、z-ai/Z.ai/Z-AI → Z.ai、Mistral/mistralai、SpaceXAI/x-ai → xAI、`~` 前缀剥离）；**重点厂商置顶**：Anthropic、DeepSeek、OpenAI、Kimi、Alibaba、Z.ai、Google、Xiaomi、ByteDance。`/hot/models?vendor=&sort=newest|name|price|context&limit=` 支持按公司/关键词取模型并排序（默认越新越前）；模型行的 `vendor` 也已归一显示。
- **照片墙入口**（首页宫格「照片墙」）：用通用 WebView 打开 `https://hanphone.cn/atlas/`（nginx alias 托管，页面自带瀑布流/便利贴/时间线展示与筛选），路由复用 `webview?url=...`（`AppNav.kt` 的 `HomeScreen.onOpenPhotoWall`）。登录态由 `core/AuthBridge.kt` 注入，与 App 共用（详见坑点 15）。
- **照片墙页面有独立加载态**：`Atlas.vue` 早期只有空态没有加载态，`atlasData` 初始 `[]` 导致接口返回前先闪「没有符合筛选条件的照片」。App 里必现——每次进入都是全新页面实例，而 WebView 的 `sessionStorage.atlasWelcomeShown` 会持久化，第二次起欢迎页被跳过，没有东西遮挡这段空窗（`/show` 冷启动实测约 2.3s）。已加 `isLoading`（初值 `true`，只在 `finally` 置 `false`）。**WebView 侧改这类「异步数据 vs 空态」时注意同样的坑**。
- **为什么 App 里没有开场动画**：照片墙的欢迎页由 `sessionStorage.atlasWelcomeShown` 控制，`domStorageEnabled = true` 让它在 WebView 里**跨会话持久化**，所以第二次起直接跳过欢迎页（用户希望保持这个行为）。首次安装/清数据后仍会看到 3s 欢迎页。
- **照片墙已移除 PWA / Service Worker**：旧的 `vite-plugin-pwa` 会缓存旧入口、把超时或异常 200 响应的 `/show` 缓存下来，导致 App 里偶发显示「没有符合筛选条件的照片」、过一会儿又恢复。现已删掉插件和全部 Workbox 缓存，接口始终走网络；`public/index.html` 的内联脚本会注销 `/atlas/` 旧 SW 并删除 `atlas-*` Cache Storage（不动站点其他 SW）。**不要再给照片墙加回 PWA**。
- 「项目」= 独立页：类型筛选 chips（全部/完整项目/工具箱/小游戏/小练习）+ 分组卡片（完整项目=大卡片、其余=双列网格；推荐角标、技术栈标签），数据来自 `GET /projects`（推荐在前、type 分组，与 web ProjectClient 一致）；点击卡片用 **WebView** 内开项目链接（`ui/webview/WebViewScreen.kt`：JS 开启、加载进度条、系统返回先回退 WebView 历史、右上角菜单可在浏览器打开）。
- 「文库」= 独立页：数据来自 `GET /docs`，按 `docNamespace` 构建文件夹树（`blog/docs/子目录` → 顶层文件夹，对齐 web DocLoader）；文件夹浏览 + 面包屑、名称/路径搜索、类型筛选 pills（Word/PDF/MD/HTML 带计数，对齐 web DocsFilter）；文件行 = 彩色类型徽标 + 名称 + 推荐星 + 日期；打开文件：**HTML → WebView**、**MD → 应用内 Markdown 预览**（`DocMarkdownScreen`，文件服务原文去 frontmatter 后渲染）、**PDF/DOCX → 系统打开/下载**；文件 URL = `https://file.hanphone.cn/{docNamespace}/{文件名}` 逐段 URI 编码（`util/buildDocFileUrl`），打开即上报浏览量 `POST /docs/{docId}/view`。
- **音乐库（原生播放器 + 后台播放，2026-11）**：`ui/music/MusicScreen.kt` + `MusicViewModel`（页面控制器），
  播放器在 `playback/MusicPlaybackService`（前台服务 + Media3 ExoPlayer + MediaSession）。
  歌单来自站点 BFF `/next-api/music?server=netease&type=playlist&id=2093306814`，歌词按 id 单独拉；
  队列地址**不落库**：MediaItem 用 `hanphone-music:track/{id}`，服务在 `ResolvingDataSource` 里按 id
  换真实地址（10 分钟缓存），所以界面销毁后自动下一首、签名 URL 过期都能自愈。
  进度 500ms 轮询、歌词高亮自动滚动（翻译合并）；支持列表循环 / 单曲循环 / 随机、上一首/下一首、
  拖动进度（气泡 + 缓冲段）、**倍速 0.5×–2.0×**（切歌保持）；歌单入口在顶栏，底部操作栏放倍速。
  **离开页面/锁屏/息屏/划掉任务继续播**（前台服务 + WAKE_MODE_NETWORK），通知栏与锁屏显示封面、
  歌名、上一首/播放暂停/下一首与进度，蓝牙/线控按键可用（`MediaSession`），点通知/封面经
  `hanphone://music` 深链回到本页；来电等音频焦点丢失自动暂停、恢复即续播，拔耳机自动暂停。
  重新进页面只回填队列与进度，不打断正在播的歌。
- 「设置」= 入口列表：**外观**（→子页：主题:跟随系统/浅色/深色；自定义背景:相册选图→私有目录→全局背景层 + 模糊 0-25 滑块 + 清除）+ **数据管理**（→子页：按功能/页面分项显示占用并一键清除：首页·统计/随笔/留言板·友链/项目/文库/**图片缓存（Coil 磁盘+内存）**/消息聊天；单项清除即时生效、`清除全部` 弹确认框并连图片缓存一起清，仅清本机缓存不影响服务器）+ **登录设备**（仅登录后显示，→子页：`GET /auth/sessions` 当前设备/活跃/已失效 + IP/时间 + 下线二次确认；下线的若是本机则本地立即退出）+ **检查更新**（行内点击检查，副标题显示当前版本号）+ **启动时检查更新开关**（默认开）+ **关于**（App 图标 + 名称 + 访问博客网站 / 作者 GitHub / 隐私政策 / 服务条款（原生页面）/ 关于我（WebView））。外观/数据管理是独立子页（路由 `settings/appearance`、`settings/data`），设置页只放入口避免过长。**账号区已删除**（「我的」页已含登录态/退出/资料编辑）；访客头像上传同步移除（匿名留言不再可配置本地头像）。
- **资料编辑**（「我的」点头像，对齐网页 UserInfoForm）：昵称 + 头像 + **邮箱**（改邮箱需向新邮箱发通用验证码 `scene=general`，非管理员必填；管理员免验证码）+ **新密码**（可选，≥6 位含字母数字，按新口令协议发 `password` 明文 + `passwordMd5` 标记）。保存走 `POST /user/current/update`（body 根级带 `captcha`）。
- 「设置 → 关于」：**博客图标**（`R.drawable.ic_blog`，取自 web PWA icon-512）徽标 + App 名 + 链接行（**访问博客网站 hanphone.cn / 作者 GitHub / 隐私政策 / 服务条款 / 关于我**），隐私/条款为原生页，其余走系统浏览器或 WebView。版本号只在「检查更新」区显示一次（不重复）。
- **检查更新**（设置→检查更新）：读 `https://api.github.com/repos/HanphoneJan/hanphone-blog/releases/latest`（tag 语义化比较 `isNewerVersion(tag, BuildConfig.VERSION_NAME)`，取 .apk 资产 URL），有新版弹「发现新版本 vX + Release 说明 + 立即更新/稍后」，无新版 toast「已是最新版本」。**「立即更新」在 App 内下载**（`data/update/AppUpdateManager`：应用级协程 + OkHttp 流式下载，弹窗显示百分比与大小、可取消；离开设置页不中断），完成后用 `FileProvider` + `ACTION_VIEW` 调起**系统安装器**（仍会有系统安装确认，这是 Android 安全要求，不再跳浏览器）。首次需要「安装未知应用」授权：`REQUEST_INSTALL_PACKAGES` + 授权页返回后自动继续；部分厂商（realme/OPPO）还会多加风险提示与锁屏密码确认。API 与下载链在**直连网络可用**。⚠️ 因为是语义化比较，**同版本号重新发布 APK 不会让已装用户收到更新提示**——要让用户升级必须同时抬 `versionCode`。
- **启动时检查更新**（默认开，设置页开关写入 `context.autoCheckUpdate`，DataStore key `auto_check_update`）：`BlogAppRoot` 的 `LaunchedEffect` 调 `AppUpdateManager.checkOnStartup(context)`，**每个进程只查一次**（旋转/返回不重复请求）、失败静默；开关关闭时连请求都不发。检查结果写进 `AppUpdateManager.offer`，更新弹窗统一挂在根界面 `ui/components/UpdateDialogs.kt`（发现新版/下载进度/安装/失败重试），**手动检查与启动检查共用一套 UI**，不会两处各弹一个框，离开设置页也不中断下载。点「稍后」只关掉本次提示，下次冷启动仍会再提示（不想要就在设置里关掉）。
- **发布渠道**：GitHub Release `v{versionName}`（自管 release keystore 签名的 release APK：本机 `~/.hanphone-keys/hanphone-release.jks`，CI Secret `ANDROID_RELEASE_KEYSTORE_B64`，缺 key 构建直接失败；**不再用 debug key 签正式包**）。
- **占位图规范**：未登录头像/登录页/注册页/关于徽标一律用 `R.drawable.ic_blog`（CircleShape 裁剪），**不再用文字「云」**。

### 登录 / 注册
- 登录：用户名+密码（明文 + `passwordMd5` 标记），成功即保存 `AuthData(token,userId,nickname,avatar,userType)`。
- 注册：用户名/昵称/邮箱/密码/邮箱验证码（`sendCaptcha scene=register`，60s 倒计时，密码≥6 且含字母数字），成功自动登录。
- **第三方登录（GitHub / Google）**：登录页「GitHub 登录 / Google 登录」→ 系统浏览器打开
  `https://hanphone.cn/api/oauth/<provider>/authorize?state=app` → 服务端回调只把**一次性 code**
  放进 **https 中转页** `/api/oauth/app/return` → **App Links 校验通过时系统直接把该 URL 交给 App**，
  否则页面转 `hanphone://oauth/callback?code=…` → `MainActivity` 接住 →
  `OAuthLogin.exchange()` 调 `POST /api/oauth/app/exchange` → 与密码登录同样落盘。
  见 `data/auth/OAuthLogin.kt`。
  - 为什么不用 WebView：GitHub 授权页禁止内嵌，且 WebView 的登录态在它自己的 localStorage，回不到 App。
  - token **不进 URL**（自定义 scheme 谁都能注册）；兑换码 32 字节、单次、2 分钟过期。
  - 新增 provider：服务端实现 `OAuthProvider` 即可，`?state=app` 的回跳与兑换接口是通用的。
  - 网页上用 GitHub 注册的账号**没有密码**（`gh_<id>`），在 App 里只能走 GitHub 登录。
  - Google 走同一条链路，但服务端要能出站到 Google（`GOOGLE_OAUTH_PROXY_*`，留空回退 `HOT_PROXY`），
    否则回跳会是 `?error=server_error`；手机上访问 accounts.google.com 也需要网络可达。
  - **App Links（首选路径）**：Manifest 注册 `https://hanphone.cn/api/oauth/app/*` + `autoVerify`，
    校验文件 `web/public/.well-known/assetlinks.json`（指纹=当前正式签名证书 `a8b9fec9…3c37`；过渡期同时保留旧 debug 证书 `0fa2ee10…`，换签名必须同步改，否则静默退回浏览器中转页）。校验状态：
    `adb shell pm get-app-links com.hanphone.blog`，改完执行 `adb shell pm verify-app-links --re-verify com.hanphone.blog`，
    `hanphone.cn: verified` 后点链接直接进 App。

## 5. 主题与视觉规范（用户明确偏好，勿擅自改）

- **只有两套主题**（Light / Dark），主色 #2C7BE5 派生，MD3 色彩角色齐全。**不要加第 3、4 套**。
- **紧凑返回栏 `AppBackBar`**：所有子页统一 44dp（替代 M3 TopAppBar 的 64dp，含状态栏后更省空间）；搜索条 `SearchField` 40dp 胶囊（项目/文库/搜索页）。新增页面用这两个组件，勿再引入 TopAppBar/56dp OutlinedTextField 搜索框。
- 配色避免“整体偏灰”：Light 用清爽蓝白（`background #F2F6FB`、`surface #FFFFFF`、容器蓝调）。
- 底部导航：**自定义 Surface+Row**（内容区 54dp + `windowInsetsPadding(navigationBars)` 手势区有底色；图标 24dp、文字 11sp、图标与文字间距 2dp；选中主色）。
- 按钮/输入框偏紧凑：输入框 48dp、主按钮 38dp、聊天输入单行 46dp、弹窗正文 minLines=2。
- **图标/资源优先复用网站**：封面 `firstPicture || type.pic_url`、分类色点 `type.color`、`essayFileUrls` 图、友链头像、启动图标 = 网站 PWA `icon-512x512.png`（**图标放自适应安全区内约 62%，背景白**，勿满幅缩放/勿蓝底）。
- **「推荐」标记统一用黄色实心星**（`ui/theme/Color.kt` 的 `RecommendGold` = #FBBF24，与网页 ★ 同色）：
  - 列表/标题旁用 `ui/components/Common.kt` 的 `RecommendStar(size)`（纯星，固定尺寸）；
  - 后台行用 `ui/admin/AdminCommon.kt` 的 `AdminStarMark()`（带浅底方块）。
  - **不要再出现**「黑星」（曾误用 `colorScheme.tertiary`，浅色主题下是 slate-600 看着就是黑的）、
    也不要回到 `AdminBadge("推荐")` 这种文字徽标（被挤就变成一条竖杠）。
- 交互相容：下拉刷新、列表无限滚动、Toast 轻提示、系统返回优先。

## 6. 开发环境（本机 Linux）

```bash
# 构建（依赖仓库与 Gradle 发行版当前可直连；若发行版下载 307 到 github 失败，再开本地代理 127.0.0.1:10808）
./gradlew :app:assembleDebug --no-daemon

# 装机 + 验证
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.hanphone.blog/.MainActivity
adb shell uiautomator dump /sdcard/ui.xml && adb shell cat /sdcard/ui.xml   # 看渲染文本
adb logcat -d | grep -i "FATAL EXCEPTION"                                   # 崩溃检查（必须 0）
```
- SDK：`~/Android/Sdk`（`local.properties` 指向），JDK 21。
- 工具链（2026-11 升级）：Kotlin 2.4.21 / AGP 9.5.1 / Gradle 9.6.0 / KSP 2.3.14 / Hilt 2.60.1 /
  compileSdk 37（`platforms;android-37.0`）/ Compose BOM 2026.09.00。
  AGP 9 必须保留 `gradle.properties` 里的 `android.builtInKotlin=false` 与 `android.newDsl=false`，
  否则 `org.jetbrains.kotlin.android` 插件会被拒绝加载。
- 真机：realme（`adb devices` 可见即 `device` 状态）。用 `uiautomator` 的 `bounds` 算中心点做点击。

## 7. 踩坑记录（前车之鉴）

1. **登录失败**：只发了 `passwordMd5` 或漏了 `passwordMd5` 标记 → 新协议要求同时发 `password` 明文 + `passwordMd5`（见「口令协议」）。（最高频）
2. **“无法登录”**：旧 token 卡登录入口 → 401 自动登出修复。
3. **私信崩溃**：`retrofit2.HttpException: HTTP 403` —— 管理员账号调普通用户接口；**网络请求必须 try/catch**。
4. **聊天“连接失败”/收不到通知**：连接钩子在 `ui/App.kt` 的 `BlogAppRoot`（登录态建立即常连）——重构时易被删掉；**删了就会退回到「必须先打开消息页才连、后台收不到私信通知」**。
4a. **整 App 卡加载**：VM 化重构时丢掉了页面里的 `LaunchedEffect(Unit){ load() }` **首次加载调用**——VM init 只读缓存不发请求，所有列表页永远停在骨架屏。规矩：每个 VM 的 `init` 必须自己发起首载，改完用 logcat 确认请求真的发出（`adb logcat | grep okhttp`）。
5. **筛选面板误解**：用户说“从上往下”= 从搜索栏向下弹出（overlay+遮罩），**不是**改内部为纵向列表。
6. **App 图标 vs PWA 图标（maskable 行为，重大）**：自适应图标前景是**整张画布铺到桌面，圆遮罩只显示中央 ~61%**。
   - 直接把 PWA 图标当前景（logo 68% 画布）→ 遮罩内 **>100% 被裁切**，看起来"过大/残"；
   - 按安全区缩小到 42% → 遮罩内 ~63%，但**比 PWA 安装图标偏小**（新手常见）；
   - **与 PWA 一致的正确做法**：装 PWA 时 Chrome 生成 WebAPK，用 **maskable 图标全出血铺满前景 + 白背景**，且 Chrome 预生成的前景里 logo 占 **~52%** 画布、四周透明 → 遮罩内 ≈85%。
   - **复刻方法**：`adb pull` WebAPK 的 `res/mipmap-nodpi-v4/maskable_app_icon_xxxhdpi.png` 量出 logo 占画布比例 → 用 ffmpeg「透明 1024 底 + 原图缩放到 logo=该比例」生成 `ic_launcher_fg.png`（背景层保持白）。验证：装后截图，`ffmpeg` 解码量「白面内 logo 占比」≈ 77-84% 即与 PWA 一致。
   - 一句话：**别调大小碰运气——直接提取 WebAPK 图标抄比例**。旧备注「白底+62% 安全区」作废。
7. **底部导航遮挡/偏灰**：别用默认 NavigationBar 高度 hack；用自定义 Surface+Row，手势区给底色。
8. **Kotlin/Compose 易错点**：
   - 委托属性（`by remember`）不能直接 smart cast（用 `!!` 或局部变量）
   - `Modifier.weight` 只在 Row/Column/Box **内容作用域**里可用
   - 扩展成员放进 `object` 无法被外部 import —— 写顶层扩展
   - `KeyboardOptions` 在 `androidx.compose.foundation.text`（不是 ui.text.input）
   - `LocalView.current` 只能在 @Composable 里取（先存局部变量再给普通函数用）
   - 大段重构容易弄丢花括号/回调/LaunchedEffect —— 改完先编译再装机
   - import 写错包名/重复 import 是高频编译错（改完自查 import 块）
9. **验证闭环**：每次改完 = 构建 SUCCESS → 装机 → uiautomator 看关键文本/位置 → 崩溃检查 = 0。
10. **例行状态别当通知弹**：聊天 socket 每次连接服务端都会发 `notification:"认证成功…"`（server.ts:519）——已在 `ChatSocket` 源头过滤（`startsWith("认证成功")` 不进 notice）；且 `StateFlow.collect` 进页会**重放当前值**，收集通知要用 `notice.drop(1)`，否则每次进消息页重弹上次通知。
11. **Coil 缓存管理（设置页数据管理）**：图片缓存不进 ContentStore（它在 App 缓存目录），数据管理单独统计/清除 `LocalImageLoader.current` 的 `diskCache.size/clear() + memoryCache.size/clear()`。坑：`MemoryCache.size` 是 **Int**（与 `?: 0L` 合并会类型漂移成 Number 编译错，需 `.toLong()`）；`DiskCache.clear()` 是 suspend。
12. **图片占位**：未登录头像/登录注册页/关于徽标统一用 `R.drawable.ic_blog`（拷贝自 web `icon-512x512.png`）——别用文字「云」当占位。
13. **列表图片一律走缩略图**：随笔九宫格用 `displayUrl()`，详情页大图才用 `originalUrl()`。原图单张可达 12MB、单篇最多 9 张（约 40MB），Coil 会把磁盘缓存撑爆且拖垮 2C2G 的服务器。服务端（admin-file）上传时已生成 320w/800w/1600w WebP，前端只要带上 `thumbPath` 就够了。
14. **照片墙是 WebView，不是原生页**：`https://hanphone.cn/atlas/` 由 nginx alias 托管的 Vue SPA，图片走浏览器内核加载 + Service Worker 缓存，**不受 App「数据管理 → 图片缓存」控制**。登录态通过 `core/AuthBridge.kt` 注入（见下条），不再各存一份。

15. **第一方 WebView 页面必须注入 App 登录态（`core/AuthBridge.kt`）**：
    - 照片墙的登录态存在**它自己的 localStorage**（`token` / `userInfo` / `expire`），与 App 的 DataStore 是两套互不相通的存储。不注入就会出现「App 里退出登录、照片墙仍显示已登录还能点赞/进管理页」。
    - 用 `WebViewCompat.addDocumentStartJavaScript`，**不是** `onPageFinished` + `evaluateJavascript`：照片墙的 Pinia store 在模块初始化时**同步**读 localStorage（`apps/photo-wall/src/store/store.ts`），晚一拍就来不及了。需 `androidx.webkit`（已加，`libs.versions.toml` 的 `webkit = 1.12.1`），WebView < 83 走 `evaluateJavascript` + `reload()` 降级。
    - **只对 `AuthBridge.FIRST_PARTY_ORIGINS`（`hanphone.cn` / `www.hanphone.cn`）生效**。项目页会打开任意外链，加白名单前想清楚：进去的域名就等于拿到用户 token。
    - App 未登录时脚本是**删除**这三个键（不是跳过）——否则用户在照片墙里单独登录过、之后又在 App 退出，照片墙会一直带着旧 token。
    - 登出入口在 `ProfileScreen` 的「退出」：`clearAuth()` + `TokenStore.clear()` + **`AuthBridge.clearWebStorage()`**。用 `WebStorage.deleteAllData()` 而不是 `evaluateJavascript("localStorage.clear()")`：后者要求 WebView 实例存活，而登出时页面往往已销毁；`WebStorage` 也不会误删 Cache Storage（Service Worker 资源缓存）。
    - **历史坑（已修，别再踩）**：早期没有注入，但照片墙却显示「已登录」，看起来像注入已经存在。真相是照片墙**自带的登录页**在 WebView 里被用过一次，`domStorageEnabled = true` 让 localStorage 按 origin 持久留在 App 数据目录里。**`domStorageEnabled=true` 意味着 WebView 里的状态会跨会话存活**，排查「为什么它记得我」时先想到这条。
    - 注入的 `userInfo` 需要 `id` / `type` / `username` / `nickname` / `avatar` 五个字段。其中 `username`（登录名，非昵称）App 原本**没存**——为此给 `AuthData` 加了 `username` 字段并落到 DataStore，登录/注册/改资料三处都要传。漏了会导致照片墙管理页按登录名定位不到当前用户。
    - ⚠️ **别踩这个顺序坑**：`context.auth.collectAsState(initial = AuthData())` 的 `initial` 必须写成 **`null`**，不能用 `AuthData()` 兜底。否则首帧 `currentAuth` 是空的 → 注入脚本按「未登录」生成（删除三个键）→ 紧接着 `loadUrl` 加载 → **页面带着清除登录态的脚本加载完成，App 明明已登录但照片墙显示未登录**，要进第二次才对。正确写法：用 `null` 表示「还没读到」，把注入和加载都 gate 在 `authResolved` 上，且注入的 `LaunchedEffect` 必须声明在加载的**前面**（Compose 按声明顺序启动，`install()` 又是同步调用）。同理**不要在 `AndroidView` 的 factory 里注入**——那里执行时 DataStore 大概率还没吐值。

16. **Android WebView 里 CSS 视口单位（`vh`/`dvh`/`svh`/`lvh`）会被算成 0（重大，真机实测）**：WebView 首次布局高度为 0，之后尺寸变化不会重算这些单位，但 `window.innerHeight` / `visualViewport.height` 是正确的（684）。后果：照片墙侧边栏 `height: 100vh` → 高度 0、**完全不可见**；三种视图容器 `min-height: 100vh` → 加载中（还没有照片）时背景层撑不开、下方露白。**不要在 App 内的 WebView 页面依赖 `vh`**。修复：`apps/photo-wall/src/main.ts` 用 `window.innerHeight` 写入 `--app-vh`（并在 resize/orientationchange/rAF 时重设），CSS 里 `100vh` 一律写成 `var(--app-vh, 100vh)`（普通浏览器没有这个 bug，走回退值）。排查「某个层高度不对/不可见」先量 `getComputedStyle` 与 `getBoundingClientRect`。

17. **Kotlin 块注释会嵌套：KDoc 里写 `/admin/**` 直接把注释开成两层**（2026-11 实测）。
    注释里出现 `/*`（例如路径通配 `admin/**`）会开启一个嵌套注释，原本的 `*/` 只关掉内层，
    于是整份文件报 `Syntax error: Unclosed comment`，真正的报错位置在文件末尾、很难定位。
    写通配路径改成 `/admin/` 或用代码块包起来。

18. **`var xxx` + `fun setXxx()` 的 JVM 签名冲突**（`setXxx(Boolean)V` 与属性 setter 撞车）：
    布尔开关命名用 `updatePublished` / `updateCommentabled`，不要 `setPublished`。

19. **后台博客更新必须回传完整状态**：`updateBlog` 用「忽略 null 复制」，但
    `published/recommend/commentabled/shareStatement` 是原始 `boolean`，不传会被写成 false；
    `tags` 不传会被清空。App 的 `AdminRepo.blogPayload()` 统一带上这些字段。

20. **随笔新建是两步**：`POST /admin/essay` 不读 `published`（默认 false），创建成功后要再调
    `/admin/essays/published`；修改随笔不会改变发布状态（正是要的行为）。

21. **博客正文改了，网页详情页不会立即变**：`app/(main)/blog/[id]` 已补 `revalidate = 300`（ISR），保存后通常 5 分钟内自动更新；客户端编辑器只提示「保存后网页通常 5 分钟内生效」，**不要再写「需重新构建部署 web 前端」**。

22. **管理接口 401/400 的错误文案**：token 过期时 `/admin/**` 返回 400（不是 401），
    直接 `e.message` 会弹 "HTTP 400"。统一用 `util/Errors.kt` 的 `adminMessage()`。

23. **Retrofit + Kotlin `Map<String, Any?>` 参数必须加 `@JvmSuppressWildcards`（2026-11 真机实测，最坑的一条）**：
    不加时 Kotlin 会生成 `Map<String, ?>`，Retrofit 在**首次调用**该方法时抛
    `IllegalArgumentException: Parameter type must not include a type variable or wildcard`。
    编译期完全看不出来，且异常发生在 `viewModelScope.launch` 里 → **App 直接 FATAL 闪退**。
    当时 `BlogApi` 的点赞/评论/留言/注册/改资料/随笔点赞 6 个接口全是这个形状，
    等于「点赞即闪退」。新加任何 `@Body Map<String, Any?>` 一律写
    `@Body body: Map<String, @JvmSuppressWildcards Any?>`（AdminApi 已全部照此处理）。

24. **Moshi 不支持 `java.lang.Void`**：`ApiResult<Void?>` 会抛
    `Unable to create converter for ...<java.lang.Void>`。无返回体的接口统一用 `ApiResult<Any?>`。

25. **富文本编辑 Markdown 必须有「载入基准」**：richeditor 的 `setMarkdown → toMarkdown`
    往返有损（表格被压平成文本、代码围栏丢失）。博客编辑页记录了载入时的 `toMarkdown()` 快照，
    保存时只有当前值 ≠ 快照才回写正文——否则用户只改个标题，正文就被静默改坏。
    真机验证：源码模式保存后正文 5394 字原样不变；富文本模式不改动直接保存也原样不变。

26. **启动时检查 JWT 的 `exp`**（`util/Jwt.kt`）：后端只对 admin 路径与聊天接口校验 token，
    公开接口完全不看，所以过期后 App 仍显示「已登录」，直到点进管理中心才 400/401，
    表现成「列表空白」。启动时解 payload 判断一次，过期直接退回未登录。

27. **Moshi 自定义 Date 适配器必须放行 JSON `null`（重大，热点聚合真机暴露）**：`ApiClient.BlogDateAdapter.fromJson` 原来只判 `NUMBER`，否则走 `reader.nextString()`；遇到**显式 `null`**（热点聚合的 `publishedAt` / `releaseDate` / 总览 `topItems` 里的 hf 项）会在 NULL token 上抛 `JsonDataException`。由于所有接口都被 `runCatching` 包裹，异常被**静默吞掉** → 表现为「整包数据凭空消失」（HF 趋势 0 条、总览信息行不渲染、text/agent 等模态榜单为空），**既不崩溃也无日志**，极难排查。已在适配器开头判 `JsonReader.Token.NULL` 返回 null。教训：自定义 Moshi 适配器要么自己 `nullSafe()`，要么显式处理 NULL；**解析失败一定要留日志**，别让 `runCatching` 无声吞掉。
    - 连带坑：**缓存了「部分成功」的结果时，不能用 `isEmpty()` 判断已加载**。上一版只解析成功部分模态并落盘 `hot_leaderboards.json`，重进页面 `leaderboards` 非空 → 跳过重拉，缺失模态永远空。已改为「缺哪个补哪个」（`size < MODALITIES.size` 就重拉，且新结果**合并**进旧 map，失败模态保留旧数据）。

28. **Vico 3 坐标轴 `CartesianValueFormatter` 不能返回空串（真机闪退，2026-11）**：
    切「月度趋势 → 评论数」时 FATAL：`IllegalStateException: CartesianValueFormatter.format returned a blank string`。
    当时格式化器是 `labels.getOrNull(value.toInt())?.… ?: ""`——评论只有两三个月，Vico 的
    `ItemPlacer` 会以负偏移/超出末位的 x 做宽度测量，索引越界就返回空串，Vico 直接抛异常。
    **格式化器必须永远返回非空文本**（用 `YearMonth` 基准按 x 递推「N月」，最差兜底 `"—"`）；
    另可用 `HorizontalAxis.ItemPlacer.aligned()` 控制刻度，但不要靠返回空串来隐藏标签。

29. **Vico 默认主题是黑字（黑夜模式坐标轴看不清）**：不包 `ProvideVicoTheme` 时 `VicoTheme()` 的
    `textColor` / `lineColor` 是黑色，暗色主题下横纵轴标签几乎不可见。图表必须包一层
    `ProvideVicoTheme(rememberM3VicoTheme())`（来自 `compose-m3`），颜色自动取 `MaterialTheme.colorScheme`
    （文字 `onBackground`、线条 `outline`），并随主题切换即时重算。

30. **月度趋势必须补齐连续月份，且 Vico 自带的横向滚动在嵌套竖向滚动里不生效（2026-11 真机）**：
    - 后端按「有数据的月份」返回（评论可能只有 1/2/6/7 月）。直接按数组下标画图会把它们画成等距，
      看起来像连续增长——用户明确反馈「误导性很强」。现改为 **最早数据月 → 本月** 的连续序列、缺失月补 0
      （最多 24 个月），默认显示近 7 个月，可左右滑动/「‹ 更早 / 更近 ›」翻月，横轴始终连续。
    - `CartesianChartHost` 的 `scrollState`（`rememberVicoScrollState`）放在 `Column.verticalScroll` 里
      拖拽**没有反应**（试过 `Zoom.x` + `Scroll.Absolute.End`，真机滑不动）。做法：图表只渲染一个
      7 个月的切片，外层用 `Box` 覆盖层 `pointerInput { detectHorizontalDragGestures }` 自己翻月，
      并在覆盖层上 `change.consume()`；**一次手势只翻一个月**（800px 滑动会连发多个 drag 事件，
      不设 `shifted` 标记会连翻 6 个月）。覆盖层不消费竖向事件，页面竖向滚动不受影响。
    - **指标切换与首屏加载的竞态**：首屏 `refresh()` 里的月度请求可能比用户切换指标的请求更晚返回，
      把「评论数」标签下的数据覆盖回「阅读量」。`AdminDashboardViewModel.requestMonthly()` 用
      `monthlyJob?.cancel()` + 响应时校验 `requested == metric`，只认最后一次。

31. **状态栏 / 导航栏图标明暗要跟随 App 主题，不是系统深色模式（2026-11 用户反馈「看不见手机时间」）**：
    `enableEdgeToEdge()` 的默认 `SystemBarStyle.auto` 用 **系统 uiMode** 决定
    `isAppearanceLightStatusBars`。App 允许「手动黑夜」而系统处于浅色时，状态栏会保持深色图标，
    黑底黑字连时间都看不见。已在 `BlogAppRoot` 用 `SideEffect` +
    `WindowCompat.getInsetsController(window, view)`，按 `darkTheme` 设置
    `isAppearanceLightStatusBars` / `isAppearanceLightNavigationBars`；手动切主题即时生效。
    真机验证：系统浅色 + App 黑夜 → 白色时间；系统任意 + App 浅色 → 深色图标。

32. **第三方登录走系统浏览器 + 一次性 code，别想着内嵌或「URL 带 token」（2026-11）**：
    GitHub 授权页禁止被内嵌（反钓鱼），而且 WebView 里登完的 token 落在它自己的 localStorage，
    与 App 的 DataStore 互不相通 —— 用 WebView 做等于永远登不进 App。
    正确链路：登录页 → 系统浏览器 `…/oauth/{github,google}/authorize?state=app` → 服务端回跳
    **https 中转页** `/api/oauth/app/return?code=…` → 页面转 `hanphone://oauth/callback?code=…` →
    `POST /oauth/app/exchange` 换会话。
    **别把 302 直接打到 `hanphone://`**：夸克（本机默认浏览器，真机实测）会**静默忽略**非用户手势的
    外部 scheme 跳转，用户停在白页以为登录失败；https 中转页里用户点一下按钮才会放行
    （夸克还会弹一次「是否打开外部应用」，HyperOS 可能再拦一次「已禁止夸克启动云林有风」）。
    所以能走 **App Links** 就走 App Links：同一台机器实测，未校验时链接进浏览器，校验通过后系统直接开 App，
    完全绕开这些拦路。校验文件与指纹维护见 §3.2 / 「登录 / 注册」。
    `hanphone://` 不是系统独占（谁都能注册），所以 URL 里**只能**放一次性 code，不能放 token。
    三个配套细节：`MainActivity` 要 `launchMode="singleTop"` 才会有 `onNewIntent`
    （否则从浏览器回来会叠第二个 Activity、登录页收不掉）；同一枚 code 只兑换一次
    （服务端单次消费，重复兑换必失败，`handledOAuthCode` 去重）；登录成功后的收页由
    `OAuthLogin.lastResult` 驱动，**不要**改成监听 token 变化 —— 密码登录的 `onSuccess`
    会跟着双重 `popBackStack`。

33. **后台列表「把内容挤成一条竖杠 / 头像消失」= Row 里的非 weight 子项被量成 0dp（2026-11 用户反馈）**：
    友链页、项目页那种「左边内容 + 右边一排 TextButton/IconButton」的行，右侧固定件加起来能吃掉
    200dp 以上（`TextButton` 最小 58dp、`cancel推荐` 这种 4 字标题 ~80dp、`IconButton` 各 48dp），
    小屏（360dp 宽）上留给内容区只剩几十 dp —— 徽标文字被量成 0~几 dp、**视觉上就是一条彩色竖杠**，
    头像/名称/推荐标记也跟着缩没。两条规矩：
    - **列表行只留一个固定宽度的操作位**：操作收进 `AdminRowMenu`（`ui/admin/AdminCommon.kt` 的「⋮」菜单），
      别再铺一排 TextButton；
    - **同一行里文字与图标并存时，文字必须 `Modifier.weight(1f, fill = false)`**，否则它会把后面的
      图标/徽标吃光（公开友链页的「推荐」角标、文库页的文件名+推荐星、热点页的作者+来源标签都踩过）。
    推荐标记统一用 `AdminStarMark()`（固定 18dp 星形，不参与文字测量），别再用 `AdminBadge("推荐")`。
34. **`Modifier.verticalScroll(...).heightIn(max = ...)` 顺序反了 = 弹窗内容滚不动且被截断（2026-11 用户反馈）**：
    修饰符链最左边是外层。写成 `verticalScroll().heightIn()` 时，`heightIn` 是**滚动内容自己**的上限，
    滚动容器量到的内容高度 ≈ 420dp，以为「就这么高、不用滚」→ 视觉上正文被裁掉一截且滑不动。
    正确写法 `Modifier.heightIn(max = X).verticalScroll(rememberScrollState())`：heightIn 当视口、
    verticalScroll 在内给内容无限高度。N 处一起修：设置页「发现新版本」弹窗、编辑资料弹窗；
    其余弹窗（标签/分类表单、后台删除二次确认）补了 `verticalScroll`，键盘顶起来也不会裁掉输入框。
    上限用屏幕高度算（`minOf(480.dp, screenHeightDp * 0.62f)`），矮屏也不会顶到按钮。

35. **通知/收藏接口的 JSON 可空字段别写成非空（2026-11）**：服务端 `NotificationVO.actorName/excerpt`、
    `BookmarkItem.subtitle` 在匿名/空内容时可能是 JSON `null`。Moshi + `KotlinJsonAdapterFactory` 遇到
    「非空 Kotlin 字段 + 显式 null」会抛 `JsonDataException`，表现为整个列表页空白。模型里一律用
    `String? = null`，UI 再 `?: "有人"` / `?: ""` 兜底。`createTime/createdAt` 是 Date（毫秒或字符串），
    用全局 `BlogDateAdapter` 解析。
36. **深链解析必须用 `java.net.URI`，不能用 `android.net.Uri`（2026-11）**：本地 JVM 单测里
    `android.net.Uri.parse` 是 stub，会直接抛 `Method parse not mocked`。`util/DeepLink.kt` 的
    `parse(raw: String?)` 保持纯函数；`MainActivity` 只传 `intent.data?.toString()`。
37. **App Links 只注册 `hanphone.cn`**：`web/middleware.ts` 会把所有非 `PRIMARY_DOMAIN` 的 host 301 到
    `hanphone.cn`，注册 `www` 会导致校验失败。`assetlinks.json` 是域名级文件，新增 `/blog`、`/essays`、
    `/docs` 路径不需要改它。验证：`adb shell pm get-app-links com.hanphone.blog`，改签名后要
    `pm verify-app-links --re-verify`。`/essays` 的 id 在 fragment（`#123`），解析时同时看 path 与 fragment。
38. **收藏态是进程级单例 `BookmarkStore`**：登录后由 `BlogAppRoot` 的 `LaunchedEffect(token)` 调
    `refresh()`，退出登录 `clear()`；页面只 `collectAsState()` 读 keys，不要每页各拉一次 `/bookmarks/status`
    （会 N+1）。新增收藏入口时用 `BookmarkStore.id(TYPE, key)` 拼 key，别各写一份格式。

39. **WebView 里 `vh`/`dvh` 恒为 0（后台页白屏的根因，比坑 16 更彻底，2026-11 实测）**：
    同一台机器实测 `window.innerHeight = 772`，但 `100vh`、`80vh`、`100dvh` 全部算成 **0**（只有 `100%` 正常）。
    后台个人中心外层是 `h-screen` + `overflow-hidden` → 高度 0、整页裁掉：DOM 与文字颜色都正常，
    Chrome 自己的截图也是空白，很容易误判成「登录态没注入」。同理头像弹窗 `max-h-[80vh]` 变 0，只剩标题和按钮。
    本项目页面不能改（约束只改 android/），解法在 `core/WebViewFixes.kt`：文档就绪后遍历**同源样式表**，
    把声明值里的 `vh/dvh/svh/lvh` 按 `innerHeight` 换算成 px 写回（记录原值，旋转/resize 重算），只对第一方 origin 生效。
    不要用「只覆盖 `.h-screen`」那种单类补丁——弹窗的 `max-h-[*]` 还是会坏。
40. **React/Next 后台页走 WebView 的登录态与上传（2026-11 实测通过）**：
    - 网页存 token/expire 用的是 `JSON.stringify(...)`（localStorage 里的值**本身带双引号**），读时 `JSON.parse`。
      注入脚本必须把值再 JSON 编码一层（`JSONObject.quote(JSONObject.quote(v))`），否则裸值让 UserContext 抛
      `Unexpected non-whitespace character after JSON at position 4` → 显示未登录/白屏。
    - `userInfo` 存的是**对象 JSON 原文**（`{"id":...}`，不要再包引号），且要带 `email`：
      后台个人中心会把 `userInfo.email` 回填表单，缺失时点「保存修改」会把邮箱清空（服务端 updateUser 对空串照写）。
    - `expire` 从 JWT 的 `exp` 生成 ISO-8601（`Jwt.expireIso`），缺失会被 `isTokenExpired` 判为过期。
    - `<input type=file>`（头像/作品图上传）必须在 `WebChromeClient.onShowFileChooser` 接住并转给系统选择器，
      否则点击「选择图片」毫无反应；`ActivityResultContracts.StartActivityForResult` + `FileChooserParams.parseResult`。
    - 局限：网页的 refresh 走 HttpOnly Cookie（App 没有），access 30 分钟后页面内请求会 401 并跳 `/login`；
      App 自己的 token 刷新不会自动重载已打开的 WebView，需要退出重进该页。
41. **`launchSingleTop = true` 对「同 destination、不同参数」不会入栈（2026-11 实测）**：
    相关推荐 `navigate("article/$id") { launchSingleTop = true }` 点了没反应（当前就在 `article/{blogId}`）。
    同 destination 的跳转不要加 `launchSingleTop`，否则参数换了也被当成「已在栈顶」。
42. **友链申请（`POST /friendLinks/apply`）的两个约束**：免登录但 `@Idempotent`，`X-Request-Id` **失败重试必须复用、
    成功后才换新**；文本粘贴模式（`applyText` 非空）时服务端不校验 name/url，App 也不该强制。后台解析原文时
    `applyText` 要随编辑一起回传，否则改一次资料就把申请原文弄丢。

43. **`personal_info` 的自增序列与 Hibernate 缓存（2026-11 真机 + 生产日志定位）**：
    后台个人中心「新增」一直 500，日志是 `duplicate key value violates unique constraint "personal_info_pkey"`，
    Detail 里的 id 是 5、6 这种小数字。原因有两层：
    - 表被手工导入/迁移过，`max(id)=57`，但自增序列还在 11；
    - Hibernate 6 对 `@GeneratedValue` 用**池化序列**（一次 `nextval` 预留一批 id 放内存），
      所以只 `setval` 数据库不会立刻生效——应用内存里那批 1..50 仍会继续发，直到耗尽才重新取。
      该服务以 root 运行、我们无权重启时，可以连续调用新增接口把缓存批次消耗掉（失败请求也消耗 id），
      越过现存 max(id) 后即成功；随后再 `setval` 到 `max(id)` 保证重启后仍正确。
    - 修复语句：`select setval('personal_info_id_seq', (select max(id) from personal_info));`
      （identity 列用的是 `personal_info_id_seq`；另有一个同名 `personal_info_seq`，别只改它）。
    以后遇到「某个新增接口突然 500、其他增删改都正常」，先查该表序列与 `max(id)`。
44. **`PersonInfo` 的 name/rank 在库里可为 null**：模型写成非空 `String`/`Long` 会让 Moshi 在
    `KotlinJsonAdapterFactory` 下抛 `JsonDataException`，整个列表变空（坑 35 的又一例）。
    已按可空建模，UI 用 `orEmpty()` / `?: 0` 兜底。

45. **网易云 CDN 会拒绝播放器默认 UA（403）**：`MediaPlayer.setDataSource(url)` 发出的
    `stagefright/1.2 (Linux;Android …)` 会被 `*.music.126.net` 直接 403，表现为 `NuCachedSource2: source
    returned error -1`、`prepareAsync` 永不回调、页面一直转圈。修复：用
    `setDataSource(context, Uri.parse(url), mapOf("User-Agent" to <Chrome UA>, "Referer" to "https://music.163.com/"))`。
    现已换成 ExoPlayer：同一套伪装放在 `DefaultHttpDataSource.Factory().setDefaultRequestProperties(...)`，
    由 `MusicPlaybackService` 包进 `DefaultDataSource`/`ResolvingDataSource`——**必须加在数据源层**，
    只在界面里加请求头对后台播放和自动下一首无效。
    排查方法：`curl -A "stagefright/1.2 …" <音频地址>` 对比 `-A "Mozilla/5.0 …"` 的状态码。

46. **后台播放（前台服务 + MediaSession）的四个必踩点（2026-11 真机实测）**：
    1. **权限/清单**：`FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_MEDIA_PLAYBACK` + `WAKE_LOCK`；
       service 必须 `android:foregroundServiceType="mediaPlayback"`、`android:exported="true"` 且带
       `<intent-filter><action android:name="androidx.media3.session.MediaSessionService"/></intent-filter>`，
       否则耳机/车机按键连不上、Android 14+ 起前台服务直接崩。
    2. **队列地址别写死成签名 URL**：网易云地址会过期。MediaItem 用自定义 scheme，服务里用
       `ResolvingDataSource` 在 `open` 前按 id 请求 BFF 换地址（带短缓存）；
       否则「划掉任务后自动下一首」拿到的是过期地址，表现为突然报错停止。
    3. **`onAddMediaItems` 必须放行自定义 URI**：默认实现只认可直接播放的地址，会把整张歌单丢掉
       （表现为 `setMediaItems` 之后队列为空）。在 `MediaSession.Callback` 里返回原列表。
    4. **单曲循环下 `seekToNext/Previous` 不会跨曲**：`BasePlayer.getRepeatModeForNavigation()` 把
       `REPEAT_MODE_ONE` 当 `REPEAT_MODE_OFF` —— 末尾按「下一首」无事发生。手动加「没有下一首就回第 0 首 /
       没有上一首就回最后一首」的兜底（见 `MusicViewModel.next/prev`）。
    另：Android 13+ 拒绝 `POST_NOTIFICATIONS` 时仍能后台播，只是没有通知栏控制条；通知渠道用
    `music_playback`（IMPORTANCE_LOW、无声、无角标）。「划掉任务是否继续播」由
    `MediaSessionService.onTaskRemoved` 默认行为决定（播放中继续，其余 `pauseAllPlayersAndStopSelf`），
    **不要**再自己 override 成 `stopSelf`。暂停/停止后通知与前台服务保留约 10 分钟
    （`DEFAULT_FOREGROUND_SERVICE_TIMEOUT_MS = 600000`）供恢复，之后自动结束；暂停时划掉通知即
    `COMMAND_STOP`，服务随之结束。

47. **「连点下一首导致播放失败」的两个真凶（2026-11 压测定位）**：
    1. **`type=song` 的 `br` 是小数**（`320.004`，偶尔正好 `320`）：`MusicSongUrl.br` 写成 `Int?`
       会让 Moshi 抛 `JsonDataException: Expected an int but was 320.004 at path $.br`，解析整包失败 →
       报「音频播放失败」。**改成 `Double?`**，回归用例 `MusicSongUrlJsonTest`。
       排查口诀：先看 `logcat` 里的 `音乐地址解析失败：<id>` 后跟的异常类型；连点只是更容易撞上坏数据，
       不是「切太快」本身。
    2. **连点会打出请求风暴**：每切一首都会触发一次 `type=song`（实测连点 15 次 = 16 个 song 请求 +
       30 个 lrc 请求），上游被打成限流/偶发 `url:null`，最后一首就失败。已在
       `MusicPlaybackService.resolveSongUrl` 加 **250ms 静置**（被切走的曲目会在 `cancelLoad()` 的
       interrupt 里结束，根本不发请求）+ 失败重试 2 次（响应类型错误不重试），歌词在 VM 里 300ms 去抖。
       修后同样连点 15 次只有 2 个 song + 2 个 lrc 请求；压测 5 轮 ×15 次全 PLAYING、0 失败。

## 8. 路线图

- ✅ **已发布（v1.0 – v1.4.0）**：4 Tab 信息架构、登录/注册/第三方登录/长期登录、点赞评论、
  随笔朋友圈+回复、搜索、归档并入首页、消息 Hub、留言板、友链、设置、双主题+自定义背景、骨架屏、
  三层缓存、Paging 3、项目/文库/热点、站内通知/收藏/深链、应用内更新、启动检查更新、用户管理、
  头像刷新、退出登录收进设置页。
- ✅ **v1.4.0（versionCode 34）**：图片输入统一为「相册上传 + 手填 URL」双模式——博客封面与正文插图、
  分类图、项目封面、友链头像/截图、关于页配图、各处头像、随笔外链附件、自定义背景 URL；
  以及申请友链、后台友链原文解析、忘记密码、登录设备、相关推荐、搜索类型筛选；隐私政策/服务条款、
  音乐库（原生播放器、进度气泡、倍速）改原生；后台文件管理与个人中心改原生；操作栏按钮去重。
- ⏭ 待办：R8（需补 Moshi 反射 proguard）；私信 AI（toAi）；首页分页改 Paging 3。

## 10. 关键技术决策（本次重构后）

1. **DI**：Hilt（@HiltAndroidApp/@AndroidEntryPoint/@HiltViewModel）；详情页 id 走 `SavedStateHandle["blogId"/"essayId"]`，不再手写 factory/key。
2. **JSON**：Moshi + KotlinJsonAdapterFactory（非空字段缺失直接抛错，替代 Gson 的静默塞 null）；Date 兼容适配器在 `ApiClient.BlogDateAdapter`（毫秒数字/ISO/普通日期）；模型注解用 `@Json(name=...)`（原 Gson @SerializedName 已迁移）。
3. **分页**：随笔列表用 Paging 3（`EssayPagingSource`，key=1 起始页码，`paging-compose` 的 collectAsLazyPagingItems + itemKey + loadState 驱动骨架/页脚/重试）。**冷启动缓存**：第一页成功即写 `MemoryCache.essayMoments` + `ContentStore.writeEssayFirstPage`，进入列表页时 Paging 首屏未到前先用缓存秒显（`EssayListViewModel.coldFeed`），数据到达后键一致无缝替换——不再进场闪骨架屏。
4. **缓存层扩展（加载体验专项）**：ContentStore 新增 types/tags/archive、essay_comments_{id}、article_{id}(+_comments)、essay_{id}、doc_{hash}(文库 MD/HTML 原文 24h TTL)、enrich_attempts(友链补全节流)，均并入数据管理分项清除；MemoryCache 新增 homeTypes/homeTags/archiveBlogs + 搜索结果缓存(5min/同词去重)。消息页私信历史与管理员用户列表状态迁入 ChatSocket 单例（REST 私信 30s/用户列表 60s 节流，Tab 切换/进出会话不再重建丢态、不重复拉）。首页 selectedYear 入 VM、loadLatest generation 防筛选竞态；搜索输入即搜+350ms 防抖（对齐 web）；留言板发送后本地回显 addMessageLocal（对齐 web ADD_MESSAGE）；文章/随笔详情正文+评论与文库原文落盘冷启动秒显。
5. **Markdown**：mikepenz/multiplatform-markdown-renderer 0.31.0（m3 + coil2 + **code 高亮模块**）。`Markdown.kt` 只是薄封装：预处理（HTML 实体解码 + 相对 URL 绝对化）→ `Markdown(...)`。代码高亮 = `markdownComponents(codeFence/codeBlock → MarkdownHighlightedCodeFence/Block)`，Atom 主题随深浅色（`surface.luminance()` 判断）；表格列宽 `markdownDimens(tableCellWidth = 220.dp)` 让宽表自动进入横向滚动（库内建，列少时会 fillMaxWidth 不滚）。typography 必须覆盖：库默认 h1=displayLarge(57sp) 巨大，已按 web blog.css 收敛为 26/22/19/17sp。
6. **文章详情导航**：正文按块级切分渲染（`splitMarkdownBlocks`），标题块 itemIndex 即锚点；TOC 入口 = 详情页右下角 SmallFloatingActionButton → ModalBottomSheet 列表 → `animateScrollToItem(blockIndex + 1)`（+1 跳过头部 item）。顶部 LinearProgressIndicator 显示阅读进度（firstVisibleItemIndex 占比）。
7. **部署 hanphone-chat**：本机 `ssh blog` 免密（公钥已装）；源码在仓库 **`chat-server/`**（原 `~/server_chat/src`），pm2 进程名 `hanphone-chat-server`（跑 dist，改完需 `pnpm --filter chat-server build` 再 `pm2 restart hanphone-chat-server`）。协议变更先看仓库 **`docs/chat/android-protocol.md`**。

## 9. 给新 AI 的规矩（Rulebook）

1. **先读网页再动手**：任何接口/交互先看 `web/` 与 `hanphone-chat/` 的代码，按网站行为实现。
2. **逐条解析需求**：用户说“面板从上往下”先确认是“弹出方向”还是“内部排列”，再动手；不确定就问。
3. **保持既有规范**：双主题/非卡片化筛选/朋友圈随笔/紧凑控件/网站图标 —— 别“顺手美化”成别的风格。
4. **安全第一**：所有网络调用 try/catch；聊天连接钩子保留；分页/认证参数查第 3 节表。
5. **改完必验**：构建→装机→uiautomator→崩溃检查，一条不能少。
6. **聊天心跳**：服务端 60s 无 `heartbeat` 事件强制断连（Web 端 25s 发一次）——App 端 `ChatSocket.startHeartbeat()` 已实现，**连接成功后必须启动心跳**，否则约 1 分钟必掉线（表现为"连接失败/历史消息加载失败"循环）。
7. **401 拦截器**：`ApiClient` 401 清登录态仅对博客 API 生效；`chat-api`（独立服务，鉴权失败原因不同）的 401 **不能**清 `TokenStore`，否则聊天偶发失败会把用户登出。
8. **UI 组件尺寸**：M3 `OutlinedTextField` 最小 56dp、`Button` 最小 40dp，不要强制更小（label 会被挤压）；小字标签用 `labelSmall`（自带 16sp 行高），只改 `fontSize` 会继承 bodyLarge 的 26sp 行高导致间距过大。聊天输入栏用 `BasicTextField` 胶囊（44dp）。
9. **加载体验**：新页面首载用骨架屏（`ui/components/Skeleton.kt`，勿用全屏转圈）；列表/详情返回秒显靠 `MemoryCache` + 静默刷新；"我的"页支持下拉刷新。
9a. **长按选择文字**：正文/评论/留言等可读文本统一包 `SelectionContainer`（博客正文按块、随笔正文、评论/留言内容）；「点内容=回复」的评论/留言内容用 `Modifier.pointerInput { detectTapGestures { ... } }` 与 `SelectionContainer` 共存（点=动作、长按=复制）。
13. **网页版文库能看、App WebView 白屏**：文件服务（admin-file，file.hanphone.cn）对所有文件响应带 `Content-Disposition: attachment`——WebView 直接 `loadUrl` 会把页面当**下载**，主框架 200 后立刻跳 `about:blank` 白屏（`onPageStarted` 不触发、子资源不加载、无 onReceivedError）。**修复：先 fetch 文件文本再用 `loadDataWithBaseURL(baseUrl=文件目录, html, "text/html","utf-8",null)` 渲染**（网页版 docLoader 也是 fetch 字节渲染，不是直接导航）。文库 .md 预览同理会 fetch 文本。判断「附件下载 vs 页面」看响应头 `content-disposition`。
14. **Toast 原则**：非必要不弹。成功且 UI 已有可见反馈（列表插入新条目、点赞数字变化、头像预览更新）一律不弹；失败、表单校验、登录态提示才弹。聊天 socket 的连接失败走 ReconnectBanner，不发 toast。
15. **软键盘适配（重要，勿用裸 imePadding）**：Manifest 里 MainActivity `android:windowSoftInputMode="adjustResize"`。Scaffold 已按系统 insets 预留底部导航栏空间，若对底部输入再直接 `imePadding()` 会「双抬升」——键盘上方出现整段导航栏高的空白（曾出现 ~1200px 缝隙）。统一改为 `imeLiftAboveKeyboard()`（`ui/components/Common.kt`，= `(IME − 导航栏) 内边距` 差值，键盘弹出时恰好贴齐键盘顶），覆盖场景：
   - 文章评论 / 留言板底部输入条（`CommentInputBar`）
   - 随笔列表容器（`Box(...imeLiftAboveKeyboard())`，内嵌评论胶囊输入不被键盘遮挡）
   - 聊天会话页 `Column`（主 Tab，键盘弹出时底部导航栏自动隐藏——`App.kt` 里 `imeVisible` 判断 `WindowInsets.ime`，避免主 Tab 底栏占位挡住输入；消息 Hub 的**聊天室**与**私信**两个输入栏都要加）
   - 登录/注册表单容器（垂直居中表单上移）
   验证：`adb shell dumpsys window displays | grep 'type=ime'` 可查键盘顶位置，配合截图像素核对输入条是否贴齐。

16. **下拉刷新统一走 `ui/components/PullRefresh.kt`（2026-11）**：页面侧只写 `PullRefresh(vm) { 内容 }`，不再各自 import M3 的 `PullToRefreshBox`。VM 实现 `PullRefreshHost`（`refreshing` + `refresh()`）；后台页面用 `AdminScaffold(refreshable = vm)` 一行接入；Paging / 本地状态页用 `PullRefresh(refreshing, onRefresh)` 重载。
   - **`refresh()` 必须重拉该页全部服务端数据**，不能只刷统计：曾因「我的」下拉只刷站点统计、不重拉 `/user/current`，换了头像刷新也看不到；资料返回后还要同步 `TokenStore` + DataStore，否则冷启动/其他页面仍用登录时的旧值。
   - 详情页（文章/随笔）下拉重拉正文 + 评论；搜索页下拉作废 5 分钟结果缓存后强制重搜（走顶部指示器，不闪骨架屏）；文库 MD 预览下拉跳过 24h 磁盘缓存。
   - 聊天页**不加**：消息由 socket 实时推送、列表还会自动滚到底，下拉手势与阅读历史冲突；断线有重连入口。

17. **后台列表/表单统一模板（2026-11）**：列表 VM 继承 `AdminListViewModel<T>`（`ui/admin/AdminListViewModel.kt`），只实现 `fetchPage()` 并在 init 末尾 `start()`；分页、下拉刷新、搜索防抖、错误提示由基类统一。页面侧用 `AdminListBody`（简单行）/ `AdminListFrame`（复杂行）收掉「骨架/空态/列表」三态，表单弹窗用 `AdminFormDialog`（标题 + 可滚动字段区 + 保存/取消）。新增后台页面照这个结构写，不要再抄 `items/loading/loadingMore/message` 五件套。

18. **提示与后台写操作统一（2026-11）**：页面轻提示用 `rememberToast()`（`ui/components/Toast.kt`），VM 一次性消息用 `ToastMessage(vm.message, vm::consumeMessage)`，不再每页写 `fun toast(...)` / `LaunchedMessage`。后台写操作统一 `adminOp(fallback) { repo.xxx() }`（`ui/admin/AdminCall.kt`）：成功返回 null、失败返回可直接提示的文案，页面只判 `err == null`，接口 message / HTTP 异常映射都收在一处。

19. **表单校验与口令协议的位置（2026-11 / 2026-12）**：邮箱/昵称/密码规则统一在 `util/Validation.kt`（`emailError/nicknameError/passwordError`，返回 null 表示通过），页面不再自带正则；口令统一由 Repository 层附带 `password` 明文 + `passwordMd5` 标记（`BlogRepository`、`AdminRepository.resetUserPassword`），UI 不手工拼 md5。
20. **列表三级缓存用 `CachedList`（2026-11）**：`data/cache/CachedList.kt` 收口「冷启动 seed（内存→磁盘→回填）」与「网络结果 store（内存+落盘）」，首页/项目/文库/友链/留言板已接入；网络请求与筛选仍留在各自 VM。

21. **登录态单一入口 `TokenStore`（2026-11）**：内存与 DataStore 只通过 `SessionSnapshot` 同步——`apply()`（登录/资料更新，自动落盘）、`restore()`（启动恢复）、`updateTokens()`（静默续期）；`persistSnapshot` 由 `BlogApplication` 注入。`SessionSnapshot` 含 `username`，改资料不再手工拼 `AuthData`（之前那里漏了 `refreshToken`，保存资料会把长期登录清掉）。新增登录入口/资料写入一律走 TokenStore，不要直接 `saveAuth`。
