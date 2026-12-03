# 云林有风 Flutter 多端客户端 — 实施计划

> 状态：M0–M6 已落地，所有已实现页面已按原生 Android 逐页对齐；Linux / Android / Windows 构建与验证完成；聊天连接与令牌续期已修复；M7 按用户要求跳过（无 Apple 账号）；M8 Flutter 管理中心、M9 多语言与主题自定义已落地 · 2026-12-02（Flutter 3.50.1 / Dart 3.14.0）
> 代码目录：`flutter/`（M0 已创建）
> 关联文档：[android/HANDOVER.md](../../android/HANDOVER.md)（接口与踩坑蓝本）、[docs/auth/README.md](../auth/README.md)（长期登录 / OAuth）、[docs/chat/android-protocol.md](../chat/android-protocol.md)（聊天协议）、[web/TECHNICAL_DOCUMENT.md](../../web/TECHNICAL_DOCUMENT.md)（网页交互）
> 唯一事实来源：接口以 `server/` 实现与 `android/.../data/api/` 为准，交互以 `web/` 为准。本文档只描述端侧方案，不改后端。

---

## 1. 背景与目标

### 1.1 现状

| 端 | 位置 | 技术 | 规模 |
| --- | --- | --- | --- |
| 网站 | `web/` | Next.js 15 + React 18 | 公开页 + 后台 |
| Android | `android/` | Kotlin + Compose (M3) | 144 个文件、约 3 万行、v1.4.6 |
| 聊天 | `chat-server/` | Express + socket.io | 独立服务，`/chat-api` |
| 评测 / 文件 / 照片墙 | `judge-server/`、`admin-file/`、`photo-wall-server/` | Node | — |

Android 端已覆盖：阅读、账号、评论、收藏、通知、聊天、音乐、热点聚合、文件管理、完整后台管理。它不是"待重写的草稿"，而是持续在用的主力客户端。

### 1.2 目标

用**一套 Dart 代码**覆盖 Linux、Windows、macOS、iOS、Android 五个平台，作为继 Web / Android 原生之后的**第三个客户端**。

- **首版范围（v0.1）**：阅读 + 账号 + 评论 / 收藏 / 通知。
- **首发平台顺序**：Linux → Windows → Android（内测，不发给用户）→ macOS / iOS。
- **长期范围（v1.0）**：+ 热点聚合、文库、留言板、友链、聊天、音乐。
- **收益**：桌面端可用；离线缓存与桌面原生交互；移动端与桌面共用业务代码。
- **代价**：第二套 UI 需要长期维护；桌面三端的打包与更新各写一遍。

### 1.3 非目标（明确不做）

| 项 | 原因 / 替代 |
| --- | --- |
| 替代 Android 原生 | 原生继续维护并保留后台管理与自更新 |
| 富文本 WYSIWYG 编辑器 | Flutter 没有与 richeditor 等价且能无损往返 Markdown 的组件；博客改用「Markdown 源码 + 预览」，后台其余表单用原生控件 |
| 桌面「杀进程」推送 | FCM 不覆盖桌面；改为前台轮询 + 本地通知 |
| Linux 内置 WebView | `webview_flutter` 不支持 Linux（4.14.1 仅 Android/iOS/macOS），实验版 `webview_flutter_linux` 仍是 0.1.0-dev 且要求 WPE WebKit ≥ 2.52；照片墙 / HTML 文库 / 关于本站走系统浏览器 |
| 桌面静默自动更新 | 首版只做「检查更新 → 打开下载页 / 下载安装包」 |
| 新的服务端接口 | 全部复用现有 REST / socket.io；需要改后端时单独提案 |

---

## 2. 关键决策

| 编号 | 决策 | 理由 / 影响 |
| --- | --- | --- |
| D1 | 选 Flutter，而不是 Tauri / Electron 包现有 Next.js | 要覆盖移动端并保留离线缓存与原生交互。若只做桌面，Tauri 成本约为本方案的 1/3，此判断不成立 |
| D2 | 与 Android 原生**并存**，独立包名 `cn.hanphone.blog.app` | 两个 Android 包不能共用 `com.hanphone.blog`；Flutter 版**不声明 App Links**，避免与原生抢深链弹选择器 |
| D3 | 平台能力全部收口到接口层 | `LinkOpener` / `Notifier` / `AudioEngine` / `WebEmbed` / `SecureStore` / `Updater`，页面里禁止出现 `Platform.isLinux` 分支 |
| D4 | 沿用原生「内存 → 磁盘 → 网络」三层缓存 | 「冷启动秒显」是既有产品体验，不能因为换技术栈回退 |
| D5 | 鉴权规则 1:1 照搬 | md5 密码、`Token` 头与 `Bearer` 两套、refresh 单飞、401 白名单（见 §5.4） |
| D6 | 响应式只做三档断点 | 避免第四档带来的布局分支爆炸（见 §4.1） |
| D7 | 状态管理用 Riverpod，路由用 go_router | 对应原生 VM + Repository；Riverpod 的 provider 可测试、可替换 |
| D8 | 版本线与原生解耦 | Flutter 从 `0.1.0` 起，tag 用 `app-vX.Y.Z` 且**发布为 pre-release**（见 §9.2，避免原生「检查更新」拿到没有 APK 的 release） |
| D9 | 后台管理进入 Flutter（M8） | 原生管理中心已是完整需求文档；Flutter 用源码编辑 + 预览替代 richeditor，文件管理/个人中心不再依赖 WebView |

---

## 3. 平台能力矩阵

> 版本信息核对于 2026-11 / 2026-12 的 pub.dev；M0 时以当时最新稳定版为准。
>
> **Flutter 3.50 起 Material 组件移出 framework**：统一 `import 'package:material_ui/material_ui.dart';`，`package:flutter/material.dart` 已弃用。

| 能力 | 桌面（Linux / Windows / macOS） | Android | iOS |
| --- | --- | --- | --- |
| UI / 业务 | Flutter，同一套响应式布局 | 同 | 同 |
| 视频 HLS | `media_kit`（libmpv，Linux 需系统 `libmpv`） | `media_kit` | `media_kit` |
| 音乐播放 | `media_kit`，最小化 / 托盘继续播 | `media_kit` + `audio_service` 后台 | `media_kit` + `audio_service` |
| 锁屏 / 通知栏控制 | 无（用托盘菜单） | MediaSession | Now Playing |
| 系统通知 | `flutter_local_notifications`（Linux 走 D-Bus；Windows 未打包 MSIX 时 `cancel` 无效） | 同 | 同 |
| 杀进程推送 | **无** | FCM（服务端已实现） | APNs（需 Apple 账号） |
| 站内通知 | 前台每 60s 拉 `notifications/unread-count` + 本地通知 | 同 + 推送 | 同 + 推送 |
| 登录回跳 | `app_links` 自定义 scheme（Linux / Windows / macOS 均支持；Windows 需注册表或 MSIX `protocol_activation`，安装后生效） | 自定义 scheme 可用；**不声明 App Links** | 自定义 scheme 可用；Universal Links 需 `apple-app-site-association`（要 Apple Team ID） |
| 内置 WebView | macOS 可用；Windows 需 `flutter_inappwebview`（6.2 仍为 beta）或社区插件；**Linux 不可用 → 外链** | `webview_flutter` | `webview_flutter` |
| 安全存储 | `flutter_secure_storage`：Linux 依赖 libsecret + keyring；Windows DPAPI；macOS Keychain | Keystore | Keychain |
| 更新 | 检查 GitHub Release → 下载 / 打开页面 | APK 自更新（原生已有） | App Store |

---

## 4. 信息架构与响应式

### 4.1 断点（三档）

| 断点 | 宽度 | 导航 | 布局 |
| --- | --- | --- | --- |
| Compact | < 640 | 底部 4 Tab（v0.1 为 3 Tab，M5 加「消息」） | 单列，最大宽度 100% |
| Medium | 640–1024 | 左侧图标轨（80px） | 单列，正文最大 760px 居中 |
| Expanded | ≥ 1024 | 左侧侧栏 220px | 正文 760px + 右侧 280px（目录 / 相关推荐 / 收藏） |

### 4.2 导航

- 一级：首页 / 随笔 / 消息（M5 起）/ 我的。
- 二级：文章详情、随笔详情、搜索、项目、文库、热点、音乐、留言板、友链、通知、收藏、登录设备、设置、外观、数据管理、关于、法律条款。
- 桌面端「返回」以面包屑 / 侧栏选中态表达，同时保留 `Esc` 返回。
- 深链：`https://hanphone.cn/blog/*`、`/essays/#id`、`/docs/*` 与 `hanphone://music`，解析逻辑写成纯函数（用 `Uri.parse` 与 `fragment`），单测覆盖。

### 4.3 页面清单

| 里程碑 | 页面 |
| --- | --- |
| v0.1（M0–M3） | 首页（最新 / 归档 / 筛选 / 宫格入口）、文章详情、随笔列表与详情、搜索、项目、文库（只读）、登录 / 注册 / 找回、资料编辑、通知、收藏、登录设备、设置（外观 / 数据管理 / 关于） |
| v0.5（M4） | 热点聚合（热点 / 榜单 / 对比）、文库 MD 预览、留言板、友链申请 |
| v0.6（M5） | 聊天室、私信、未读红点、已读回执 |
| v0.7（M6） | 音乐库（歌单 / 歌词 / 进度 / 倍速 / 托盘） |
| v1.1（M8） | 管理中心：概览、访客、随笔、博客、评论、文库、标签、分类、友链、项目、文件、个人、用户、聚合数据 |
| 不做 | 照片墙原生页（外链 / 系统浏览器）、桌面内置 WebView |

### 4.4 桌面交互规范

- 键盘：`/` 聚焦搜索、`j` / `k` 上下篇、`Esc` 返回、`Ctrl/Cmd+R` 刷新、`Ctrl/Cmd+K` 打开搜索。
- 鼠标：列表行 hover 高亮、链接 hover 变主色、右键「复制链接 / 在浏览器打开」。
- 窗口：`window_manager` 记忆尺寸与位置，最小 900×600；Linux 关闭到托盘可选。
- 滚动条常显（`ScrollbarTheme`），不做「隐藏滚动条」的移动端风格。
- 图片与正文在宽屏下限制行宽（≤ 76 字符），避免整屏拉满。

