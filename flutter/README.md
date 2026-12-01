# 云林有风 · Flutter 多端客户端

一套 Dart 代码覆盖 Linux / Windows / macOS / Android / iOS，与 [`android/`](../android) 原生客户端**并存**（不替代它）。计划、决策与里程碑见 [`docs/flutter/PLAN.md`](../docs/flutter/PLAN.md)。

> 当前进度：**M0–M6 完成**；Linux / Android / Windows 已出包，Android 已装真机验证。macOS/iOS 因没有 Apple 开发者账号按用户要求跳过；后台管理不在此客户端。

## 已实现

**M0 · 骨架**

- Light / Dark 两套主题（色板逐项照搬原生 `Color.kt`：主色 `#2563EB`），三档响应式外壳（底部 Tab / 图标轨 / 侧栏）
- `dio` 网络层：`Result<T>` 解码、服务端文案映射、`X-Request-Id`、debug 日志
- 鉴权：`md5(明文)`、`Token` / `Bearer` 两套头、access 过期单飞刷新 + 401 重放一次、JWT `exp` 检查
- 三层缓存：内存 LRU → 磁盘 JSON → 网络，首页冷启动秒显后静默刷新
- 安全存储：移动 Keystore/Keychain；Linux 用纯 Dart Secret Service 实现，keyring 不可用降级「仅本次登录」

**M1 · 阅读主线**

- 首页：最新 / 归档、排序、分类 / 标签 / 年份筛选、分页 + 无限滚动、最近随笔
- 文章详情：Markdown、点赞、收藏、评论发布与回复、相关推荐、复制链接
- 随笔：朋友圈式列表、九宫格缩略图、详情、点赞、评论与楼层回复
- 搜索：全部 / 博客 / 随笔 / 项目 / 文档，350ms 防抖，关键词高亮
- 项目：类型筛选、大卡片 + 自适应网格、系统浏览器打开
- 文库：文件夹树、类型筛选、MD 应用内预览，HTML / PDF / DOCX 走系统浏览器

**M2 · 账号与社交**

- 登录 / 注册 / 找回密码（邮箱验证码 60s、密码规则、md5、注册后自动登录）
- GitHub / Google 第三方登录（系统浏览器 + 一次性 code 去重兑换）
- 资料编辑：昵称、头像（上传或填 URL）、邮箱验证码、改密
- 通知：列表 / 分页 / 未读角标（60s 轮询）/ 单条已读 / 全部已读
- 收藏：全局收藏态（乐观更新、失败回滚），博客 / 随笔 / 文档三类 Tab
- 登录设备：列表 / 下线 / 本机退出

**M3 · 桌面交付**

- `window_manager`：最小 900×600，记住窗口位置与大小（最大化只记标记）
- Linux deb：`tool/package_linux.sh` 产出安装包，自带 desktop 文件、512 图标与 `hanphone://` MimeType
- Windows zip 由 CI 产出；scheme 注册脚本见 `tool/register_scheme_windows.ps1`
- 设置 → 检查更新：只认 `app-v` 前缀、语义化版本比较、优先平台资产（deb/zip/dmg）
- 外链一律系统浏览器

**M4 · 富内容**

- 热点聚合：分类热点流、7 种模态榜单（含趋势 sparkline）、模型搜索对比表（能力/价格/上下文，最优值高亮）+ 分享链接
- 留言板：匿名 / 登录身份、楼层回复、底部输入条
- 友链：列表 + 申请（表单或粘贴文本），提交后等待审核

**M5 · 聊天**

- socket.io 常连（登录即连、25s 心跳、重连重认证并拉历史）
- 公共聊天室：历史、发送、在线人数、消息删除
- 私信：普通用户与博主、管理员用户收件箱（在线 / 最后在线 / 未读）
- 已读回执、未读角标（底部「消息」Tab）、聊天室 / 私信 / 用户列表本地缓存秒显

**M6 · 音乐库**

