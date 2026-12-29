# 系统架构

> 模块职责与端口速查见 [module.md](../module.md)；开发硬规则与踩坑见 [AGENTS.md](../AGENTS.md)；认证细节见 [auth/README.md](auth/README.md)；聊天/通话协议见 [chat/android-protocol.md](chat/android-protocol.md)。

## 1. 总览

```text
 Web (Next.js)        Android 原生        Flutter 多端        Chat Web
      │                    │                   │                 │
      └──────────────┬─────┴─────────┬─────────┴─────────────────┘
                     │               │
                nginx (hanphone.cn)  │
       ┌─────────────┼───────────────┼─────────────┬───────────────┐
       │             │               │             │               │
   /  + /admin   /api/*        /next-api/*    /chat-api/*    /judge-api/*
   web :3000     server :8090      │         chat-server :4010  judge-server :5051
       │             │         BFF/公式等         │               │
       │             ├── PostgreSQL              ├── PostgreSQL  └── go-judge :5050
       │             ├── Redis                   ├── FCM
       │             └── Caffeine                └── coturn (TURN)
       │
       └── rewrites: /games/*, /atlas/* (nginx alias), /chat/* (nginx), /mcp → mcp-server :4002

  文件与媒体：admin-file :4000 → https://file.hanphone.cn（上传 / 缩略图 / 视频转码 / 文库渲染）
```

- **Web 主站**：Next.js 15 App Router，公开页面 + `/admin` 后台 + 同源 BFF `/next-api/*`。
- **主后端**：Spring Boot 3.2（端口 8090），对外 API 域 `https://api.hanphone.cn`（`/api/**` 仅作旧客户端兼容反代）；管理接口 `/admin/**` 由 JWT 拦截器保护。
- **客户端**：`android/` 原生与 `flutter/` 多端并存，独立包名与版本线；均直连 `https://api.hanphone.cn`、`/chat-api` 与 `https://file.hanphone.cn`。
- **独立服务**：`chat-server`（聊天/私信/通话信令/推送）、`admin-file`（文件/媒体/文档渲染）、`judge-server`（代码评测）、`mcp-server`（外部 Agent 接口）、`photo-wall-server`（照片墙）。
- **基础设施**：PostgreSQL（业务主库，另有 judge/photo-wall 独立库）、Redis（限流/验证码/会话辅助）、Caffeine（热点公开读本地缓存）、coturn（WebRTC TURN 中继）。

## 2. 主要数据流

### 博客阅读与发布
1. 列表/详情由 Next.js 服务端渲染，`revalidate = 300`（ISR，必须字面量）；后台保存后最快 5 分钟自动更新。
2. 列表/首页等公开读接口由 Spring Boot 返回；标签/分类/站点统计等热读走 Caffeine（TTL 300s，写入即驱逐）。
3. 客户端（Web/Android/Flutter）统一走后端 REST，分页基准、日期解析、结果包装 `Result<T>` 在各端封装（见 `AGENTS.md`）。

### 认证与会话
- 密码协议：客户端发 `password` 明文 + `passwordMd5` 标记；服务端新口令写 Argon2id，老账号 `bcrypt(md5)` 兼容并就地升级（详见 `docs/auth/README.md` 与 AGENTS.md「口令哈希」）。
- 令牌：access JWT 30 分钟（含 `pwdv` / `sid`），refresh 90 天随机串仅存哈希、每次刷新轮换；重放旧 refresh 会吊销整个会话；改密 `password_version+1` 并吊销其余会话。
- Web：BFF 将 refresh 放 HttpOnly Cookie；Android/Flutter：本地安全存储 refresh，access 过期单飞刷新并 401 重放一次。
- 第三方登录：Web 走 GitHub 授权跳转 / Google GSI；App 走系统浏览器 + https 中转页 + `hanphone://oauth/callback` 一次性 code；桌面 SSO 复用网页登录态签发一次性 code。

### 文件与媒体
- 上传/读取走 `admin-file`（`file.hanphone.cn`）；图片上传生成 320/800/1600w WebP 缩略图，列表只加载缩略图；视频转码 + HLS（原片保留），详见 `docs/media-delivery.md`。
- 后台上传/删除由客户端带 Token 调 `admin-file`；过期 Token 返回 403，客户端 401/403 都续期；服务间调用用 `x-internal-key`。
- 文库统一阅读：服务端 `GET /api/docs/{id}/render` 输出渲染 HTML，PDF 走原文件流；Web 用 sandbox iframe，Android/Flutter 用原生阅读器或受控 WebView（不直连 `file.hanphone.cn` 原始 HTML）。
- 缓存：Android Coil `ImageCaches` 按功能分磁盘缓存 + 内存缓存 + `crossfade(180)`；Flutter 统一 `CachedNetworkImage`（内存+磁盘，按显示宽度×DPR 解码，180ms 淡入）；两端骨架屏分别走 `Skeleton.kt` 扫光与 `SkeletonPulseScope` 共享呼吸。