---

## 5. 工程架构

### 5.1 目录

```
flutter/
  .fvmrc                      # Flutter 版本固定（CI 与本地一致）
  pubspec.yaml
  analysis_options.yaml       # 开启 flutter_lints + 自定义规则
  lib/
    main.dart
    app/                      # MaterialApp.router、主题、断点外壳、根级副作用（登录态、未读轮询）
    core/
      platform/               # 平台能力接口 + 桌面/移动实现
      net/                    # dio、拦截器、Result 解码、错误映射
      auth/                   # TokenStore、refresh 单飞、md5、JWT 解析
      cache/                  # MemoryCache、DiskCache
      theme/                  # 颜色、字体、间距 token
    data/
      api/                    # BlogApi / ChatApi / MusicApi（1:1 移植）
      model/                  # 手写不可变模型 + 显式 fromJson
      repo/                   # BlogRepository / EssayRepository / ...
    features/
      home/ article/ essay/ search/ projects/ docs/ hot/
      auth/ profile/ notification/ bookmark/ sessions/
      chat/ music/ settings/ legal/ web/
    ui/                       # 共享组件：卡片、骨架、空态、错误、输入条、九宫格、图片
  test/                       # 纯 Dart 单测 + widget 测试
  integration_test/           # Linux 桌面冒烟
  linux/ windows/ macos/ android/ ios/
```

规则：

- `features/*` 只依赖 `data/repo` 与 `ui`、`core`；**不允许** feature 之间互相 import。
- 一个 feature 内按 `screen.dart` / `view_model.dart` / `widgets/` 拆分，对应原生「Screen + ViewModel」。
- 任何平台差异只出现在 `core/platform/`，且每个接口必须有「不支持」的显式实现（例如 Linux 的 `WebEmbed` 抛 `UnsupportedCapability`，由 UI 改为外链）。

### 5.2 平台能力接口

```dart
abstract interface class LinkOpener { Future<void> open(Uri uri); }

abstract interface class WebEmbed {          // Linux: 抛 UnsupportedCapability
  bool get isSupported;
  Widget build(BuildContext context, Uri uri, {String? injectTokenScript});
}

abstract interface class Notifier {
  Future<void> show({required String title, required String body, String? payload});
}

abstract interface class AudioEngine { ... } // media_kit
abstract interface class SecureStore { ... } // refresh token
abstract interface class Updater { ... }     // 仅桌面实现
```

### 5.3 分层规则（照搬原生 VM 约定）

- ViewModel 自己发起首次加载（原生踩过「VM init 只读缓存不发请求」的坑，见 HANDOVER 踩坑 4a）。
- 状态用 `Notifier` / `AsyncNotifier` 暴露，UI 只读；页面内不 `setState` 业务状态。
- 带 id 的详情页 provider 用 `autoDispose.family`，参数进 key（对应原生的 `viewModel(key = "article_$id")`）。

### 5.4 鉴权（最容易做错的部分）

| 规则 | 细节 |
| --- | --- |
| 密码 | 发送前 `md5(明文)`（`package:crypto`），与 web / 原生一致；后端存 `bcrypt(md5)` |
| access | 30 分钟；只放内存，不落盘 |
| refresh | 90 天，存 `SecureStore`；每次刷新轮换 |
| 博客 REST | 请求头 `Token: <access>` |
| 聊天 REST | 请求头 `Authorization: Bearer <access>` |
| 刷新 | 单飞（`Completer` / 互斥队列）；并发 401 只发一次，其余等待结果 |
| 401 重放 | 刷新成功后原请求重放一次；失败才清会话 |
| 不刷新白名单 | `/login`、`/register`、`/auth/*`、`/oauth/*`、`/chat-api/**`、`/next-api/**` |
| 启动 | 解 JWT `exp`，剩余 < 120s 先刷新；失败按未登录处理 |
| 登出 | 调 `/auth/logout` 吊销会话 + 清 SecureStore + 清用户相关缓存 |
| OAuth | 系统浏览器 → `https://hanphone.cn/api/oauth/<provider>/authorize?state=app` → 中转页 → `hanphone://oauth/callback?code=…` → `POST /oauth/app/exchange`；同一 code 只兑换一次（去重） |
| 设备 | 移动端上报 `POST /devices`（热点）与 `/chat-api/api/devices`（私信）；桌面端不上报（无推送能力） |

### 5.5 网络与错误模型

- 全部接口返回 `Result<T> { flag, code, message, data }`；解码器在 `flag == false` 时抛 `ApiException(message, code)`，UI 直接展示服务端中文文案。
- 超时 / 断网映射为 `NetworkException`，页面展示缓存数据 + 顶部细横幅，不整页替换。
- 分页统一在 Repository 归一为 1 起始：
  - `/blogs` → `pagenum`（1 起始）
  - `/types/{id}`、`/tags/{id}` → `page`（**0 起始**）
  - `/essays`、`/messages` → `page`（1 起始）
- 写接口（评论、留言、友链申请）带 `X-Request-Id`（UUID），支持幂等。
- `data == null` 的空返回用 `Result<Empty>`，不要用 `dynamic`。

### 5.6 缓存

| 层 | 实现 | 用途 |
| --- | --- | --- |
| 内存 | 进程级 LRU（Map + 时间戳） | 返回秒显、防重复请求 |
| 磁盘 | `path_provider` 下按 key 存 JSON（`app_support/cache/*.json`） | 冷启动秒显 |
| 图片 | `cached_network_image` 磁盘 + 内存 | 设置页可统计 / 清除 |

- 网络始终刷新，磁盘只负责首帧。
- 热点 / 站点统计 / 榜单设 5 分钟 TTL；列表与详情无 TTL，但「网络失败」时回退磁盘。
- **登出时清理用户相关缓存**（通知、收藏、资料、私信）；公开内容缓存保留。

### 5.7 模型与 JSON

- **手写不可变模型 + 显式 `fromJson` / `toJson`**（不引 freezed / json_serializable）。
  原因：接口里可空字段很多（`createTime`、`NotificationVO.actorName`、`BookmarkItem.subtitle`），代码生成在「非空字段 + 显式 null」上会整包解析失败；手写能把 null、数字/字符串日期、缺字段一次写清楚，也省掉 `build_runner`。字段膨胀到需要 `copyWith` / 相等性时，可在不改 Repository 接口的前提下再引入 freezed。
- **日期统一 `parseApiDate`**：接受毫秒数、数字字符串、ISO 字符串、`null`。
- 解析失败必须打日志，禁止静默 catch。

### 5.8 主题与视觉

- 只做 Light / Dark 两套（与原生一致，不加 Macaron / Cyberpunk）；色板逐项照搬 `android/.../ui/theme/Color.kt`（主色 `#2563EB`，Light 背景 `#FFFFFF`、卡片 `#FAFBFD`，Dark 背景 `#020617`），不用 `fromSeed` 另生成一套。
- 装订 token：背景 `#F2F6FB`（浅色）、surface 白；「推荐」用 `#FBBF24` 实心星。
- 字体：中文优先 `Noto Sans CJK SC`（Linux 需系统已装），回退 `Source Han Sans`；等宽用 `JetBrains Mono`。
- 组件对齐原生规范：紧凑返回栏 44、搜索胶囊 40、输入框 48、主按钮 38、底部 Tab 54 + 安全区。
- 图标 / 封面优先复用站点资源（PWA `icon-512x512.png`、分类色点、`thumbPath`）。

---

## 6. 接口移植清单

`android/.../data/api/BlogApi.kt` 共 67 个接口注解（已含聊天 REST、音乐 BFF、设备上报），按模块分组。**M0 时先建 `ApiResult<T>` 与拦截器，再按里程碑逐组移植**。

| 模块 | 接口 | 里程碑 |
| --- | --- | --- |
| 内容 | `/blogs`、`/blog/{id}`、`/types/{id}`、`/tags/{id}`、`/getRecommendBlogList`、`/blogs/random`、`/getFullTypeList`、`/getFullTagList`、`/archiveBlog`、`/site-stats`、`/visit-count` | M1 |
| 搜索 | `/search?q=&type=` | M1 |
| 项目 / 文库 | `/projects`、`/docs`、`/docs/{docId}/view` | M1 |
| 评论 / 点赞 | `/comments/{blogId}`、`POST /comments`、`/blog/{id}/like`、`/essays`、`/essays/{id}`、`/essays/{id}/comments`（GET/POST）、`/essays/{id}/like` | M1 |
| 账号 | `/login`、`/register`、`/oauth/app/exchange`、`/auth/refresh`、`/auth/logout`、`/auth/sessions`、`DELETE /auth/sessions/{sid}`、`/user/sendCaptcha`、`/user/resetPassword`、`/user/current`、`/user/current/update` | M2 |
| 社交 | `/notifications`（列表 / unread-count / read / read-all）、`/bookmarks`（列表 / status / 增删）、`/messages`（留言板） | M2 |
| 友链 | `/friendLinks`、`POST /friendLinks/apply` | M4 |
| 热点 | `/hot/overview`、`/hot/feed`、`/hot/sources`、`/hot/leaderboards`、`/hot/leaderboards/trend`、`/hot/benchmarks`、`/hot/models`、`/hot/vendors`、`/hot/models/compare` | M4 |
| 聊天 | REST：`/chat-api/api/messages/admin`、`/users/all`、`/users/unread`、`/user/admin`、`/messages/{userId}`；Socket：`/chat-api/socket.io` | M5 |
| 音乐 | `/next-api/music?server=netease&type=playlist&id=`、`type=songUrl`、`type=lyric` | M6 |
| 上传 | `https://hanphone.top/upload/avatar`、`/upload`、`/upload/batch` | M2 / M6 |
| 设备 | `POST /devices`、`/devices/remove`、`/chat-api/api/devices`（+ remove） | M7（移动端） |
| 后台 | `/admin/**` 68 个 + admin-file 目录/上传 | M8 |

---

## 7. 里程碑

