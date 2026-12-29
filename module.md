# 模块地图

本文只列**模块职责、入口/关键文件、对外接口、上下游依赖与硬约束**；具体命令、接口字段坑和 UI 规范以 [AGENTS.md](AGENTS.md)、各模块 README 与源码为准。

## 端口与域名速查

| 模块 | 本地端口 | 生产入口 |
| --- | --- | --- |
| `web/` Next.js | 3000 | `https://hanphone.cn/`、`/admin`、`/next-api/*`、`/chat/`、`/atlas/`、`/games/*`（由 nginx/rewrites 分发） |
| `server/` Spring Boot | 8090 | `https://api.hanphone.cn/*`（`hanphone.cn/api/*` 保留兼容反代）、`/next-api/*` 反代到后端 |
| `admin-file/` | 4000 | `https://file.hanphone.cn/*`（上传、文件与文档读取） |
| `photo-wall-server/` | 4001 | 照片墙后端 API（配合 `/atlas/` 与 `photo-wall-server` nginx 配置） |
| `mcp-server/` | 4002 | `https://hanphone.cn/mcp` |
| `chat-server/` | 4010 | `https://hanphone.cn/chat-api/*`（REST + Socket.IO） |
| `judge-server/` | 5051 | `https://hanphone.cn/judge-api/*`；内部调 go-judge `127.0.0.1:5050` |
| `go-judge` | 5050 | 仅本机/容器，Python 3.9 沙箱 |
| PostgreSQL / Redis | 5432 / 6379 | 主库；Redis 限流/会话/验证码 |

## 后端与 Web

### `server/` — Spring Boot 主后端
- **职责**：博客/随笔/文库/评论/留言/友链/项目/标签分类/用户认证/站点配置/站内通知/收藏/搜索/热点聚合/GitHub 展示数据、文件代理与文档渲染代理、MCP 内部接口。
- **入口**：`server/src/main/java/com/example/blog/`（`web/` Controller、`service/impl/`、`dao/`、`hot/`、`github/` 等）；`server/src/main/resources/application*.properties`。
- **前端接口**：`/api/**` 公开与用户接口；`/admin/**` 由 `TokenInterceptor` 保护。生产 Swagger 关闭，只有 dev 可用。
- **关键约束**：
  - `XssFilter` 只设安全响应头，不改写请求；身份只取 token，不认 body 的 `userId` / `x-user-id`。
  - 公开 POST/DELETE 默认按真实 IP 限流；nginx 必须用 `CF-Connecting-IP` 覆盖 `X-Forwarded-For`。
  - 口令：新口令 Argon2id（明文 + `passwordMd5` 协议），兼容老账号 bcrypt(md5) 并就地升级，详见 `AGENTS.md`「口令哈希」。
  - JWT 密钥与 `admin-file` / `chat-server` / `photo-wall-server` 共用，轮换必须同时吊销全部 `t_user_session`。
  - 文库渲染代理 `admin-file/lib/doc-render.js`（`GET /internal/docs/render`）。文档正文统一由服务端输出 HTML，客户端不各自解析 docx/md。

### `web/` — Next.js 主站 + 后台 + BFF
- **入口**：`web/src/app/(main)/` 公开页、`web/src/app/admin/` 后台页、`web/src/app/next-api/` BFF；`web/middleware.ts`（域名跳转、主题 Cookie、CSP 等）。
- **职责**：博客/随笔/文库/项目/友链/留言/搜索/通知/收藏/热点聚合 `/insight`、GitHub Stars `/stars` 与开源项目 `/opensource`、登录与管理后台；服务端经 `API_INTERNAL_BASE_URL` 直连后端。
- **关键约束**：
  - 详情/列表页 `export const revalidate = 300`（必须字面量），更新后最多 5 分钟生效；重建前必须删 `web/.next/cache`。
  - 页面层级：`PageTransition` 已加 `relative z-10`；新增 `(main)` 页面根容器保留定位/背景，避免被固定背景层盖住。
  - 骨架屏同组件双态：`SkeletonBlock/SkeletonGroup` + `SkeletonScope/SkeletonSlot`，加载判定走 `resolveLoadingState`。
  - `/admin` CSP 目前为带 nonce 的 Report-Only；全站只上零风险 CSP 子集，不含 `script-src`。