- `media_kit` 播放（Linux 依赖系统 libmpv）、歌单、歌词解析 / 翻译合并 / 当前行高亮 + 自动滚动
- 进度拖动、0.5–2.0 倍速、列表 / 单曲 / 随机；离开页面继续播放
- 播放地址按 track id 实时向 BFF 解析
- 移动端后台播放：`audio_service` + `audio_session`（Android 前台服务 / 通知控制，iOS 后台音频）；API 35 模拟器已验证后台播放与媒体键
- 桌面托盘：显示窗口 / 播放暂停 / 上一首 / 下一首 / 退出（GNOME 需 AppIndicator 扩展，KDE/Ubuntu 默认可用）
- 启动图标：Android 自适应 / iOS / macOS / Windows 均由站点 PWA 图标生成（`flutter_launcher_icons.yaml`）

## 与原生设计对齐

2026-12-01 做了一轮逐项对照（以 `android/` 当前界面为准），不是另起一套视觉：

- **色板**：不再用 `ColorScheme.fromSeed`，Light/Dark 的每个角色直接取 `android/.../ui/theme/Color.kt`（它也映射 `web/.../globals.css`），避免同一页面两种蓝、两种底色。
- **底部导航**：自定义 54dp 白底栏，filled 图标（首页 / 随笔 / 消息 / 我的），选中只换主色；「消息」只有红点、不显示数字；键盘弹出时隐藏。
- **四个 Tab 去掉页标题**：首页、随笔、消息、我的顶部不再重复页面名，直接进入内容（首页顶部只保留搜索框 + 筛选）。
- **首页**：搜索胶囊内嵌筛选按钮、3 列功能宫格（圆形 `primaryContainer` 图标）、最近随笔 220×208 卡片（封面 92 + 三行正文 + 日期/点赞）、文章卡改封面 16:9 顶置。
- **随笔**：朋友圈式扁平列表（头像 44 圆角方、蓝色昵称、正文 6 行 + 全文、九宫格、底部时间 + 点赞/评论图标）。
- **我的**：居中头像 76（编辑角标）、昵称/@用户名、站点统计卡（含累计访问量）、原生样式入口行（标题 + 右侧说明）。
- **消息**：紧凑 34dp Tab（聊天室/私信），连接状态只在异常时提示；私信列表头像 44 + 在线点、未读数字角标。
- **头像**：默认圆形（随笔列表保留 8dp 圆角方形），尺寸与原生一致（评论 36、通知/留言 40、私信列表 44）。
- **骨架**：文章骨架改为 16:9 封面 + 文本行；随笔骨架改为头像 + 文本 + 九宫格。
- **启动图标**：Android 自适应图标与原生共用同一张 1024 前景（`assets/icon_foreground.png`），并把 `flutter_launcher_icons` 的 foreground inset 设为 0；不再出现 Flutter 版图标被额外缩小的现象。
- **头像清晰度**：`Avatar` / `RemoteImage` 的 `cacheWidth` 按设备像素比计算（之前固定 2× 逻辑尺寸，2.75 dpr 真机上会被放大发糊）。
- **消息页**：顶部连接状态改为固定 26dp 细条（在线 N 人 / 正在连接 / 连接失败 + 重连），不再因状态出现/消失顶动 Tab；发送按钮改原生样式（40dp 线性发送图标，空输入时灰色禁用，有内容时主色）。
- **隐私政策 / 服务条款**：改为 App 原生页面（`/legal/privacy`、`/legal/terms`），内容只描述客户端实际行为，不打开 WebView 或浏览器。

## 构建与产物

### Android