> 估算口径：1 人 + AI 辅助。每个里程碑结束必须「构建成功 → 冒烟 → 提交」，不跨里程碑攒改动。

### M0 · 工程骨架（4–6 天）— ✅ 2026-12-01

- [x] `flutter create --org cn.hanphone --project-name hanphone_blog --platforms=linux,windows,macos,android,ios`（应用 id `cn.hanphone.blog.app`）
- [x] `.fvmrc` 固定 Flutter 3.50.1；`analysis_options.yaml`
- [x] 主题（Light/Dark）、三档断点外壳（底部 Tab / 图标轨 / 侧栏）
- [x] `core/net`：dio + `Result` 解码 + 错误映射 + `X-Request-Id` + debug 日志
- [x] `core/auth`：SecureStore、refresh 单飞、JWT 解析、md5
- [x] `core/cache`：MemoryCache + DiskCache（sha1 文件名、临时文件 rename）
- [x] `core/platform`：`PlatformCapabilities` + `LinkOpener`（WebEmbed / Notifier / AudioEngine / Updater 随 M3–M6 落地）
- [x] 共享组件：骨架屏、空态、错误页、图片
- [x] 首页接 `/site-stats` + `/blogs`，打通「磁盘缓存 → 秒显 → 后台刷新」
- [x] CI 工作流 `.github/workflows/flutter.yml`（Linux analyze/test/build + debug APK、Windows build、Apple 手动触发）
- [x] Flutter 模板 `.gitignore` 覆盖 `.dart_tool/`、`build/`、`**/ephemeral/`；AGENTS.md 增加 `flutter/` 条目
- [x] **验收**：`flutter analyze` 0 issue；`flutter test` 38 passed；Linux release 构建成功且可启动

### M1 · 阅读主线（2–3 周）— ✅ 2026-12-01（登录仅完成最小可用部分，其余顺延 M2）

- [x] 首页：最新 / 归档、排序、分类 / 标签 / 年份筛选、宫格入口（未实现项提示「后续上线」）；最近随笔、分页 + 无限滚动
- [x] 文章详情：Markdown（gpt_markdown：标题 / 表格 / 代码块 / 图片）、点赞、收藏、评论列表与发布 / 回复、相关推荐、复制链接
- [x] 随笔：列表九宫格（只用 `thumbPath`）、详情、评论（含回复）；草稿缓存顺延 M2
- [x] 搜索：类型筛选、350ms 防抖、结果高亮
- [x] 项目：类型筛选 + 分组卡片 + 系统浏览器打开
- [x] 文库（只读）：按 `docNamespace` 的文件夹树、类型筛选、MD 预览；HTML / PDF / DOCX 走系统浏览器
- [x] 分页、下拉刷新、无限滚动、首屏骨架不弹刷新圈
- [x] 前置：极简登录页（用户名 / 密码 + md5），用于点赞 / 评论 / 收藏的登录闸门
- [ ] 验收：与 `web/` 逐页真机对照（本机锁屏未能截图，已有 widget 测试兜底）
- [ ] 草稿缓存、注册 / 找回 / OAuth / 资料 / 通知 / 收藏页 → 并入 M2

### M2 · 账号与社交（2 周）— ✅ 2026-12-01（OAuth 端到端需人工点一次）

- [x] 登录 / 注册 / 忘记密码（邮箱验证码 60s、密码规则、md5、注册成功自动登录）
- [x] 长期登录：启动检查 exp、401 静默续期、单飞、退出吊销（refresh 存 SecureStore）
- [x] GitHub / Google OAuth：系统浏览器 → https 中转页 → `hanphone://oauth/callback` → 一次性 code 去重兑换；Android/iOS/macOS 已声明 scheme，Linux 提供 `tool/register_scheme_linux.sh`
- [x] 资料编辑：昵称 / 头像（上传 + URL 两种输入）/ 邮箱验证码 / 改密
- [x] 通知页：列表、分页、未读数（60s 轮询）、单条已读、全部已读；「我的」与侧栏显示未读角标
- [x] 收藏页：三类 Tab + 全局收藏态（登录拉一次、乐观更新、失败回滚）；文章 / 随笔 / 文库均可收藏
- [x] 登录设备：列表 / 下线 / 本机退出
- [x] **验收**：`flutter analyze` 0 issue；58 个测试；Linux release 构建 + 启动通过；OAuth 授权 URL 302 到 GitHub 已核验；Linux scheme 注册脚本用 `xdg-mime` 验证
- [ ] 待人工：浏览器走完 GitHub / Google 授权回跳（需真实账号）；Windows scheme 用 HKCU 注册脚本（zip 不含安装器）

### M3 · 桌面交付（1 周）— ✅ 2026-12-01（MSIX 可选）

- [x] Linux deb：`tool/package_linux.sh` 产出 `hanphone-blog_<version>_amd64.deb`（自带 desktop、512 图标、`hanphone://` MimeType）；已解包运行验证
- [x] AppImage：`tool/package_linux.sh` 用 linuxdeploy 产出 `hanphone-blog_<version>_amd64.AppImage`（23MB），`APPIMAGE_EXTRACT_AND_RUN=1` 启动验证
- [x] Windows zip：GitHub Actions `Flutter CI` 构建成功（run 46574750863，5m43s），产物含 `hanphone_blog.exe`、`libmpv-2.dll` 与全部插件 DLL；解压可直接运行（Windows 本机未实测）；MSIX 顺延
- [x] 协议注册：Linux 脚本（xdg-mime 验证）+ Windows PowerShell 脚本；deb 安装即注册
- [x] `window_manager`：最小 900×600、记住位置与尺寸（最大化只记标记）
- [x] 更新检查：只认 `app-v` 前缀、按语义化版本取最新、优先平台资产（deb/zip/dmg）、回退 Release 页面；设置页入口
- [x] 外链一律系统浏览器
- [x] 协议回跳：`xdg-open hanphone://oauth/callback?...` 已把 URI 传给 App（进程命令行可见）
- [x] 干净机安装：Debian trixie 容器 `apt install ./hanphone-blog_1.0.0_amd64.deb` 成功（libgtk-3-0/libsecret-1-0/libmpv2 依赖自动装好），Xvfb 下启动 12s 并截图
- [ ] 待补：MSIX

### M4 · 富内容（1–2 周）— ✅ 2026-12-01

- [x] 热点三视图：热点流（分类 chips）、榜单（模态 + 近 30 天 sparkline）、对比（搜索选模型 + 指标表 + 分享链接）
- [x] 文库 MD 渲染 + 浏览量上报（M1 已完成，本轮复核）
- [x] 留言板：匿名 / 登录身份、楼层回复、底部输入条
- [x] 友链：列表 + 申请（表单或粘贴文本；`X-Request-Id` 由拦截器统一加）
- [x] 名称归一开关（榜单 / 对比 / 模型搜索联动 `normalized`）
- [x] 对比页默认预选六家代表厂商文本榜最强模型（可增删，最多 6 个）
- [x] 桌面宽屏截图验收（1440×900）：热点流 / 榜单 / 对比表；六家预选、最优值高亮、表格无横向挤压
- [x] 验收：75 个测试、analyze 0 issue、Linux 构建通过；对比表宽屏显示正常

### M5 · 聊天（1 周）— ✅ 2026-12-01（真机双端联调待补）

- [x] socket.io 常连（登录即连，不依赖进入消息页）、25s 心跳、重连后重新认证 + 拉历史
- [x] 聊天室 / 私信（普通用户与博主、管理员用户收件箱 + 在线/最后在线）、未读红点、已读回执
- [x] 本地缓存秒显（聊天室 / 私信 / 用户列表），2s 写盘节流
- [x] 底部新增「消息」Tab；未读角标汇总到该 Tab
- [x] 公共聊天室 `@AI` 流式（临时气泡、chunk 拼接，终态由广播补全）
- [ ] 待补：移动端 FCM 与 socket 去重（M7）；双端真实聊天需两个账号人工回归
- [x] 验收（部分）：68 个测试（后续增至 73）、analyze 0、Linux 构建 + 启动通过

### M6 · 音乐库（1 周）— ✅ 2026-12-01

- [x] `media_kit` 播放、歌单、歌词（解析 / 翻译合并 / 当前行高亮 + 自动滚动）、进度 / 拖动、0.5–2.0 倍速、列表 / 单曲 / 随机
- [x] 播放地址按 track id 在播放时解析（BFF `type=song`）；签名 URL 失效时自动重解析并从当前位置续播
- [x] 离开音乐页继续播放（播放器随 provider 存活）；Linux deb 增加 `libmpv2` 依赖
- [x] Android debug APK 构建通过（Gradle 9.6.0-bin，全 ABI，197MB）；真机安装被系统限制拦截（`INSTALL_FAILED_USER_RESTRICTED`，需用户允许 USB 安装）
- [x] 移动端 `audio_service` 后台：`audio_service` + `audio_session`，Android 前台服务 / MediaButtonReceiver、iOS `UIBackgroundModes=audio`；在 API 35 x86_64 模拟器实测后台 `PLAYING`、通知栏媒体卡与媒体键暂停/播放（真机安装仍被系统限制）
- [x] 桌面托盘：`tray_manager`（nativeapi SNI）提供显示窗口 / 播放暂停 / 上一首 / 下一首 / 退出；GNOME 无 AppIndicator 扩展时初始化成功但不显示（日志明确），KDE / Ubuntu 默认可用
- [x] 验收：75 个测试、analyze 0、Linux release 构建通过；**已用 libmpv 实际播放**（`position` 8s 内推进到 7.6s、`playing=true`）；Android debug APK 构建通过，并在模拟器实测后台播放 / 通知 / 媒体键

### M7 · macOS / iOS（1–2 周，需 Apple 账号）

- [x] 平台准备：iOS 后台音频 `UIBackgroundModes=audio`、iOS/macOS `hanphone` URL Types、macOS Release/Debug 网络客户端与用户选择文件 entitlements、iOS/macOS/Windows 启动图标
- [ ] macOS 构建与 dmg；iOS 构建（`flutter build ios --no-codesign` 先验证）
- [ ] Universal Links：`web/public/.well-known/apple-app-site-association`（Team ID + bundle id）
- [ ] APNs：Firebase 控制台配置 Key，复用服务端现有 FCM v1 广播
- [ ] App Store：UGC 合规（举报 / 屏蔽入口、用户协议同意）、隐私清单、国内 APP 备案
- [ ] **验收**：TestFlight 可安装；深链直达文章；推送可达