## 客户端

### `android/` — Android 原生客户端（Kotlin + Compose）
- **入口**：`android/app/src/main/java/com/hanphone/blog/MainActivity.kt` → `ui/App.kt`（主题/背景/全局更新弹窗/通话层）→ `ui/AppNav.kt`（4 Tab：首页/随笔/消息/我的 + 子页路由）。
- **分层**：`core/`（TokenStore、DataStore 设置、深链、AuthBridge/WebViewFixes）、`data/`（`api/`、`model/`、`repo/`、`cache/`、`chat/`、`push/`、`update/`）、`playback/`（Media3 后台播放）、`ui/`（页面与组件）。
- **职责**：完整移动端功能 + 管理后台 14 个模块；4 Tab 外壳；聊天室/私信/语音视频通话；音乐库后台播放；应用内下载更新。
- **关键约束**：
  - 正式发布必须用自管 release keystore（`~/.hanphone-keys/hanphone-release.jks`，CI Secret `ANDROID_RELEASE_KEYSTORE_B64`）；缺 key 构建失败，绝不回退 debug key。
  - 列表首载骨架（`ui/components/Skeleton.kt` 扫光）；下拉刷新统一 `PullRefresh.kt`；图片统一 Coil + `ImageCaches` 分功能缓存 + `.crossfade(180)`。
  - 表单/弹窗/图标/颜色遵循 AGENTS.md「客户端视觉口径」；管理员徽章统一 `AdminBadge`（博主）。

### `flutter/` — Flutter 多端客户端
- **入口**：`flutter/lib/main.dart` → `app/app.dart`（MaterialApp.router、主题、多语言、全局背景/通话/SkeletonPulseScope）→ `app/router.dart`（GoRouter + 自定义 `BranchTransitionContainer`）。
- **分层**：`app/`（路由/外壳/断点）→ `features/`（页面 + Riverpod ViewModel）→ `data/repo` → `data/api`；平台差异只在 `core/platform/`；`ui/` 共享组件。
- **职责**：与 Android 原生对齐的功能与视觉（M0–M6 + M8 管理后台 + M9 多语言/主题自定义）、语音视频通话（移动端）、统一阅读器、离线缓存、应用内更新。
- **关键约束**：
  - `features/*` 不互相 import；`data/model` 手写 `fromJson`，不引 freezed/build_runner。
  - Flutter 3.50 起 Material/Cupertino 移出 framework：Material 用 `material_ui`，Cupertino 用 `cupertino_ui`；Markdown 用 `gpt_markdown`。
  - 转场：页面 200ms/150ms 淡入淡出；Tab 默认交叉淡化；骨架共享呼吸；网络图片统一 `CachedNetworkImage`，按显示宽度 × DPR 解码；`SkeletonBox` 自动接入根 `SkeletonPulseScope`。
  - 应用 id `cn.hanphone.blog.app`，不声明 App Links；正式包与原生共用同一把 release keystore。
  - 详细开发/接口约定见 `flutter/README.md` 与 `AGENTS.md`「Flutter 多端客户端」。

## 子应用

### `apps/gomoku/` — 五子棋
- Uni-app 3 + Vue 3；`pnpm build:gomoku` 构建到 `web/public/games/gomoku/`，由 Next.js rewrites `/games/` 托管。独立静态子应用，不改主站代码。

### `apps/photo-wall/` + `photo-wall-server/` — 照片墙
- 前端 Vue 3 + Vite + Element Plus + Pinia，构建到 `apps/photo-wall/atlas/`，生产由 nginx alias 托管 `/atlas/`（不在 `web/public` 内）。
- 后端 `photo-wall-server/` Express 5 + PostgreSQL，端口 4001；管理员路由鉴权挂在 router 上并用小写 `req.path` 判断（Express 路由大小写不敏感）；测试 `pnpm test` 覆盖绕过回归。
- 照片墙已移除 PWA/Service Worker；App 内通过 WebView/外链打开 `https://hanphone.cn/atlas/`。图片优化见 `docs/photo-wall-image-optimization.md`。