```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

- 包名 `cn.hanphone.blog.app`，与原生 `com.hanphone.blog` 独立，可共存
- 当前 `0.7.2`（versionCode 9），**debug 签名**，可直接安装/覆盖升级；上架需替换为正式 keystore
- 本地产物：`build/package/hanphone-blog_0.7.2_android-release.apk`（97MB）
- 已在 realme `23049RAD8C` 真机安装启动，`logcat` 无 FATAL
- CI 另出 debug APK（`hanphone-blog-android-debug`）

### Windows

Windows 包由 GitHub Actions 构建（Linux 无法交叉编译）：

```bash
gh run list --workflow=flutter.yml --limit 5
gh run download <run-id> -n hanphone-blog-windows-x64 -D /tmp/win
```

- 产物：`hanphone-blog_0.7.2_windows-x64.zip`（25MB），解压后运行 `hanphone_blog.exe`
- 内容：`hanphone_blog.exe`、`libmpv-2.dll`、`flutter_windows.dll`、全部插件 DLL 与 `data/`
- 未签名，Windows SmartScreen 会提示；未在 Windows 真机运行过（编译由 CI 验证）
- 最近成功 run：[46574750863](https://github.com/HanphoneJan/hanphone-blog/actions/runs/46574750863)（Windows 5m43s）

### Linux

```bash
flutter build linux --release
./tool/package_linux.sh --skip-build   # deb + AppImage（需要 linuxdeploy）
APPIMAGE_EXTRACT_AND_RUN=1 ./build/package/hanphone-blog_0.7.2_amd64.AppImage  # 无 FUSE 时
sudo apt install ./build/package/hanphone-blog_0.7.2_amd64.deb
```

- deb 自带 desktop、512 图标与 `hanphone://` MimeType；安装后自动注册 scheme
- AppImage 不安装 desktop 文件，需要时用其自带的 desktop 手动关联 scheme
- 音乐播放依赖系统 `libmpv2`（deb 已声明依赖）
- 已在 Debian trixie 容器 `apt install` 验证，并用 Xvfb 截图（`docs/flutter/assets/`）

### macOS / iOS

用户没有 Apple 开发者账号，按用户要求**跳过**签名、TestFlight 与上架。GitHub 的 macOS runner 可以做无签名编译（`workflow_dispatch` 传 `apple=true`），但无法分发；本轮未执行。

### CI

`.github/workflows/flutter.yml`：

- 任意分支改动 `flutter/` 都会触发（`branches: ['**']`）
- Linux：analyze / test / Linux release / deb + AppImage / debug APK
- Windows：release 构建并压缩 zip
- Apple：仅手动触发且 `apple=true` 时运行（无签名 macOS/iOS）

## 开发

要求 Flutter **3.50.1**（Dart 3.14），版本固定在 `.fvmrc`。

```bash
cd flutter
flutter pub get
flutter run -d linux        # 或 -d windows / -d <android-device>
flutter analyze
flutter test
flutter build linux --release
```

Linux 桌面依赖（Debian/Ubuntu）：

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev
```

本机没有 keyring 时安全存储会降级；如需完整功能安装 `libsecret-1-0` 并保持 gnome-keyring / KWallet 运行。音乐播放需要系统 `libmpv2`（deb 已声明依赖；直接跑 bundle 时 `sudo apt install libmpv2`）。

**第三方登录需要先注册 `hanphone://` scheme**（Linux 开发期）：

```bash
./tool/register_scheme_linux.sh   # 默认注册 build/linux/x64/release/bundle/hanphone_blog
xdg-mime query default x-scheme-handler/hanphone
```

Windows 用 `tool/register_scheme_windows.ps1` 写入 HKCU（zip 不含安装器）；Android / iOS / macOS 已在清单里声明。

> **Flutter 3.50 起 Material 组件移出 framework**：统一 `import 'package:material_ui/material_ui.dart';`，`package:flutter/material.dart` 已弃用。
>
> 只依赖旧 Material 的第三方包由 `MaterialApp.router` 根部的 `MaterialUiCompatibilityBridge` 桥接（官方过渡工具，已标记 deprecated）。Markdown 用依赖 `material_ui` 的 **gpt_markdown**；不要换回 `flutter_markdown` / `flutter_markdown_plus`，两者的 `ThemeData` 不是同一类型。

## 目录

```
lib/
  app/          MaterialApp.router、三档断点外壳、路由
  core/         net、auth（含 OAuth）、cache、platform、theme、utils、deeplink
  data/         api（BlogApi / AuthApi）、model、repo
  features/     home / article / essay / search / project / docs / hot / chat / music
                auth / profile / notification / bookmark / message / friendlink / settings
  ui/           共享组件（Markdown、骨架、空态、错误、图片、头像）
test/           纯 Dart 单测 + widget 测试（75 个，另有 1 个手动播放冒烟）
linux/ windows/ macos/ android/ ios/
```