> 阻塞：构建需要 macOS（本机 Linux 无法编译 iOS/macOS），签名/AASA/APNs 需要 Apple 开发者账号与 Team ID，国内上架需要 APP 备案；这些只能由用户提供。
> 说明：用户明确没有 Apple 开发者账号，按用户要求跳过 macOS/iOS 的构建与上架；GitHub 的 macOS runner 可做无签名编译（`workflow_dispatch` 传 `apple=true`），但产不出可分发安装包，本轮未跑。

### M8 · 管理中心（Flutter）· 2026-12-02 起

> 功能与交互以 `android/.../ui/admin/` 为唯一事实来源，接口以 `AdminRepo.kt` / `AdminApi.kt` / `AdminFileApi.kt` 与 `server/.../web/admin/` 为准。
> 入口：`我的 → 管理中心`，仅 `User.isAdmin`（`type == "1"`）可见；直接访问 `/admin*` 且非管理员时只显示「仅管理员可用」，不创建 provider、不发请求。

#### M8.1 模块与接口

| 模块 | 页面 | 主要接口 | 关键约定 |
| --- | --- | --- | --- |
| 首页 | `/admin` | — | 纯入口 + 更新提示；不再写「需要重新构建部署」 |
| 概览 | `/admin/dashboard` | `get*Count`、`get*ByMonth`、`getFullTagListAndBlogNumber`、`getFullTypeList`、`visitor/area-list` | 月度 `"2024-01,12"` 在仓库层切分并补齐连续月份；阅读/访问两个口径分开 |
| 访客 | `/admin/visitors` | `visitor/{overview,area-list,ip-list,clear}` | `ip-list` page 1 起始、`sortBy=lastVisitTime|visitCount`、`order=asc|desc`；清理全量 |
| 随笔 | `/admin/essays` | `essays`、`essay`、`essays/published`、`essays/recommend`、`essay/{id}` | 保存不读 `published/recommend`；新建后单独发布；修改不改状态；空附件列表会清空并回收物理文件 |
| 博客 | `/admin/blogs` | `getBlogList`、`blogs`、`blogs/recommend`、`blogs/{id}` | 更新必须回传全部 boolean 与完整 tags；新建不带 id；清空封面/简介传空字符串；发布切换 = 整篇回传 |
| 评论 | `/admin/comments` | `getCommentList`、`DELETE comments/{id}` | 删除已鉴权（本人或管理员），管理端用管理员 Token；列表需 `blog.title` |
| 文库 | `/admin/docs` | `docs`、`docs/{id}`、`doc`、`docs/recommend`、`docs/published`、`doc/{id}` | 先上传文件再登记 Doc；`docId` 前端生成；删除只删记录 |
| 标签 | `/admin/tags` | `getFullTagListAndBlogNumber`、`tags`、`tags/{id}` | 同名拒绝；带文章数 |
| 分类 | `/admin/types` | `getFullTypeList`、`types`、`types/{id}` | 图片字段 `pic_url`；颜色由后端固定 blue，不提供编辑 |
| 友链 | `/admin/links` | `friendLinks`、`friendLink`、`friendLink/{id}`、`friendLinks/{recommend,published}` | 同时回传 `url` 与 `linkUrl`；更新不传 `applyText` 以保留原文；可选字段清空传空串 |
| 项目 | `/admin/projects` | `projects`、`project`、`project/{id}`、`projects/{recommend,published}` | 图片字段 `pic_url`；type 1–4 |
| 文件 | `/admin/files` | admin-file `files`、`upload`、`upload/batch`、`directory`、`delete` | 独立 Dio（Token + 180s）；admin-file 过期 Token 返回 403，需 401/403 都续期；根目录上传禁用 |
| 个人 | `/admin/personal` | `personInfos`、`personInfo`、`personInfo/{id}`、`user`、`setAvatar`、`user/resetPassword`、`mcp-keys/*` | NOT NULL 可选字段传空串；改密吊销全部会话；MCP 明文只显示一次 |
| 用户 | `/admin/users` | `users`、`user`、`user/resetPassword`、`users/{id}` | 重置密码先 md5；只传要改字段 + id；id=1 与自己不可降级/删除 |
| 聚合 | `/admin/insight` | `hot/{status,collect,sources,runs/page,models/rebuild-normalization,settings/summary}` | `runs/page` 0 起始；采集异步轮询；摘要配置 body 全字符串；重建先预演 |

#### M8.2 代码结构

```text
flutter/lib/
  core/net/api_client.dart                 # + adminFile Dio（180s；Token）
  core/net/auth_interceptor.dart           # + refreshStatusCodes（401/403）+ 失败回调
  core/net/error_mapper.dart               # + {msg}/{error}；鉴权错误统一文案
  core/utils/country_zh.dart               # 国家名中文映射
  core/utils/url.dart                      # 严格 http(s) 校验
  data/api/admin_api.dart
  data/api/admin_file_api.dart
  data/repo/admin_repository.dart
  data/repo/admin_payloads.dart            # 纯函数 payload，单测覆盖
  data/model/admin_stats.dart
  data/model/admin_visitor.dart
  data/model/admin_insight.dart
  data/model/file_entry.dart
  data/model/person_info.dart
  data/model/mcp_key.dart
  ui/components/image_input_field.dart
  features/admin/
    gate.dart  admin_scaffold.dart  widgets.dart  list_controller.dart  trend_chart.dart
    admin_home_screen.dart
    dashboard/ visitors/ essays/ blogs/ comments/ docs/
    taxonomy/ links/ projects/ files/ personal/ users/ insight/
```

共享模型直接补后台字段，不另造公开模型：
`Blog`（flag/commentabled/published/shareStatement/appreciation）、`Essay`（published）、`Doc`（id/published/updateTime）、`FriendLink`（published/applyText）、`Project`（published）、`Comment`（blogTitle）、`HotSourceStatus`（lastSuccessAt）。

#### M8.3 交互规范

- 手机：44dp AppBar；桌面（≥640）：隐藏空 AppBar，顶部标题 + 操作区，左上角浮动 `DesktopBackButton`；内容 `ContentWidth(maxWidth: 920)`。
- 列表：下拉刷新、分页/加载更多、搜索 350ms 防抖；每行只留一个固定宽度「⋮」菜单，推荐用固定 18dp 星标。
- 简单表单（标签/分类/文库/友链/项目/用户/个人条目）用受限宽度对话框；随笔/博客正文用独立编辑页。
- 删除/下线/清理/重建一律 `AlertDialog` 二次确认；保存/切换后刷新列表。
- 所有图片字段同时支持本地上传和手填 URL；只接受 `http/https`，拒绝 `javascript:` / `data:`。
- 管理页不使用 WebView；文件/外链一律系统浏览器。
- 博客正文用 Markdown 源码 + 预览；不做 WYSIWYG。图片字段上传前压缩到长边 1600 / JPEG 0.85（纯 Dart `image`，isolate 执行）。
- 图片命名空间沿用生产目录：`blog/blogs`、`blog/docs`、`blog/essay/<标题>`、`blog/friendlink`、`blog/project`、`blog/type`、`blog/personal`、`blog/user`；头像继续用公共 `upload/avatar`。

#### M8.4 里程碑与验收

1. **M8.0 底座**：模型、AdminApi/Repo、payload 纯函数、adminFile Dio、错误映射、AdminGate/AdminScaffold、列表基类、图片字段、路由、我的入口。验收：非管理员不发请求；管理员可进首页；`flutter analyze` 0、新增模型/payload/gate 测试全绿。
2. **M8.1 标签/分类/评论**：CRUD + 文章数 + 分类图 + 评论删除。验收：真实管理员账号 CRUD、保存后列表刷新、删除失败展示服务端文案。
3. **M8.2 随笔/博客**：分页、编辑器、附件九宫格、封面/插图上传、发布/推荐/删除。验收：只改标题保存不会覆盖 boolean/tags；随笔新建后自动发布；删除回收物理文件。
4. **M8.3 文库/友链/项目**：文件登记、友链头像/截图/原文解析、项目封面/技术栈/类型。验收：三类数据走完发布/推荐/编辑/删除。
5. **M8.4 文件管理**：根/目录浏览、批量上传、新建目录、recursive 删除、系统浏览器打开。验收：上传/建目录/删除全链路；根目录不可上传。
6. **M8.5 个人/用户**：资料、条目 CRUD、头像、改密、MCP 密钥、用户权限/重置/删除。验收：改自己密码后本地退出；MCP 明文只显示一次；不能锁死自己。
7. **M8.6 概览/访客**：指标、趋势、分布、访客分页/搜索/清理。验收：数字与网页后台一致；月度缺口补 0；切换指标无旧响应覆盖。
8. **M8.7 聚合数据**：采集轮询、信源、记录筛选/分页、摘要配置/测试、归一预演/执行。验收：0 起始分页正确；执行重建前必须预演并二次确认。
9. **M8.8 收尾**：`flutter analyze`、`flutter test`、`flutter build linux --release`、`flutter build apk --release`、桌面 X11 截图、真机逐页真实接口、文档同步。

每个里程碑本地提交；`flutter analyze` 0 issue、`flutter test` 全绿后再进下一个。版本保持 1.0.0，发版等用户明确要求。

---

### M9 · 多语言与主题自定义（2026-12-02 起）

目标：不破坏现有品牌默认视觉的前提下，提供主题模式、主题色、配色风格、纯黑、动画、液态玻璃、字体、文本缩放与中英文切换。参考 FlClash，但不依赖其 `prism_ui` / `rust_api` 子模块。

#### M9.1 实现结构