### `apps/chat-client/` — 聊天 Web
- React 18 + Vite + shadcn/ui + socket.io-client，生产构建到 `dist`，nginx `/chat/` 托管；构建需配 `VITE_API_BASE_URL=/chat-api`、`VITE_AUTH_BASE_URL=https://hanphone.cn`。
- 与 `chat-server` 的 REST/Socket 协议共用 `docs/chat/` 约定；支持公共聊天室、私信、语音/视频通话 UI。

### `chat-server/` — 聊天 / 私信 / 通话信令
- Express 4 + Socket.IO + PostgreSQL，端口 4010，生产前缀 `/chat-api`，pm2 进程 `hanphone-chat-server`；构建 `pnpm --filter chat-server build` 后重启。
- 职责：公共聊天室、私信会话、未读/已读、私信语音/视频通话信令（`call:*`，WebRTC + coturn TURN 临时凭证 `/rtc/ice`）、FCM 离线推送协调。
- 关键约束：socket 鉴权只验 access 30 分钟；客户端重连/首次连接前过期先 refresh 再 `authenticate`；`socket.data.user` 是唯一身份来源；对博主/用户的 1:1 关系限制、忙线/超时/多设备状态清理见 `docs/chat/android-protocol.md`。

### `admin-file/` — 文件服务
- Express 5 + Multer，端口 4000，生产域名 `file.hanphone.cn`；入口 `admin-file/server.js`，`lib/thumbnail.js` / `lib/doc-render.js` 等。
- 职责：上传/删除/目录管理、图片缩略图（320/800/1600w WebP）、视频转码/HLS、文库原始文件与内部渲染（`GET /internal/docs/render`）、公开图片上传 `/upload/public-image`。
- 关键约束：内部接口带 `INTERNAL_API_KEY`；过期 Token 返回 403（不是 401）；`file.hanphone.cn` 对 `.svg/.html/.xml` 强制 `Content-Disposition: attachment`；文档渲染只读 `blog/docs/`。

### `judge-server/` — 代码评测
- Express 5 + PostgreSQL + go-judge（Docker 沙箱，端口 5051 / 内部 5050），导入题目包、提交队列、结果比较；接口 `/judge-api/v1/*`。
- 首期只支持 Python 3.9；部署见 `judge-server/README.md` / `DEPLOYMENT.md`；`pnpm --filter judge-server test` / `smoke`。

### `mcp-server/` — 外部 Agent 接口
- Node.js + TypeScript + Express 5 + MCP SDK，无状态 Streamable HTTP，端口 4002，nginx 反代 `/mcp`。
- 把博客内容管理封装为 60+ MCP 工具：只读工具走公开接口，写工具/管理读取带 `X-Internal-Key` 调后端 `/internal/mcp/**`；对外 Bearer 是后台 `/admin/personal` 生成的 MCP API Key（每位管理员最多 10 个，可启停/轮转）。
- 依赖 `INTERNAL_API_KEY` 与 `server/.env` 一致；`MCP_AUTHOR_ID` 为创建随笔时的作者 ID。

## 共享基础设施与约定

- **数据库**：主业务 PostgreSQL（多数 JPA，复杂查询 MyBatis-Plus）；judge 使用独立 `judge-pg`；照片墙使用自己的 PostgreSQL。
- **媒体与文件**：原片保留 + HLS/缩略图策略见 `docs/media-delivery.md`；图片上传/读取域名 `file.hanphone.cn`；Flutter/Android 列表均只加载缩略图。
- **导航与发布**：`.github/workflows/` 分 `ci.yml`（server/web/Android）、`android.yml`（原生 `v*` Release）、`flutter.yml`（Flutter CI 与 `app-v*` Release）；Flutter Release 不设 Latest、不标 pre-release；原生 `v*` Release 必须带 `SHA256SUMS-<版本>.txt`。
- **部署**：`server/DEPLOYMENT.md`、`web/DEPLOYMENT.md`、`docs/chat/DEPLOYMENT.md`、`judge-server/DEPLOYMENT.md`、`deploy/coturn/`。
- **文档单一事实来源**：接口以 `server/` 实现与 `android/.../data/api/` 为准；交互以 `web/` 为准；通用开发规则与踩坑以 `AGENTS.md` 为主。