规则：`features/*` 只依赖 `data/repo`、`ui`、`core`，feature 之间不互相 import；平台差异只出现在 `core/platform/`。

## 接口约定（从 Android 端继承，改动前必读）

- 登录/注册/改密的密码先 `md5(明文)`；后端校验 `bcrypt(md5)`。验证码 / 重置密码失败时后端可能仍返回 `flag=true`，必须同时校验 `code`。
- 博客 REST 用 `Token` 头，聊天 REST 用 `Authorization: Bearer`。
- 所有响应是 `{ flag, code, message, data }`；`flag=false` 直接展示 `message`。
- 分页基准不统一：`/blogs` 用 `pagenum`（1 起始），`/types`、`/tags` 用 Spring `page`（0 起始），`/essays`、`/messages` 用 `page` + `pageSize`（1 起始）——统一走 `ApiPaging`。
- access 30 分钟、refresh 90 天；刷新必须单飞，`/login`、`/auth/*`、`/oauth/*`、`/chat-api/**` 不触发刷新。
- 日期字段可能是毫秒数、数字字符串、ISO 字符串或 `null`，一律走 `parseApiDate`；可空字段不要写死非空。
- 图片列表只用缩略图（`thumbPath` / 服务端 WebP），原图单张可达十几 MB。
- 文库文件 URL = `https://hanphone.top/{docNamespace}/{filename 最后一段}`，逐段 URI 编码；目录层级来自 `docNamespace`。
- 收藏的 key：BLOG/ESSAY 是数值 id 字符串，DOC 是 docId。

## 平台差异

| 能力 | 现状 |
| --- | --- |
| 桌面内置 WebView | 不做：Linux 无官方实现，照片墙 / HTML 文库走系统浏览器 |
| 桌面推送 | 不做：未读数每 60s 轮询 + 本地提示；推送留给移动端 |
| OAuth 回跳 | 自定义 scheme；Linux 用 `tool/register_scheme_linux.sh`，Windows 用 `tool/register_scheme_windows.ps1`（zip 不含安装器） |
| 更新 | 桌面检查 `app-v` Release → 优先平台资产，回退 Release 页面；Android 目前用 APK 覆盖安装；iOS 未做（无 Apple 账号） |
| Android 包名 | `cn.hanphone.blog.app`，**不声明 App Links**，避免与原生 `com.hanphone.blog` 抢深链 |

## 构建依赖下载（网络受限时）

- `media_kit_libs_linux` 首次构建会从 GitHub 下载 `mimalloc-2.1.2.tar.gz`（MD5 `5179c8f5cf1237d2300e2d8559a7bc55`）；失败时手动下载后放到 `build/linux/x64/release/mimalloc-2.1.2.tar.gz` 再构建。
- Android 的 `media_kit_libs_android_audio` 会下载 4 个 libmpv jar 到 `build/media_kit_libs_android_audio/v1.1.8/`；失败时用 `curl` 预下载（MD5 见插件 `android/build.gradle`）。
- Gradle wrapper 用 `9.6.0-bin`，需要能访问 `services.gradle.org`（本机已有缓存）。

## 音乐播放冒烟（手动）

```bash
# 需要系统 libmpv（或把 libmpv 解包目录加到 LD_LIBRARY_PATH）
MUSIC_SMOKE=1 flutter test test/manual/music_smoke_test.dart
```

## 验证提示

- 本机是 GNOME Wayland 时，Flutter 默认后端可能不注册 X11 窗口；需要 `xwininfo` / 截图核对时用 `GDK_BACKEND=x11 ./hanphone_blog`。
- 截图前先确认屏幕未锁屏，否则 `ffmpeg -f x11grab` 只能拿到黑屏。

## 相关文档

- [多端计划与里程碑](../docs/flutter/PLAN.md)
- [Android 交接文档（接口与踩坑蓝本）](../android/HANDOVER.md)
- [长期登录 / OAuth](../docs/auth/README.md)
- [聊天协议](../docs/chat/android-protocol.md)