- 设置：`AppSettings` 增加 `locale`（null=跟随系统）与 `ThemePreferences` 子对象；旧 `settings.json` 的 `themeMode` 自动迁移。
- 主题：`AppTheme.resolve(prefs, brightness)`；默认偏好仍返回原来的 `_lightScheme/_darkScheme`，非默认才 `ColorScheme.fromSeed`。
- 配色风格：`vivid / tinted / soft / monochrome` 映射 `DynamicSchemeVariant` 的 vibrant / fidelity / neutral / monochrome。
- 纯黑：仅深色下覆盖 surface 系列为黑。
- 动画：Tab `none/fade/slide`（默认 none，保持原行为）；页面 `system/fade/slide`；遵循系统 reduce motion。
- 液态玻璃：`LiquidGlassSurface`（BackdropFilter + 半透明 tint + 高光/边框），`none/standard/ultra`，只用于底部栏、侧栏、预览等玻璃表面，不铺列表行。
- 字体：`FontCatalog` 桌面枚举（Linux fc-list / Windows 注册表 / macOS system_profiler）+ 候选列表 + 手填字体名；不打包 CJK 字体。
- 文本：0.8–1.4 缩放，跟随系统或自定义；通过 `MediaQuery.textScaler` 应用。
- 多语言：`L10n` 以中文原文为 key（缺失自动回退中文），英文词表按模块拆分在 `lib/core/i18n/translations_en_*.dart`；先支持 `zh` + `en`。选择 ARB 的方案会让 1580 处字面量一次性迁移不可控，改用可增量迁移的 key-map。
- 页面：设置 → 语言（`/settings/language`）；设置 → 外观（重写，含实时预览）；字体选择（`/settings/font`）。

#### M9.2 里程碑

1. **M9.0 基础**：设置模型/迁移、L10n、MaterialApp locale/textScale/glass、默认视觉不变。
2. **M9.1 外观**：主题模式/主题色/配色风格/纯黑 + 实时预览 + 持久化。
3. **M9.2 动效与玻璃**：Tab/页面转场、减少动画、底部栏/侧栏玻璃。
4. **M9.3 字体与文本**：字体目录/手填、文本缩放。
5. **M9.4 英文核心页**：导航、设置、外观、账号、首页、文章、随笔、搜索、文库、项目、通知、收藏。
6. **M9.5 英文其余页**：聊天、音乐、热点、留言、友链、后台管理；法律正文暂保留中文（英文界面会提示）。
7. **M9.6 收尾**：Linux/Windows/Android 视觉回归、性能检查、文档更新。

验收：`flutter analyze` 0 issue、测试全绿；默认设置下 light/dark 与当前像素级一致；语言切换立即生效且重启保留；英文界面无未包裹的 UI 文案（后台/法律除外）；低端 Android 开启玻璃不出现明显掉帧。

> 2026-12-02 实现记录：设置模型迁移、L10n（zh/en，缺省回退中文）、外观页、语言页、字体页、Tab/页面转场、玻璃导航栏、文本缩放均已落地；英文词表按 core/reading/chat/music/social/admin 分文件维护。`flutter analyze` 0 issue、`flutter test` 113 例通过。法律正文与应用内部分服务端错误仍为中文，属于已声明的例外。真机 realme 23049RAD8C 验证：中英切换即时生效且重启保留、深色/玻璃/字体/140% 文本缩放正常；140% 下最近随笔卡片高度改为随文本缩放增长，避免正文被裁切。

### 视觉验收（2026-12-01）

在 Debian trixie 容器内 `apt install` deb 后，用 Xvfb 启动并截图（1440×900，真实线上数据）：

![Linux 桌面首页](assets/home-desktop.png)
![热点流](assets/hot-desktop.png)
![模型榜单](assets/leaderboard-desktop.png)
![模型对比](assets/compare-desktop.png)

> 桌面截图摄于 2026-12-01 对齐改版前；当前色板/导航已与原生一致，后续桌面复测时一并更新。

### Android 真机视觉验收（2026-12-01 对齐后）

realme `23049RAD8C`（1080×2400），release APK 安装后截图：

![Android 首页](assets/android-home.png)
![Android 随笔](assets/android-essay.png)
![Android 我的](assets/android-profile.png)

---

### 构建验证（2026-12-01）

