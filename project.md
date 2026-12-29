# 云林有风（Hanphone's Blog）

个人博客系统，线上站点 `https://hanphone.cn`，文件服务 `https://file.hanphone.cn`，技术文档站 `https://docs.hanphone.cn`。前后端分离、pnpm workspace 多包仓库；Web、Android 原生客户端、Flutter 多端客户端并存，共享同一套后端、聊天与文件服务。

## 是什么

- **博客与阅读**：博客文章（Markdown）、随笔动态、文库（文件夹树 + 统一阅读器，支持 MD/DOCX/HTML/PDF）、站内搜索、归档与筛选。
- **内容与互动**：评论与楼层回复、留言板、友链、收藏、站内通知、点赞、登录设备管理。
- **聚合与工具**：热点聚合（GitHub / Hugging Face / AI 要闻）、模型榜单与综合对比、项目展示、音乐库、照片墙、五子棋小游戏、在线代码评测（Python）。
- **实时通信**：公共聊天室、私信（含普通用户 ↔ 博主）、未读与已读回执、私信语音/视频通话（WebRTC + coturn 中继）、FCM 离线推送。
- **管理后台**：站点概览、访客统计、博客/随笔/评论/文库/标签/分类/友链/项目/文件/个人中心/用户/聚合数据管理。
- **对外能力**：MCP Server 把内容管理封装为 60+ MCP 工具，供外部 AI Agent 通过 `/mcp` 远程操作。

## 客户端与平台

| 客户端 | 目录 | 技术 | 状态 |
| --- | --- | --- | --- |
| Web 主站 + 后台 | `web/` | Next.js 15 + React 18 + TypeScript + Tailwind CSS 4 | 线上运行 |
| Android 原生 | `android/` | Kotlin 2.4 + Jetpack Compose (M3) + Hilt + Retrofit/Moshi | 主力移动端，v1.5.5 / 50 |
| Flutter 多端 | `flutter/` | Flutter 3.50 + Riverpod 3 + go_router + material_ui | v1.4.0+25，Linux / Android / Windows 已出包 |
| 聊天 Web | `apps/chat-client/` | React 18 + Vite + shadcn/ui + socket.io-client | `/chat/` 托管 |
| 照片墙 | `apps/photo-wall/`、`photo-wall-server/` | Vue 3 + Element Plus + Pinia；Express + PostgreSQL | nginx `/atlas/` 托管 |
| 五子棋 | `apps/gomoku/` | Uni-app 3 + Vue 3 | 构建到 `web/public/games/gomoku/` |

Flutter 端代码覆盖 Linux / Windows / macOS / Android / iOS；macOS / iOS 因没有 Apple 开发者账号，按用户要求跳过签名、构建与分发。Flutter 桌面端不提供通话入口，语音/视频通话仅在 Android/iOS 可用。

## 仓库结构

```text
.
├── web/                  Next.js 主站 + 后台 + BFF（/next-api）
├── server/               Spring Boot 后端（/api，:8090）
├── android/              Android 原生客户端（独立 Gradle 工程）
├── flutter/              Flutter 多端客户端
├── apps/
│   ├── gomoku/           五子棋小游戏
│   ├── photo-wall/       照片墙前端
│   └── chat-client/      聊天 Web 前端
├── admin-file/           文件服务（file.hanphone.cn，:4000）
├── photo-wall-server/    照片墙后端（:4001）
├── chat-server/          聊天 / 私信 / 通话信令服务（/chat-api，:4010）
├── judge-server/         代码评测服务（/judge-api，:5051 + go-judge :5050）
├── mcp-server/           MCP Server（/mcp，:4002）
├── deploy/               部署模板（coturn 等）
├── scripts/              运维与发布脚本
├── docs/                 聊天协议、认证、发布说明、Flutter 计划等
└── .github/workflows/    CI（server / web / Android / Flutter）
```

各模块职责、接口与边界见 [module.md](module.md)；开发命令、硬规则与踩坑记录见 [AGENTS.md](AGENTS.md)。

## 技术栈