### 实时聊天与通话
- `chat-server` 同时提供 REST 与 Socket.IO（`/chat-api/socket.io`）：公共聊天室、私信、未读/已读、设备令牌与 FCM 推送协调。
- 聊天附件由 `chat-server` 自管（不入 `admin-file` 公开静态目录）：上传/预览/下载走 `/chat-api/api/files`，元数据在 `chat_files`，文件在 `CHAT_UPLOAD_DIR`；消息存 `kind='file'` + `meta.fileId`，旧客户端按 `content` 占位文本降级；私信需会话双方鉴权，公共房间匿名可读；单文件 ≤20MB，位图预览 webp（去 EXIF），非位图强制下载。
- 鉴权：socket 连接后 `authenticate` 裸 access（30 分钟）；客户端首次连接/重连前若过期先 `/auth/refresh`；心跳 25s，服务端 60s 无心跳断开。
- 通话：1:1 语音/视频 WebRTC P2P，信令复用 Socket.IO（`call:*`）；TURN 临时凭证由 `/chat-api/api/rtc/ice` 按用户短时效签发（HMAC-SHA1，coturn），NAT 穿透失败自动回落中继；结束后在私信写入 `kind=call` 记录；Flutter 桌面不提供发起入口。
- 离线推送：FCM 设备令牌上报到 `POST /api/devices`（博客热点广播兜底过渡到 chat-server 内部推送）与 `POST /chat-api/api/devices`（私信，仅接收方无在线 socket 时推送）。

### 热点聚合与评测
- 定时/手动采集器拉取 GitHub、Hugging Face、AI 要闻、模型榜单等信源，落 `hot_*` / `model_*` 表；公开接口 `/hot/*`（`/insight` 页面使用），后台 `/admin/hot/*` 触发采集与配置 AI 摘要。
- `judge-server` 负责题库、提交队列与结果比较，go-judge 在独立 netns/cgroup 沙箱中运行 Python 3.9；Web 端题解页调用 `/judge-api/v1/*`。

### MCP Server
- `/mcp` 无状态 Streamable HTTP；对外 Bearer 为后台生成并存储哈希的 MCP API Key，对内用 `X-Internal-Key` 调 Spring Boot `/internal/mcp/**`；只读工具走博客公开接口。

## 3. 客户端内部架构

### Android 原生（`android/`）
- 入口：`MainActivity` → `ui/App.kt`（主题、背景、全局更新/通话弹层）→ `ui/AppNav.kt`（4 Tab + 子页导航）。
- 分层：`core/`（登录态、设置、深链、WebView 修复）→ `data/`（api/model/repo/cache/chat/push/update）→ `ui/`（页面 + ViewModel + 组件）；`playback/` 独立 Media3 服务。
- 缓存：`ContentStore`（磁盘 JSON + `CachedList`）、`MemoryCache`、Coil `ImageCaches`（按功能分区）、`CacheGroup` 数据管理分项清理。

### Flutter 多端（`flutter/`）
- 入口：`lib/main.dart` → `app/app.dart`（MaterialApp.router、主题、L10nScope、背景、通话层、`SkeletonPulseScope`）→ `app/router.dart`（GoRouter + `BranchTransitionContainer` 交叉淡化 Tab）。
- 分层：`app/` → `features/`（页面 + Riverpod ViewModel）→ `data/repo` → `data/api`；平台差异只在 `core/platform/`；`ui/` 共用组件。`features/*` 之间不互相 import。
- 缓存三层：内存 → 磁盘（`DiskCache`，文件名带 `CacheGroups` 前缀）→ 网络；首页冷启动先读磁盘再静默刷新。
- 视觉/主题：`app_theme.dart` 与 Android `Color.kt` 共用同一套品牌 token；页面转场 200/150ms，主题切换 120ms，图片 `CachedNetworkImage`，具体口径见 `AGENTS.md`。

## 4. 部署拓扑

- **nginx**：`hanphone.cn` 主域名，`/api` 转 Spring Boot、`/next-api` 转 Next.js/后端、`/chat-api` 转 chat-server、`/chat/` 托管聊天 Web、`/atlas/` alias 照片墙、`/games/` 转 Next.js rewrites、`/judge-api` 转 judge-server、`/mcp` 转 mcp-server；`file.hanphone.cn` 托管 admin-file；TURN 域名 `turn.hanphone.cn` 直连不走 Cloudflare 代理。
- **真实 IP**：Cloudflare 回源时 nginx 用 `CF-Connecting-IP` 覆盖 `X-Forwarded-For`，否则按 IP 限流会退化成全站共享额度。
- **安全头**：nginx `location` 内 `add_header` 不会继承到 `try_files` 回落的 named location，兜底位置需单独配置；`file.hanphone.cn` 对 `.svg/.html/.xml` 强制附件下载。
- **进程形态**：Spring Boot（systemd/Docker）、Next.js（pm2/systemd）、`chat-server`（pm2 `hanphone-chat-server`，跑 `dist`，构建后需重启）、`judge-server` + go-judge、`mcp-server`、`admin-file`、`photo-wall-server`；各服务部署细节见对应 `DEPLOYMENT.md`。

## 5. 安全边界

- 身份只取 token（客户端忽略 body 中 `userId` 与 `x-user-id`）；管理接口统一在 `/admin/**` 拦截器后。
- 公开写接口默认按真实 IP 限流；敏感接口额外收紧，不把新接口加入「免限流白名单」。
- XSS：服务端不改写请求，输出在渲染层按上下文转义；CSP 全站零风险子集 + `/admin` Report-Only 严格策略。
- JWT 密钥四处共用（server/admin-file/chat-server/photo-wall-server），轮换必须先换密钥再吊销全部 `t_user_session`。
- 签名密钥离线保管（`~/.hanphone-keys/hanphone-release.jks`），CI 走 Secret；任何 release 构建缺 key 直接失败，禁止 debug key 签正式包。
- 详细规则与历史事故复盘以 `AGENTS.md` 和 `server/DEPLOYMENT.md` 安全基线为准。