| 平台 | 产物 | 验证 |
| --- | --- | --- |
| Android | `hanphone-blog_1.0.0_android-release.apk`（102.6MB，debug 签名，可安装） | 本地 `flutter build apk --release` + `apksigner verify`；**已安装到真机 realme 23049RAD8C 并启动，无 FATAL**；模拟器已跑通后台音频 |
| Windows | `hanphone-blog_1.0.0_windows-x64.zip`（25MB） | GitHub Actions run [46574750863](https://github.com/HanphoneJan/hanphone-blog/actions/runs/46574750863) 成功；zip 完整性/内容校验通过（exe、libmpv、插件 DLL）；Windows 真机未运行 |
| Linux | deb（12MB）/ AppImage（23MB） | 本地构建 + Debian 容器 `apt install` + Xvfb 启动截图 |
| macOS / iOS | — | 用户无 Apple 开发者账号，按用户要求跳过签名/上架；无签名编译可手动触发 `apple=true`，本轮未跑 |

## 8. 工程环境与 CI

### 8.1 本机（Linux）

```text
Flutter SDK 3.44+ / Dart 3.12+（建议 FVM 固定）
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev \
  libsecret-1-0 libsecret-1-dev libmpv2 libayatana-appindicator3-dev
flutter config --enable-linux-desktop
```

- `libsecret` 需要运行中的 keyring（GNOME Keyring / KWallet）。无 keyring 的环境会抛 `PlatformException(KeyringLocked)`：**捕获后降级为「仅本次登录」**（refresh 只放内存），不要明文落盘。
- 中文渲染依赖系统 `Noto Sans CJK`，构建机与发行版都要确认。
- 真机 / 桌面联调：`flutter run -d linux`、`flutter run -d <android-device>`。

### 8.2 CI（新增 `.github/workflows/flutter.yml`）

| Job | Runner | 内容 |
| --- | --- | --- |
| `flutter-linux` | ubuntu-latest | analyze/test、Linux release、deb + rpm + AppImage、debug APK |
| `flutter-windows` | windows-latest | Windows release、zip + Inno Setup `.exe`；`msi=true` 时另跑 WiX `.msi` |
| `linux-arm64` | ubuntu-24.04-arm（手动） | arm64 release、deb + rpm；`arm_linux=true` |
| `windows-arm64` | windows-11-arm（手动） | arm64 release + zip；`arm_windows=true`；插件需 arm64 DLL |
| `flutter-macos` | macos-latest | 有 Apple 账号后开启：`build macos`、`build ios --no-codesign` |
| `flutter-integration` | ubuntu-latest | `xvfb-run flutter test integration_test -d linux` |

- 三个 job 都用 `subosito/flutter-action` + `flutter-version-file: .fvmrc`，缓存 pub。
- 现有 CI 不动；Flutter 流水线独立，避免拖慢 Java / Web。

### 8.3 测试策略

| 类型 | 范围 |
| --- | --- |
| 纯 Dart 单测 | 深链解析、分页归一、日期转换、`Result` 解码、md5、LRC 解析、音乐队列、版本比较 |
| Widget 测试 | 三档断点、空态 / 错误态、评论输入条、九宫格 |
| Integration test | Linux 桌面冒烟：启动 → 首页 → 详情 → 登录页（不依赖后端真实写操作） |
| 手工验收 | 每个里程碑对照 `web/` 与 `android/` 的同屏行为 |

---

## 9. 打包与分发

### 9.1 产物

| 平台 | 产物 | 备注 |
| --- | --- | --- |
| Linux x64/arm64 | `.deb`、`.rpm`、`.AppImage` | deb 声明 `libgtk-3-0/libsecret-1-0/libmpv2`；rpm 声明 `gtk3/libsecret/mpv-libs` |
| Windows x64 | `zip` + `setup.exe`（Inno Setup） | 免管理员安装到 `%LOCALAPPDATA%\Programs\HanphoneBlog`（ASCII 路径）；zip 为绿色版 |
| Windows x64（实验） | `.msi`（WiX，手动 `msi=true`） | 未签名；需 Windows 真机验证 |
| Windows arm64 | zip（手动 `arm_windows=true`） | Flutter 3.50 支持 windows-arm64；第三方插件需 arm64 DLL |
| macOS | `hanphone-blog-macos.dmg` | 未签名会被 Gatekeeper 拦截 |
| Android | `hanphone-blog-app-arm64.apk` | 与原生 APK 资产名区分 |
| iOS | TestFlight → App Store | 需 Apple 账号 + 备案 |

### 9.1.1 Windows 图标

Windows / Linux / macOS 桌面端统一使用自绘标题栏；标题栏和任务栏只接受固定小尺寸，1024px 原图无法原分辨率显示。现在的约定：

- 桌面端标题栏使用自绘 `WindowCaption`，**不显示图标**；只保留标题和系统窗口按钮。Linux runner 默认 `GDK_BACKEND=x11`（Wayland 原生会话可能不出窗口）。
- 任务栏使用 material 仓库的 1024 头像原图（`tool/icon/zhuxun-1024.png`），**不裁切**，只去掉最外层白底；ICO 只嵌入 256px（Windows shell 上限），由系统缩放到任务栏尺寸。
- 不再生成 16/20px 简化标记。修改源图后执行：

```bash
cd flutter
dart run tool/make_avatar_icon.dart
```

### 9.2 版本与 Release 规则（重要）

原生 App 的「检查更新」读 `releases/latest`，只认 `vX.Y.Z` 原生 Release。Flutter 发布如果被标成 Latest，原生用户就会拿到「没有 APK」的版本。

规则：

1. Flutter tag 用 `app-vX.Y.Z`，原生继续用 `vX.Y.Z`；两者不共用 commit。
2. Flutter Release **不设为 Latest**，Latest 始终留给原生 APK。也**不要标 pre-release**：客户端检查更新时会跳过 draft/prerelease，标了就等于这个版本永远收不到。
3. 资产命名是唯一规则：`hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>`。客户端按平台 + ABI 推导资产名，**不依赖资产列表顺序**；有架构标记但都不匹配时宁可打开 Release 页面，也不下错架构的包。
4. 每个 Release 附 `manifest.json` + `SHA256SUMS-<版本>.txt`（`dart run tool/release_manifest.dart` 生成）。
5. 更新检查先走 Release 列表 API，失败/为空回退 `releases.atom`；拿到 tag 后按规范名拼下载地址。GitHub 批量删 Release 导致索引失步时，检查更新仍可用。
6. 桌面 arm64（`arm_linux` / `arm_windows`）必须用 `channel: master` 装 SDK：stable 不发布桌面 arm64 归档。
7. 发布后用 `gh api repos/HanphoneJan/hanphone-blog/releases --jq '.[].tag_name'` 确认索引收录；缺失时在网页 Edit release → 原样 Update release。

---

## 10. 风险登记

| 风险 | 影响 | 应对 |
| --- | --- | --- |
| Linux 无内置 WebView | 照片墙 / HTML 文库体验降级 | 外链浏览器；M0 就确定策略，不在页面上留死路 |
| 桌面无推送 | 关掉 App 收不到通知 / 热点 | 前台轮询 + 本地通知；产品文案写清 |
| keyring 不可用 | 无法保存 refresh token | 捕获后降级「仅本次登录」，不落明文 |
| Windows 协议未注册 | OAuth 回跳失败 | 运行 `tool/register_scheme_windows.ps1`（HKCU）；或 MSIX |
| 插件成熟度 | inappwebview / audio_service 桌面端坑 | M0 做 spike：media_kit 播放、scheme 唤起、通知各跑一遍 |
| 中文字体缺失 | 方块字 | 构建机安装 Noto CJK，发行包写依赖 |
| 服务器 2C2G | 图片 / 视频打爆带宽 | 列表只用 `thumbPath`，上传压缩（EXIF 转正 + 长边 1600 + JPEG 85） |
| Release latest 冲突 | 原生更新失败 | 见 §9.2 |
| App Store UGC 审核 | 上架被拒 | 举报 / 屏蔽 + 用户协议 + 内容过滤说明 |
| 双端功能漂移 | 行为不一致 | 以 `web/` + `android/HANDOVER.md` 为事实来源；接口清单共享 |

---

## 11. 待确认

1. **Windows 安装形态**：zip 绿色版（简单）还是 MSIX（通知与协议激活更完整）？建议先 zip，M3 后评估。
2. **桌面托盘常驻**：是否需要在关闭窗口后继续收通知 / 播音乐？影响托盘与通知实现。
3. **iOS 时间点**：是否需要尽早准备 Apple 账号与备案（审批周期长于开发）？
4. **Flutter 版是否进 CI 必过**：建议 M0–M1 先只告警，M2 起设为必过。

---

## 12. 与原生端的对应关系（便于移植）

| 原生 | Flutter |
| --- | --- |
| `data/api/ApiClient.kt` | `core/net/dio_client.dart` + 拦截器 |
| `data/auth/TokenStore.kt` | `core/auth/token_store.dart` |
| `data/cache/MemoryCache.kt` / `ContentStore.kt` | `core/cache/` |
| `data/repo/Repos.kt` | `data/repo/*.dart` |
| `data/model/Models.kt` | `data/model/*.dart`（手写不可变类） |
| `ui/*/XxxViewModel.kt` | `features/*/xxx_view_model.dart`（Riverpod） |
| `ui/App.kt` 的导航与登录副作用 | `app/router.dart` + `app/app_shell.dart` |
| `core/AuthBridge.kt` | `core/platform/web_embed.dart`（仅移动 / macOS 生效） |
| `util/DeepLink.kt` | `core/deeplink.dart`（纯函数） |
| `playback/MusicPlaybackService.kt` | `core/platform/audio_engine.dart` |
| `data/push/PushRegistrar.kt` | `core/platform/notifier.dart` + FCM 插件（仅移动） |

移植原则：**先抄接口与字段，再谈抽象**。原生的 144 个文件、3 万行是最快的需求文档，不要重新读后端源码推导。

---

## 13. 执行记录

### M0（2026-12-01）

- 工具链：Flutter **3.50.1** / Dart **3.14.0**；Material 走 `material_ui` 1.12；Riverpod 3.5 / go_router 18 / dio 5.11。
- 工程：`flutter/` 五平台模板；应用 id `cn.hanphone.blog.app`；显示名「云林有风」；`pagenum` 等接口约定按原生 1:1 移植。
- 已实现：主题与三档外壳、`Result` 拦截器与 401 单飞续期、SecureStore（Linux 纯 Dart Secret Service）、内存/磁盘缓存、首页真实数据、骨架/空态/错误态、38 个测试、Linux release 构建。
- 验证：`flutter analyze` 0 issue；`flutter test` 38 passed；`flutter build linux --release` 成功，二进制可启动（X11 后端）。
- 偏差：
  1. 模型改手写（见 §5.7），不引 freezed / build_runner。
  2. Linux 安全存储用 `flutter_secure_storage_linux_secret_service`（纯 Dart D-Bus），不依赖 libsecret 头文件；keyring 缺失时降级为会话内存储。
  3. `core/platform` 只落 `PlatformCapabilities` 与 `LinkOpener`，其余能力接口随对应里程碑补。
- 待办：CI 首次 push 后确认 Linux/Windows 构建；Android 真机与 Windows 实机冒烟；M1 逐页实现。

### M1（2026-12-01）

- 已实现：首页筛选 / 归档 / 排序 / 分页 / 最近随笔；文章详情（Markdown、评论、点赞、收藏、相关推荐）；随笔列表与详情；搜索（类型 + 防抖 + 高亮）；项目；文库（文件夹树 + MD 预览）；极简登录。测试 51 个，Linux release 构建 + 启动通过。
- **关键发现（Material 生态分叉）**：Flutter 3.50 的 `package:flutter/material.dart` 与 `package:material_ui` 是两个不同的 `ThemeData`。只依赖旧 `flutter/material` 的第三方包（如 `flutter_markdown_plus`）在 `material_ui` 应用里会出现类型/运行时 Theme 缺失问题。
  方案：Markdown 改用依赖 `material_ui` 的 **gpt_markdown**，并在 `MaterialApp.router` 的 `builder` 挂一层 `MaterialUiCompatibilityBridge`（已废弃的官方过渡工具），给仍在用旧 Material 的子树提供 `Theme` 与 `MaterialLocalizations`。
- 偏差：登录只做了用户名 + 密码（注册 / 找回 / OAuth / 资料 / 通知 / 收藏页顺延 M2），因为点赞 / 评论 / 收藏需要登录闸门。
- 待办：与 `web/` 真机逐页对照；草稿缓存；M2 账号与社交。

### M2（2026-12-01）

- 已实现：注册 / 找回密码（验证码 60s、密码规则）、GitHub / Google OAuth（app_links + 一次性 code 去重）、资料编辑（头像上传 / URL、邮箱验证码、改密）、通知页（分页 / 未读 / 已读 / 全部已读 / 60s 轮询角标）、收藏页（三类 Tab + 全局乐观态）、登录设备（下线 / 本机退出）。
- 验证：`flutter analyze` 0 issue；58 个测试；`flutter build linux --release` 成功并可启动；OAuth 授权 URL 返回 302 到 GitHub；`tool/register_scheme_linux.sh` 用 `xdg-mime query default x-scheme-handler/hanphone` 验证注册成功。
- 平台前提：Android/iOS/macOS 已声明 `hanphone` scheme；Linux 需先跑注册脚本（脚本已加 `~/.config` 兜底）；Windows 用 HKCU 注册脚本。
- 待人工：用真实账号在浏览器走完 GitHub / Google 授权回跳；通知 / 收藏 / 设备的真实数据回归。

### M3（2026-12-01）

- 已实现：`window_manager` 最小尺寸与位置/尺寸记忆；Linux deb 打包（desktop、图标、scheme、wrapper）；更新检查（`app-v` + 语义化版本 + 平台资产）；Windows scheme 注册脚本；CI 产出 deb。
- 验证：`flutter analyze` 0 issue；59 个测试；`flutter build linux --release` 成功；deb 产出 11MB 并解包运行 6s 无崩溃；`dpkg-deb -I/-c` 核对 control 与文件清单；AppImage 23MB 启动验证；`xdg-open hanphone://…` 成功把 URI 传给 App；CI YAML 解析通过。后续在 Debian trixie 容器 `apt install` 实测通过，Xvfb 下截图：

![Linux 桌面首页](assets/home-desktop.png)
- 偏差：MSIX 未做（可选）；Windows 用 `register_scheme_windows.ps1` 注册 scheme，运行实例转发（app_links main.cpp）未做，冷启动回跳可用。
- 待补：MSIX。

### M4（2026-12-01）

- 已实现：热点聚合三视图（分类热点流、7 种模态榜单 + 趋势 sparkline、搜索选模型 + 指标对比表 + 分享链接）；留言板（匿名/登录、楼层回复）；友链列表与申请（表单或粘贴文本）。
- 验证：`flutter analyze` 0 issue；64 个测试；Linux release 构建通过；Dio 的 List 查询参数确认为 `ListFormat.multi`（`/hot/models/compare?keys=a&keys=b`）。
- 偏差：真机宽屏对照未做；榜单 sparkline 只画 `/hot/leaderboards/trend` 返回的 Top 5（其余模型不显示）。`normalized` 与默认六家已在本轮补齐。
- 真实联网核对：已在 Debian 容器内用 Xvfb 截图核对热点流 / 榜单 / 对比表（见下方视觉验收）。

### M5（2026-12-01）

- 已实现：socket.io 常连（登录即连、25s 心跳、重连重新认证与拉历史）、公共聊天室、普通用户与博主私信、管理员收件箱（在线/最后在线/未读）、已读回执、本地缓存秒显、底部「消息」Tab 未读角标。
- 协议：`authenticate` 裸 token；`publicMessage`/`userMessage` 发字符串，`adminMessage` 用 List 发两个参数（Dart 的 `emit` 会展开 Iterable）；`markConversationRead` 发 peerId；`conversationRead` 只标记自己发出的消息。
- 验证：`flutter analyze` 0 issue；68 个测试；Linux release 构建 + 启动通过。
- 偏差：`@AI` 流式事件未接（最终广播消息仍显示）；桌面不做 FCM，移动端推送去重留 M7。
- 待人工：两个账号（普通 + 管理员）双端联调聊天与已读回执。

### M6（2026-12-01）

- 已实现：`media_kit` 音乐库（歌单、歌词解析/翻译合并/当前行高亮 + 自动滚动、进度拖动、0.5–2.0 倍速、列表/单曲/随机）；按 track id 在播放时解析 BFF 地址；Linux deb 增加 `libmpv2` 依赖。本轮同时补齐 M4 名称归一开关与 M5 公共聊天室 `@AI` 流式。
- 验证：75 个测试；`flutter analyze` 0 issue；Linux release / deb / AppImage 构建与启动通过；**真实播放**：本地解包 libmpv 后 `MUSIC_SMOKE=1` 手动冒烟 8s，`position=0:00:07.6`、`duration=0:03:29`、`playing=true`；无 libmpv 时应用仍可启动，音乐页提示不可用；**Android debug APK** 构建通过（全 ABI），真机安装被系统限制拦截。
- 环境：本机没有 libmpv 系统包（无 sudo），验证时把 `libmpv2/libmpv-dev` 及 4 个缺失依赖解包到 `/tmp` 并设置 `LD_LIBRARY_PATH`；正式 deb 已声明 `libmpv2`。
- 验证补充：桌面托盘初始化成功（写入 `tray_icon.png`，nativeapi 提示当前 GNOME 无 StatusNotifierWatcher）；真机安装被 `INSTALL_FAILED_USER_RESTRICTED` 拦截，模拟器已验证后台/通知/媒体键；媒体通知卡的封面/标题/控制正常、媒体会话 position 持续更新；Dart 侧已在时长已知后发送带 duration 的 MediaItem（audio_service 的 MediaItem 只按 id 判等，之前同 id 更新会被吞），系统通知 dump 的 progress 仍为 0（SystemUI 媒体卡显示层，待真机复核），不影响后台播放与控制。播放中签名 URL 失效已做一次自动重解析续播。模拟器在测试后因 swiftshader 卡住 SIGSEGV，未影响产物。

### 界面与原生对齐（2026-12-01）

- 用户反馈：Flutter 安卓版与原生版设计差距明显（图标、对齐等），且四个 Tab 顶部重复显示页面标题。本轮按原生当前界面逐项对齐，不新增交互。
- 色板：`AppTheme` 改为显式 `ColorScheme`（Light/Dark），色值照搬 `android/.../ui/theme/Color.kt`；`fromSeed` 会生成另一套 tonal 色板，是「看起来不像原生」的主要来源。
- 导航：`AppShell` 底部栏改为自定义 54dp（Surface 阴影 8、图标 24、labelSmall、选中 primary、键盘弹出隐藏）；图标换成原生同款 filled `home/edit/email/person`；消息只显示红点，不显示数字。
- 四个 Tab 删除顶部标题：首页移除品牌标题与刷新按钮，搜索框内嵌筛选；随笔移除「随笔 / 记录碎片与想法」；消息移除「消息」标题，Tab 压到 34dp；我的移除「我的」标题。
- 首页：功能宫格改原生 Card + 圆形 `primaryContainer` 图标；文章卡改 16:9 封面顶置 + 分类胶囊 + 点赞/日期；最近随笔卡 220×208；骨架同步。
- 随笔：列表改原生朋友圈样式（头像 44 圆角方、蓝色昵称、正文 6 行 + 全文、九宫格、时间 + 三个 36dp 图标按钮）；移除卡片感与标题。
- 我的：居中头像 76 + 编辑角标、昵称/@用户名、统计卡（博客/随笔/项目/留言/文档 + 累计访问量）、原生入口行；新增 `/visit-count` 拉取（带内存缓存）。移除页内退出登录（设置页已有）。
- 消息：连接状态只在连接中/异常时显示，异常才出现「重连」；私信列表改原生行（44 头像 + 在线点 + 未读角标）。
- 头像默认改圆形（随笔列表保留圆角方），尺寸对齐原生：评论 36、通知/留言 40、私信列表 44、个人页 76。
- 验证：`flutter analyze` 0 issue；75 个测试通过；Android release APK 重建并安装真机，四个 Tab、首页长列表、深色模式截图核对；暗色背景/卡片/主色与原生一致。
- 启动图标：Android 自适应图标改为与原生共用同一张 1024 前景（`assets/icon_foreground.png`），`adaptive_icon_foreground_inset: 0`；此前插件默认 16% inset + 前景自带留白，导致 Flutter 图标明显比原生小。
- 头像清晰度：`Avatar` / `RemoteImage` 的 `cacheWidth` 改为按 `devicePixelRatio` 计算；之前固定 `size × 2`，在 2.75 dpr 的 76dp 头像上只解码 152px，必然发糊。
- 消息页：连接状态按原生头部布局（左侧公告入口，右侧 labelSmall：未登录 / 聊天室在线 N / 连接中… / 网络异常，点击重连），不显示重复页标题、圆点或独立重连按钮；发送按钮为原生 40dp 线性图标，空输入灰色禁用，输入胶囊 `surfaceContainerHigh`、单行 44dp。
- 隐私政策 / 服务条款：新增 App 原生页（`/legal/privacy`、`/legal/terms`），内容对齐 `android/.../ui/legal/LegalScreen.kt`，不打开 WebView/浏览器；新增 2 个 widget 测试（共 77 个）。

### 全页面原生对齐（2026-12-01）

- 目标：把 Flutter 端所有已实现页面按 `android/` 当前实现逐页对齐，而不是只改四个 Tab。
- 子页基础：44dp AppBar/16sp w600、Type.kt 字号行高、Avatar 首字占位、Empty/Error、列表 Footer、`resolveImageUrl` 统一。
- 文章详情：标题/元信息/封面的顺序与尺寸、阅读进度、底部点赞+评论输入+收藏+分享、评论行/空态、相关推荐 56×56、目录 FAB + 目录弹层（忽略代码块内的 # 行）。
- 随笔详情：头像 42 圆角方、Markdown 正文、单列原图（补 `essay.image`）、底部四项、评论弹窗。
- 登录/注册/找回：登录与注册拆页，字段顺序/邮箱验证码同行/无确认密码/圆心品牌图标；手机端编辑资料改 AlertDialog。
- 通知/收藏/留言：行结构、类型标签、右对齐时间、34dp 类型徽标、站长/回复内联、CommentInputBar。
- 友链：类型筛选 + 分组 + 推荐胶囊 + “前往”；申请页表单/文本双模式、头像与截图上传。
- 设置：外观（主题/背景/模糊）、数据管理、启动检查更新、关于卡片、中性退出；登录设备徽标/三段时间/下线规则。
- 搜索/项目/文库：SearchField、FilterChip、项目分组/卡片、文库文件夹/类型徽标/面包屑、MD 24h 磁盘缓存、浏览量只报一次。
- 热点：FilterChip 视图切换 + 名称归一、来源分组卡片、榜单趋势区块、对比三入口选择器/固定列宽表格/脚注、归一缓存 key。
- 音乐：整页播放器、歌词当前行与自动滚动、缓冲段/松手 seek、原生控制区、播放列表弹层。
- 聊天：未登录 gate 下移、公告、气泡分组/日期时间分隔/AI 配色/本人头像/仅组末已读、私信原位切换、输入栏安全区。
- 聊天连接修复：`socket_io_client 3.1.6` native Transports 只实现 WebSocket，但默认 `transports` 以 polling 开头，握手查询串写成 `transport=polling` 导致服务端挂起；显式 `.setTransports(['websocket'])` 后真机连接成功（生产日志 `认证成功: hanphone (ID: 1000)`）。
- 后端顺带修复：`chat-server` 公共历史 REST 路由从 `/api/public/history` 改为 `/chat-api/api/public/history`，与 nginx `/chat-api` 前缀及 chat-client 的调用一致；**2026-12-01 已部署生产并验证 200**。
- 原生 Android：聊天令牌续期修复发布 **v1.4.3**（versionCode 37）；骨架屏对齐发布 **v1.4.4**（versionCode 38，资产 `hanphone-1.4.4-android.apk`；该旧版本已删除）。
- 外部链接策略：除照片墙等独立应用外不使用 WebView；项目/HTML 文库/关于本站等走系统浏览器，服务条款/隐私政策为 App 原生页。
- 验证：`flutter analyze` 0 issue；87 个测试通过；Android release APK 重建并安装真机，逐页截图核对首页/筛选/归档/文章/随笔/搜索/项目/文库/文档预览/热点/榜单/对比/音乐/聊天/留言/通知/收藏/友链/申请/设置/外观/数据/登录设备/资料编辑/目录。
- 登录态复用（2026-12）：桌面登录页新增「使用网页登录状态」→ 网页 `/desktop-login` 生成 2 分钟一次性 code → `hanphone://oauth/callback` → `/oauth/app/exchange`；Linux runner 改为 GApplication 单实例，`xdg-open hanphone://…` 转发到已在运行的窗口（实测进程数仍为 1，App 收到 code 并回显后端校验结果）。详情页正文与随笔列表宽度改为 `readableContentWidth`（窗口宽 70%，最窄 760）；浮动返回键占用左侧空白，正文顶部留白 16（窄窗才让 56）。

### M7 准备（2026-12-01）

- 已完成不需要 Apple 账号的部分：iOS 后台音频模式、iOS/macOS `hanphone` URL Types、macOS Release 网络客户端与用户选择文件 entitlements（原 Release 缺 `com.apple.security.network.client`，正式包会无网络）、iOS/macOS/Windows 启动图标（`flutter_launcher_icons`）。
- 验证：`plistlib` 断言 entitlements 含 `network.client` 与 `files.user-selected.read-only`；iOS `Info.plist` 含 `UIBackgroundModes=audio`。
- 阻塞：macOS/iOS 构建需 macOS；签名、AASA（Team ID）、APNs 与上架需 Apple 开发者账号与备案。

### M7（macOS / iOS）



### Flutter 1.0.0（2026-12-02）

- 多平台首发 1.0：Linux deb/AppImage、Android release APK、Windows zip（CI），macOS/iOS 仍需 Apple 账号。
- 版本：`pubspec.yaml` 1.0.0+10，运行期 `AppConfig.version` 1.0.0；更新检查只认 `app-v*` Release，与原生 `v*` 分开。1.0.0 旧版本已删除，当前版本见 Flutter 1.1.3 / Android 1.4.5。
- 本次内容：桌面 SSO（复用网页登录态）、详情/随笔 70% 自适应宽度与浮动返回、骨架屏与真实内容同构、全页面 Android 对齐。

### Flutter 1.1.4（2026-12-03）

- 版本：`pubspec.yaml` 1.1.4+15，运行期 `AppConfig.version` 1.1.4；Release 不设为 Latest。
- 「我的」新增「技术文档」入口（`https://docs.hanphone.cn`，系统浏览器打开）；管理中心改为独立「管理」分组，与原生逐行对齐。
- 设置页精简：「外观 / 语言 / 数据管理 / 登录设备」去掉备注，只保留检查更新的版本号；移除「关于」区的客户端说明副标题；「关于本站」改为「关于我」。
- 我的页图标统一实心（管理中心、技术文档），修掉描边图标与其余入口不一致。
- 产物：Android 三架构 APK、Linux amd64/arm64 各 deb/rpm/AppImage、Windows amd64 zip + setup、Windows arm64 zip。
- 发布：https://github.com/HanphoneJan/hanphone-blog/releases/tag/app-v1.1.4（14 个资产：12 个安装包 + manifest/校验和，未设 Latest）。
- 发布流程改造：`app-v*` tag 推送触发全平台构建，`--require-release` 校验 12 个包齐全，CI 建 draft；`tool/finalize_release.sh` 校验名称/大小/sha256 后转正（原 `publish_release.sh` 已删除）。1.1.4 用 `workflow_dispatch -f tag=app-v1.1.4 -f update_existing=true` 补齐了首轮缺失的 arm64。

### Android 1.4.6（2026-12-03）

- versionCode 40 / versionName 1.4.6。
- 「我的」新增技术文档站入口；设置页去掉多余备注，「关于本站」改为「关于我」。
- 管理中心备注与 Flutter 统一为「内容 · 站点 · 文件」。
- APK：`hanphone-1.4.6-android.apk`；发布：https://github.com/HanphoneJan/hanphone-blog/releases/tag/v1.4.6（Latest）。

### Flutter 1.1.3（2026-12-03）

- 版本：`pubspec.yaml` 1.1.3+14，运行期 `AppConfig.version` 1.1.3；Release 不设为 Latest，也不标 pre-release。
- 发布/更新链路按 FlClash 的做法重做：资产统一命名 `hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>`，客户端按平台 + ABI 推导下载地址，不再依赖资产列表顺序；有架构标记但都不匹配时拒绝下别的架构。
- 每个 Release 附 `manifest.json` + `SHA256SUMS-<版本>.txt`（`tool/release_manifest.dart`），CI 的 `manifest` job 汇总各平台产物；新增 `tool/publish_release.sh`（生成清单 → 上传 → 校验索引）。
- 更新检查新增兜底：列表 API 失败/为空时读 `releases.atom`，再按规范名拼下载地址；原生 Android 端在 `/releases/latest` 失败时读网页 302 的 tag。
- 桌面 arm64 任务改用 `channel: master` 装 SDK（stable 不发布 Linux/Windows arm64 归档），本次尝试产出 Linux arm64 deb/rpm 与 Windows arm64 zip。
- Windows 更新优先下 `setup.exe`，旧包仍回退 portable zip。
- Android 12+ 启动图改为 1152 画布、图形只占中间 2/3（768px）：系统会裁成居中 192dp 圆，之前 1024 满幅版本不糊但外圈被裁。
- 产物：Android 三架构 APK（`armv8` / `armv7` / `amd64`）、Linux amd64 deb/rpm/AppImage、Linux arm64 deb/rpm/AppImage、Windows amd64 zip+setup、Windows arm64 zip、manifest 与校验和。
- 发布：https://github.com/HanphoneJan/hanphone-blog/releases/tag/app-v1.1.3（14 个资产：12 个安装包 + manifest/校验和，未设 Latest）

### Flutter 1.1.2（2026-12-02）

- 版本：`pubspec.yaml` 1.1.2+13，运行期 `AppConfig.version` 1.1.2；Release 仍不设为 Latest。
- 首页筛选改为覆盖层：不推动主内容，未覆盖区域加遮罩；Flutter 与原生 Android 的筛选面板背景统一为 `surfaceContainerLowest`。
- 分发按 CPU 架构拆分：Android arm64 / armv7 / amd64；Linux / Windows 本轮只有 x64，arm64 任务已保留但 Flutter 3.50.1 官方 SDK 不提供对应架构；更新检查用 `Abi.current()` 选择资产。
- 产物：Android 三架构 APK、Linux amd64 deb/AppImage/rpm、Windows x64 zip + setup。1.1.3 发布后该版本已删除。
- Release tag 指向独立的文档提交，不与 `v1.4.5` 共用 commit。GitHub 批量删除 Release 后可能索引失步；修复时在网页逐个 Edit release → 原样 Update release（API PATCH 无效），仍空再找 Support reindex。

### Android 1.4.5（2026-12-02）

- versionCode 39 / versionName 1.4.5。
- 首页筛选面板颜色与主区域背景统一为 `surfaceContainerLowest`。
- APK：`hanphone-1.4.5-android.apk`；发布：https://github.com/HanphoneJan/hanphone-blog/releases/tag/v1.4.5

### Flutter 1.1.1（2026-12-02）

- 版本：`pubspec.yaml` 1.1.1+12，运行期 `AppConfig.version` 1.1.1；Release 仍不设为 Latest。
- 桌面端（Windows / Linux / macOS）统一使用自绘标题栏，原生标题栏不显示 16px 图标；Linux runner 默认 `GDK_BACKEND=x11`。
- Windows 任务栏使用 material 仓库 1024 头像原图，不裁切、仅去白底，单个 256px ICO。
- 删除侧栏「多端预览」文案，只显示版本号。
- Android 12+ 启动画面改用 1024 原图 `splash_icon.png`，不再放大 108dp adaptive icon；通用 APK 含 3 ABI，分 ABI 后 arm64 约 37.5MB。
- 产物：Linux deb + AppImage、Android release APK、Windows zip + setup.exe（CI）。该旧版本已删除。

### Flutter 1.1.0（2026-12-02）

- 版本：`pubspec.yaml` 1.1.0+11，运行期 `AppConfig.version` 1.1.0；更新检查仍只认 `app-v*`，Release 不设为 Latest，避免原生 `releases/latest` 拿到 Flutter 包。
- 内容：M9 多语言与主题自定义、语言切换即时重建、数据管理按功能统计/清理、140% 文本下随笔卡片适配。
- 产物：Linux deb + AppImage、Android release APK（109.7MB）、Windows zip（CI）。该旧版本已删除。
- 真机：realme `23049RAD8C` 验证语言切换、深色、玻璃、字体、文本缩放与缓存清理；`flutter analyze` 0 issue、117 例测试通过。

### M8 管理中心（2026-12-02）

- 已实现：14 个模块（概览、访客、随笔、博客、评论、文库、标签、分类、友链、项目、文件、个人、用户、聚合数据）+ 管理入口/权限闸门。
- 网络：`admin_file_api.dart` 使用独立 Dio（Token、180s、401/403 续期）；`error_mapper` 兼容 TokenInterceptor 的 `{msg}` 与 admin-file 的 `{error}`。
- 内容编辑：博客为 Markdown 源码 + 预览；封面/正文插图/随笔附件/分类图/友链图/项目封面/个人配图/用户头像均支持本地上传或 http(s) URL；图片上传前压缩长边 1600 / JPEG 0.85。
- 数据：博客 payload 回传全部 boolean 与完整 tags；随笔新建后单独发布；友链同时回传 `url`/`linkUrl` 且不传 `applyText`；PersonInfo 可选字段空串；友链/项目新建不带 id=0。
- 偏差：
  1. 不做 WYSIWYG（Flutter 无 richeditor 等价物），改为源码 + 预览。
  2. 文件管理根目录禁用上传（避免落到 `blog` 后根列表看不到）；目录删除仍 recursive。
  3. 头像沿用公共 `upload/avatar`，其余后台图片走 admin-file。
  4. 聚合数据「执行重建」与访客清理保留真实操作，但 QA 默认只做预演/只读；执行前需用户确认。
- 验证：`flutter analyze` 0 issue；`flutter test` 108 passed（新增 admin 模型/payload/权限闸门测试）；`flutter build linux --release` 与 `flutter build apk --release` 成功；待管理员账号在桌面/真机逐页走真实接口。
- 文档：`flutter/README.md`、`AGENTS.md` 已同步；Android 端过期的「评论无鉴权」「详情需重新构建」注释已删除。

#### M8 真机/桌面 QA（2026-12-02）

- 桌面（Linux X11）与 realme `23049RAD8C` 均使用管理员账号登录并逐页打开。
- 已验证真实数据：站点概览（文章 45 / 阅读 1.9w / 评论 7 / 点赞 2）、访客（UV 386 / PV 1212、IP 列表）、标签（文章数）、分类（分类图）、评论、随笔列表/编辑（9 个附件）、博客列表/编辑（分类、标签、封面、Markdown）、文库列表、文件管理（根目录/`blog`/新建目录/recursive 删除）、个人中心（信息/技能列表）、用户列表、聚合数据（10/10 信源正常）。
- **发现并修复**：Dio 直接拼接 `baseUrl + path`，`AppConfig.fileBase` 无结尾斜杠时文件管理请求变成 `https://hanphone.topfiles`，真机报「无法连接服务器」。`ApiClient._build` 已统一补 `/`；修复后文件管理根目录/目录浏览/新建目录/删除均正常。
- 修复后补充验证：在真机 `qa-upload` 测试目录上传 120KB PNG，上传成功并生成 `320w` 缩略图变体；随后 recursive 删除该目录，服务端测试文件一并清理。博客创建/删除、分类选择也已通过真实接口验证。
- 测试数据：真机新建博客「Flutter」与文件目录 `flutter-qa-test` 已删除；未修改生产文章。