- **后端**：Spring Boot 3.2.12 + Java 17 + JPA + MyBatis-Plus 3.5.9 + PostgreSQL + Redis（限流/会话/验证码）+ Caffeine 本地缓存。
- **前端**：Next.js 15 App Router、React 18、TypeScript、Tailwind CSS 4；BFF 走 `/next-api/*`。
- **客户端**：Android 原生 Kotlin + Compose；Flutter 一套 Dart 代码多端。
- **文件与媒体**：Express 5 + Multer；图片缩略图 / 视频转码 / HLS 原片保留，见 [docs/media-delivery.md](docs/media-delivery.md)。
- **实时与评测**：Socket.IO、WebRTC / coturn、go-judge 沙箱；代码评测首期只支持 Python 3.9。

## 核心架构

- **统一认证**：密码新协议为明文 + `passwordMd5` 标记（后端 Argon2id，兼容老账号 bcrypt(md5) 并就地升级）；access JWT 30 分钟，refresh 90 天仅存哈希并轮换；Web 登录态在 HttpOnly Cookie BFF，Android/Flutter 本地存 refresh。
- **数据存储**：主业务在 PostgreSQL；Redis 做限流/会话/验证码；热点公开读走 Caffeine；客户端各自有内存 + 磁盘 + 图片缓存。
- **文件链路**：上传与文件读取走独立文件服务 `file.hanphone.cn`（`admin-file/`）；博客/Flutter 的后台文件管理经 `admin-file` 独立鉴权。
- **网页渲染**：列表与详情页 ISR `revalidate = 300`，数据库更新后通常 5 分钟内生效。
- **客户端并存**：原生包名 `com.hanphone.blog` 与 Flutter 包名 `cn.hanphone.blog.app`、版本线 `v*` / `app-v*` 相互独立；两端视觉 token、表单、卡片与交互口径持续对齐（见 AGENTS.md「客户端视觉口径」）。
- **安全基线**：JWT 密钥四处共用且须与全部会话一起轮换；公开写接口默认按真实 IP 限流；XSS 输入不改写、渲染层转义；生产关闭 Swagger；服务间调用带 `INTERNAL_API_KEY`。

## 边界与非目标

- 不做富文本 WYSIWYG：博客编辑器为「Markdown 源码 + 预览」。
- Linux 桌面不做内置 WebView：照片墙 / HTML 文库 / 站外页面走系统浏览器。
- Flutter 桌面端不做推送与通话入口；移动端推送由 FCM 承担（Web 端为前台轮询）。
- 代码评测首期只支持 Python，C/C++/Java 后续通过语言配置扩展。
- macOS / iOS 不做签名、TestFlight 与上架（无 Apple 开发者账号）。

## 版本与状态

- Android 原生：`v1.5.5`（versionCode 50，见 `android/app/build.gradle.kts`）。
- Flutter：`1.4.0+25`（`flutter/pubspec.yaml`），运行期版本常量 `flutter/lib/core/config.dart`。
- Web / 服务端无独立版本号，以 `main` 分支与 CI 为准。
- 最近一轮同步（2026-12-25）：两端动效对齐（页面 200/150ms、Tab 默认交叉淡化）、Flutter 骨架共享呼吸与 `CachedNetworkImage`、冗余文案/徽章统一，详见 `docs/decisions.md` 与 `docs/releases/`。

## 文档索引

- [README.md](README.md)：快速开始、部署入口、截图。
- [module.md](module.md)：模块职责、关键文件、接口与依赖总览。
- [AGENTS.md](AGENTS.md)：开发命令、架构约定、安全基线、客户端视觉口径与踩坑。
- [TESTING.md](TESTING.md)：各端测试方式、CI 配置。
- [系统架构](docs/architecture.md) / [关键决策](docs/decisions.md) / [运维与发布](docs/operations.md)：系统组成与数据流、跨模块决策、发布/密钥/排障。
- [android/README.md](android/README.md) / [android/HANDOVER.md](android/HANDOVER.md)：Android 客户端开发与交接。
- [flutter/README.md](flutter/README.md)：Flutter 多端客户端架构、对齐口径与构建发布。
- [docs/auth/README.md](docs/auth/README.md)：长期登录、OAuth 与桌面 SSO。
- [docs/chat/](docs/chat/)：聊天协议与部署（`android-protocol.md` 为 App 对接事实来源）。
- [server/DEPLOYMENT.md](server/DEPLOYMENT.md) / [web/DEPLOYMENT.md](web/DEPLOYMENT.md)：生产部署与安全基线。
