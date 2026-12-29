# 云林有风 · Flutter 多端客户端

一套 Dart 代码覆盖 Linux / Windows / macOS / Android / iOS，与 [`android/`](../android) 原生客户端**并存**（不替代它）。通用架构、关键决策与发布运维见 [`docs/architecture.md`](../docs/architecture.md)、[`docs/decisions.md`](../docs/decisions.md)、[`docs/operations.md`](../docs/operations.md)。

> 当前进度：**M0–M6 + M8 管理中心 + M9 多语言与主题自定义完成**，所有已实现页面已按原生 Android 逐页对齐；Linux / Android / Windows 已出包，Android 已装真机验证。macOS/iOS 因没有 Apple 开发者账号按用户要求跳过。

## 已实现

**M0 · 骨架**

- Light / Dark 两套品牌主题（色板逐项照搬原生 `Color.kt`：主色 `#2563EB`），三档响应式外壳（底部 Tab / 图标轨 / 侧栏）；主题可在设置中扩展为自定义主色 / 风格 / 纯黑
- `dio` 网络层：`Result<T>` 解码、服务端文案映射、`X-Request-Id`、debug 日志
- 鉴权：口令按「明文 `password` + `passwordMd5` 标记」发送（后端 Argon2id，兼容老账号）、`Token` / `Bearer` 两套头、access 过期单飞刷新 + 401 重放一次、JWT `exp` 检查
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

- 登录 / 注册 / 找回密码（邮箱验证码 60s、密码规则、明文 + `passwordMd5` 口令协议、注册后自动登录）
- GitHub / Google 第三方登录（系统浏览器 + 一次性 code 去重兑换）；桌面「使用网页登录状态」SSO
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
- 私信语音 / 视频通话：WebRTC 全局覆盖层（Android/iOS；桌面不提供入口，仅接听/来电层可显示）
- 私信附件：系统文件选择器选文件（≤20MB）、Dio 进度上传、图片带 Bearer 预览并可全屏查看/保存原图、其他文件下载卡片（经 `saveDocFile` 保存）；模型 `FileMessageMeta` 与旧缓存兼容
- 已读回执、未读角标（底部「消息」Tab）、聊天室 / 私信 / 用户列表本地缓存秒显

**M6 · 音乐库**

- `media_kit` 播放（Linux 依赖系统 libmpv）、歌单、歌词解析 / 翻译合并 / 当前行高亮 + 自动滚动
- 进度拖动、0.5–2.0 倍速、列表 / 单曲 / 随机；离开页面继续播放
- 播放地址按 track id 实时向 BFF 解析
- 移动端后台播放：`audio_service` + `audio_session`（Android 前台服务 / 通知控制，iOS 后台音频）；API 35 模拟器已验证后台播放与媒体键
- 桌面托盘：显示窗口 / 播放暂停 / 上一首 / 下一首 / 退出（GNOME 需 AppIndicator 扩展，KDE/Ubuntu 默认可用）
- 启动图标：Android 自适应 / iOS / macOS / Windows 均由站点 PWA 图标生成（`flutter_launcher_icons.yaml`）

**M9 · 多语言与主题自定义**

- 主题模式（跟随系统 / 浅色 / 深色）、主题色（预设 + 自定义 HSV）、配色风格（鲜明 / 带色 / 柔和 / 单色）、纯黑模式
- 动画：Tab 切换（无 / 淡入 / 滑动，默认淡入：旧页 150ms 淡出 + 新页 200ms 淡入）、页面转场（跟随系统 / 淡入 / 滑动；Android/桌面跟随系统为 200ms/150ms 淡入淡出，iOS/macOS 保留 Cupertino）、减少动画
- 液态玻璃（关闭 / 标准 / 强化）：底部栏、侧栏、预览等玻璃表面；近似实现（BackdropFilter + 高光/边框），不铺列表行
- 字体：系统字体目录（Linux/Windows/macOS 枚举）+ 手填字体名；文本缩放 0.8–1.4
- 多语言：运行时中文 key 映射，当前支持简体中文 / English；新增页面用 `context.tr('中文')`，英文缺失自动回退中文。`L10nScope` 让语言切换即时刷新已缓存的 Tab 页面，无需重启。法律正文与服务端返回的错误文案仍为中文
- 默认设置仍保持原有品牌 light/dark 色板与布局；设置持久化在 `settings/settings.json` 的 `theme` / `locale`

**M8 · 管理中心（仅管理员）**

- 入口：「我的 → 管理中心」；非管理员直接访问 `/admin*` 只显示提示，不发请求
- 14 个模块：站点概览、访客、随笔、博客、评论、文库、标签、分类、友链、项目、文件管理、个人中心、用户、聚合数据
- 博客编辑器为「Markdown 源码 + 预览」；封面/插图/附件均支持本地上传或手填 http(s) URL
- 文件管理走 admin-file（独立 180s Dio，401/403 续期）；图片命名空间沿用 `blog/blogs`、`blog/type`、`blog/project`、`blog/personal` 等生产目录
- 桌面隐藏空 AppBar，使用浮动返回键；表单宽度上限 920

## 与原生设计对齐

2026-12-01 做了一轮逐项对照（以 `android/` 当前界面为准），不是另起一套视觉：

- **色板**：不再用 `ColorScheme.fromSeed`，Light/Dark 的每个角色直接取 `android/.../ui/theme/Color.kt`（它也映射 `web/.../globals.css`），避免同一页面两种蓝、两种底色。
- **底部导航**：自定义 54dp 白底栏，filled 图标（首页 / 随笔 / 消息 / 我的），选中只换主色；「消息」只有红点、不显示数字；键盘弹出时隐藏。
- **四个 Tab 去掉页标题**：首页、随笔、消息、我的顶部不再重复页面名，直接进入内容（首页顶部只保留搜索框 + 筛选）。
- **首页**：搜索胶囊内嵌筛选按钮、3 列功能宫格（圆形 `primaryContainer` 图标）、最近随笔 220×208 卡片（封面 92 + 三行正文 + 日期/点赞）、文章卡改封面 16:9 顶置。
- **随笔**：朋友圈式扁平列表（头像 44 圆角方、蓝色昵称、正文 6 行 + 全文、九宫格、底部时间 + 点赞/评论图标）。
- **我的**：居中头像 76（编辑角标）、昵称/@用户名、站点统计卡（含累计访问量）、原生样式入口行（图标 + 标题 + 箭头；仅「通知」有未读时显示「N 条未读」，其余入口不加副标题）。
- **消息**：统一会话列表（公共聊天室排在列表第一项 + 私信，无「聊天室 / 私信」双 Tab 与顶部公告栏）；点会话进入独立页面（不显示底部 Tab），私信头部只保留通话按钮。
- **头像**：默认圆形（随笔列表保留 8dp 圆角方形），尺寸与原生一致（评论 36、通知/留言 40、私信列表 44）。
- **骨架**：文章骨架改为 16:9 封面 + 文本行；随笔骨架改为头像 + 文本 + 九宫格；所有 `SkeletonBox` 由根部 `SkeletonPulseScope` 共享一个 1200ms 呼吸动画（不逐块开 Ticker）。
- **启动图标**：Android 自适应图标与原生共用同一张 1024 前景（`assets/icon_foreground.png`），并把 `flutter_launcher_icons` 的 foreground inset 设为 0；不再出现 Flutter 版图标被额外缩小的现象。
- **图片解码**：`Avatar` / `RemoteImage` 统一走 `CachedNetworkImage`（内存 + 磁盘缓存），按显示宽度 × 设备像素比设置 `memCacheWidth` / `maxWidthDiskCache`，180ms 淡入，占位为静态块（不逐图转圈）。
- **动效**：页面转场统一 200ms 淡入 / 150ms 淡出；Tab 默认交叉淡化；首页筛选面板 200/150ms 展开收起 + 淡入；主题切换 120ms。
- **消息页**：统一会话列表（公共聊天室排在列表第一项、随列表滚动，不吸顶；下面是私信）；私信状态显示在线点 + 文案，点会话进入独立页面，底部无 Tab 栏；发送按钮为原生 40dp 线性图标，空输入灰色禁用，有内容主色。
- **隐私政策 / 服务条款**：改为 App 原生页面（`/legal/privacy`、`/legal/terms`），内容只描述客户端实际行为，不打开 WebView 或浏览器。
- **子页顶栏/基础组件**：44dp AppBar（16sp/w600）、Empty/Error、头像首字占位、Type 字号行高全部对齐原生；列表空态纯文字、错误态 Warning 36 + 重试。
- **文章详情**：标题→元信息（分类/作者/日期/阅读）→封面、2dp 阅读进度、底部点赞+评论输入+收藏+分享、评论行/相关推荐、目录 FAB + 目录弹层。
- **随笔详情**：头像 42 圆角方、Markdown 正文、单列原图、底部四项操作、评论弹窗。
- **搜索 / 项目 / 文库**：40dp 搜索胶囊、FilterChip 筛选、项目按类型分组与大/小卡片、文库文件夹/类型徽标/面包屑、文档预览 24h 缓存与去重计数。
- **热点**：热点/榜单/对比 FilterChip + 名称归一、按来源分组卡片、趋势区块、对比三入口选择器与固定列宽表格、口径/来源脚注。
- **音乐**：220 封面整页播放器、歌词当前行/自动滚动、缓冲与松手 seek、原生控制区、播放列表底部弹层。
- **聊天**：按发送者/5 分钟分组气泡、日期/时间分隔、AI 配色、本人/对端头像、已读仅组末、无顶部公告/状态条；私信附件图片用 `CachedNetworkImage` + Bearer 加 `cacheKey`（按用户隔离），文件卡片下载复用 `doc_file_actions.saveDocFile`。
- **聊天连接**：`socket_io_client 3.1.x` native 默认 transports 的 `polling` 实际走 WebSocket 却带 `transport=polling`，会一直超时；客户端显式 `setTransports(['websocket'])` 后恢复。access 30 分钟，首次连接/重连前过期会先 `/auth/refresh` 再 `authenticate`。
- **通知 / 收藏 / 留言 / 友链**：行结构、类型徽标、筛选分组、申请友链表单/文本双模式与上传；管理员评论/留言统一「博主」胶囊（`AuthorBadge`）。
- **设置**：外观（主题/主题色/配色风格/纯黑/动画/液态玻璃/字体/文本缩放/背景与模糊）、语言、数据管理（按功能统计/清理磁盘、内存、图片缓存，自定义背景与其他本机数据）、启动检查更新、关于卡片、中性退出登录；登录设备徽标/三段时间/下线规则。
- **登录/注册/找回/编辑资料**：独立注册页、原生字段顺序、手机端编辑资料弹窗。

## 构建与产物

### 资产命名（唯一规则）

```
hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>
```

| 平台 | 架构 | 产物 |
| --- | --- | --- |
| Android | armv8 / armv7 / amd64 | `_android-armv8.apk` 等，三个 split APK |
| Linux | amd64 / arm64 | `_linux-amd64.deb` / `.rpm` / `.AppImage`（arm64 同样三件套） |
| Windows | amd64 / arm64 | `_windows-amd64-setup.exe`、`_windows-amd64-portable.zip` |
| macOS | arm64 / amd64 | `_macos-arm64.dmg`（无签名，暂不构建） |

- 客户端 `lib/core/update/update_service.dart` 按同一规则推导下载地址，**不依赖资产顺序**；旧命名（`_windows-x64.zip`、`_amd64.deb`、`_android-arm64.apk`）仍能按扩展名 + 架构词匹配
- 更新包只按架构分发，不发通用 APK；`Abi.current()` 映射不到时宁可回退到 Release 页面，也不下错架构的包
- `tool/release_manifest.dart` 生成 `manifest.json` + `SHA256SUMS-<版本>.txt`，随 Release 一起上传

### Android

```bash
bash tool/package_android.sh
# build/package/hanphone-blog_<version>_android-armv8.apk
# build/package/hanphone-blog_<version>_android-armv7.apk
# build/package/hanphone-blog_<version>_android-amd64.apk
```

- 真机绝大多数用 `android-armv8.apk`（约 37.5MB，ABI 是 arm64-v8a）；老设备用 `armv7`；模拟器/少数 x86 设备用 `amd64`
- 通用 APK（约 170MB，2026-12 实测）只用于本地调试，不放进 Release
- Android 12+ 启动画面用 `values-v31/styles.xml` 的 `windowSplashScreenAnimatedIcon`，图标是 `drawable-nodpi/splash_icon.png`（1024 原图），不要用 108dp adaptive icon 放大，否则会糊
- 包名 `cn.hanphone.blog.app`，与原生 `com.hanphone.blog` 独立，可共存；**正式 release 用自管 release keystore 签名**（`~/.hanphone-keys/hanphone-release.jks` 或 CI Secret `ANDROID_RELEASE_KEYSTORE_B64`，缺 key 直接构建失败）。debug 构建使用 `.debug` 后缀（`cn.hanphone.blog.app.debug`，应用名「云林有风 Debug」），debug key 签名，可与正式包同机并存；不要再用抬高 build number 去覆盖正式包
- CI 产物：`hanphone-blog-android-release`（三个架构 APK）+ `hanphone-blog-android-debug`

### Windows

Windows 包由 GitHub Actions 构建（Linux 无法交叉编译）：

```bash
gh run list --workflow=flutter.yml --limit 5
gh run download <run-id> -n hanphone-blog-windows-x64 -D /tmp/win
```

- 产物：
  - `hanphone-blog_<version>_windows-amd64-portable.zip`：解压即用
  - `hanphone-blog_<version>_windows-amd64-setup.exe`：Inno Setup 安装包（当前用户目录，免管理员）
  - `hanphone-blog_<version>_windows-amd64.msi`：WiX 实验性产物，手动触发 `msi=true`
- 内容：`hanphone_blog.exe`、`libmpv-2.dll`、`flutter_windows.dll`、全部插件 DLL 与 `data/`
- Windows / Linux / macOS 桌面端统一使用**自绘标题栏**（`TitleBarStyle.hidden` + `WindowCaption`），原生标题栏不显示 16px 图标；Linux runner 默认 `GDK_BACKEND=x11`，Wayland 原生会话可能不出窗口。Windows 任务栏使用 material 仓库的 1024 头像原图，**不裁切**，只去掉最外层白底，生成单个 256px ICO（Windows shell 上限）。重新生成：`dart run tool/make_avatar_icon.dart`
- 安装目录：`%LOCALAPPDATA%\Programs\HanphoneBlog`（ASCII，避免中文路径在脚本/备份工具里出问题）
- 未签名，Windows SmartScreen 会提示；Windows 真机由用户验证

### Linux

```bash
flutter build linux --release
./tool/package_linux.sh --skip-build   # deb + rpm（有 fpm/rpm 时）+ AppImage（有 linuxdeploy 时）
APPIMAGE_EXTRACT_AND_RUN=1 ./build/package/hanphone-blog_1.1.3_linux-amd64.AppImage  # 无 FUSE 时
sudo apt install ./build/package/hanphone-blog_1.1.3_linux-amd64.deb
sudo dnf install ./build/package/hanphone-blog_1.1.3_linux-amd64.rpm
```

- deb 自带 desktop、512 图标与 `hanphone://` MimeType；安装后自动注册 scheme
- rpm 依赖 `gtk3` / `libsecret` / `mpv-libs`，CI 安装 `fpm` 后自动产出
- AppImage 不安装 desktop 文件，需要时用其自带的 desktop 手动关联 scheme
- 音乐播放依赖系统 `libmpv2`（deb 已声明依赖）
- 已在 Debian trixie 容器 `apt install` 验证，并用 Xvfb 截图（`docs/flutter/assets/`）

### 桌面 arm64（Linux / Windows）

Flutter 3.50.1 的 **stable 渠道不发布桌面 arm64 SDK 归档**，直接 `channel: stable` 会在装 SDK 时失败：

```
Unable to determine Flutter version for channel: stable version: 3.50.1 architecture: arm64
```

`linux-arm64` / `windows-arm64` 两个手动任务改用 `channel: master`（版本号仍固定 3.50.1）：subosito action 会按 tag clone SDK 源码，让 SDK 自己下载宿主架构的 Dart SDK（FlClash 同款做法）。代价是 master 渠道有兼容风险，需要真机验证；Windows arm64 还要确认 `media_kit` / `window_manager` 的 arm64 DLL。

### 发布

发布 = **tag 触发全平台构建 → CI 建 draft Release → 本地校验并转正**，不再从本地拼产物上传。

```bash
# 1. 改版本号，并在同一次提交里写好发布说明
#    pubspec.yaml: 1.1.4+15；docs/releases/app-v1.1.4.md
#    lib/core/config.dart 的 AppConfig.version 必须同步（它是构建期常量，
#    不会跟着 pubspec 走；不同步 = 更新完仍提示有新版本。test 会拦住）
git add -A && git commit -m "release: 1.1.4"

# 2. 先推 main 过普通 CI，再推 tag（tag 才触发全平台发布构建）
git push origin main
git tag app-v1.1.4 && git push origin app-v1.1.4

# 3. 等 CI 全部成功后，校验并转正（不加 --verify-only 会取消 draft）
cd flutter
tool/finalize_release.sh app-v1.1.4

# 只校验、不改 Release（已发布版本也可用）
tool/finalize_release.sh app-v1.1.4 --verify-only
```

- tag 推送会跑全部平台（Linux/Windows amd64、Linux/Windows arm64、Android 三 ABI），`manifest` job 用 `--require-release` 校验 **12 个安装包齐全**，缺一个就失败；随后 `release` job 建 **draft** Release（不设 Latest）。
- **Android APK 用固定正式签名**：`linux` job 构建前从仓库 Secret `ANDROID_RELEASE_KEYSTORE_B64` 还原到 `$RUNNER_TEMP`，并注入 `HANPHONE_KEYSTORE` / `HANPHONE_KEYSTORE_PASSWORD` / `HANPHONE_KEY_ALIAS` / `HANPHONE_KEY_PASSWORD`（与原生 Android 端共用同一把 release keystore，证书 SHA-256 `a8b9fec9…3c37`）。缺 Secret 时 release 构建直接失败，不会退化成 debug key；旧 debug 证书（`0fa2ee10…`）仅作为旧版兼容保留在过渡期的 `assetlinks.json`。

- 普通分支推送只做 CI，不发布；`workflow_dispatch` 不传 `tag` 也只做 CI。
- 发布前会校验 tag 与 `pubspec.yaml` 版本一致、HEAD 就在 tag 上、远端 tag 存在。
- 补包/重发（Release 已存在）：从 main 派发并指定 tag，避免重建分支 HEAD：

  ```bash
  gh workflow run flutter.yml --ref main -f tag=app-v1.1.4 -f update_existing=true
  ```

- `finalize_release.sh` 校验 tag/版本、12 个必需资产、每个资产的名称/大小/sha256 与 `manifest.json` 一致（用 GitHub 资产的 `digest`，不重新下载），然后取消 draft、保持非 Latest、检查索引。
- 发布说明放在 `docs/releases/<tag>.md`，只写 changelog（新增/变更/修复/平台支持）；缺文件时 release job 直接失败。CI 会把它包进 `<!-- hanphone:changelog:begin/end -->`，再自动生成 FlClash 风格的「按系统下载」表格与校验信息，App 内更新弹窗只展示标记之间的 changelog。

`tool/release_manifest.dart` 仍可单独使用：`--require-release` 要求 12 个包齐全，`--check-manifest` 校验已有清单。

- GitHub 批量删除 Release 后索引可能失步：直接 tag URL 正常，但 `/releases` 页面和 REST 列表为空。修复是在网页逐个 **Edit release → 原样 Update release**（API PATCH 不触发索引刷新），仍为空再找 Support reindex
- 客户端更新检查先查列表 API，失败/为空时回退 `releases.atom`，再按规范资产名拼下载地址，所以索引抖动不会让检查更新直接失效
- Flutter Release 不设 Latest，`v*` 原生版本保持 Latest
- arm64 桌面仍依赖 Flutter master 渠道（stable 不出 arm64 SDK 归档）；arm 任务失败会让 `manifest` 的必需矩阵校验失败，从而挡住发版

### macOS / iOS

用户没有 Apple 开发者账号，按用户要求**跳过**签名、TestFlight 与上架。GitHub 的 macOS runner 可以做无签名编译（`workflow_dispatch` 传 `apple=true`），但无法分发；本轮未执行。

### CI

`.github/workflows/flutter.yml`：

- 任意分支改动 `flutter/` 都会触发（`branches: ['**']`），只做 CI
- tag `app-v*`：跑全平台（含 arm64）、必需矩阵校验、建 draft Release
- Linux：analyze / test / Linux release / deb + rpm + AppImage / Android 三架构 APK / debug APK
- Windows：release 构建、portable zip 与 setup.exe
- Manifest：汇总各平台产物，生成 `manifest.json` + `SHA256SUMS-<版本>.txt`；发布时要求 12 个包齐全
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

桌面版登录页还提供「使用网页登录状态」：用系统浏览器打开 `/desktop-login`，网页已登录时生成 2 分钟一次性 code，
经 `hanphone://oauth/callback` 回到 App 兑换（不读取浏览器 Cookie）。Linux 依赖 GApplication 单实例转发回跳命令行：
runner 必须用 `G_APPLICATION_HANDLES_COMMAND_LINE | G_APPLICATION_HANDLES_OPEN`，**不要**加 `G_APPLICATION_NON_UNIQUE`。

> **Flutter 3.50 起 Material / Cupertino 组件移出 framework**：Material 统一 `import 'package:material_ui/material_ui.dart';`，Cupertino 组件（如 `CupertinoPageTransitionsBuilder`）用 `package:cupertino_ui/cupertino_ui.dart`（pubspec 直接依赖）；`package:flutter/material.dart` 已弃用。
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
                admin（概览/访客/内容/分类/文件/个人/用户/聚合）
  ui/           共享组件（Markdown、骨架、空态、错误、图片、头像、液态玻璃）
test/           纯 Dart 单测 + widget 测试（148 个通过，另有 1 个手动播放冒烟默认跳过）
linux/ windows/ macos/ android/ ios/
```

规则：`features/*` 只依赖 `data/repo`、`ui`、`core`，feature 之间不互相 import；平台差异只出现在 `core/platform/`。

## 接口约定（从 Android 端继承，改动前必读）

- 口令协议（2026-12 起）：登录/注册/改密同时发明文 `password` 与 `passwordMd5 = md5(明文)` 标记（后端新账号用 Argon2id，老账号 bcrypt(md5) 兼容并就地升级；详见 AGENTS.md「口令哈希」）。验证码 / 重置密码失败时后端可能仍返回 `flag=true`，必须同时校验 `code`。
- 博客 REST 用 `Token` 头，聊天 REST 用 `Authorization: Bearer`。
- 所有响应是 `{ flag, code, message, data }`；`flag=false` 直接展示 `message`。
- 分页基准不统一：`/blogs` 用 `pagenum`（1 起始），`/types`、`/tags` 用 Spring `page`（0 起始），`/essays`、`/messages` 用 `page` + `pageSize`（1 起始）——统一走 `ApiPaging`。
- access 30 分钟、refresh 90 天；刷新必须单飞，`/login`、`/auth/*`、`/oauth/*`、`/chat-api/**` 不触发刷新。
- 日期字段可能是毫秒数、数字字符串、ISO 字符串或 `null`，一律走 `parseApiDate`；可空字段不要写死非空。
- 图片列表只用缩略图（`thumbPath` / 服务端 WebP），原图单张可达十几 MB。
- 文库文件 URL = `https://file.hanphone.cn/{docNamespace}/{filename 最后一段}`，逐段 URI 编码；目录层级来自 `docNamespace`。
- 收藏的 key：BLOG/ESSAY 是数值 id 字符串，DOC 是 docId。
- 多语言用 `lib/core/i18n/l10n.dart` 的 `context.tr('中文')` / `L10n.tr('中文')`；英文词表按模块放在 `translations_en_*.dart`，缺失自动回退中文。新增 UI 不要再直接写裸中文。
- 主题默认值必须保持 `AppTheme` 原品牌色板；只有非默认主题色/风格/纯黑才走 `ColorScheme.fromSeed`。字体选择不打包 CJK 字体，未安装时回退 `AppTones.fontFallback`。
- 管理中心：`AppConfig.fileBase` 没有结尾斜杠，`ApiClient` 统一补 `/`；否则 Dio 拼出 `https://file.hanphone.cnfiles`，真机文件管理/上传报「无法连接服务器」。
- 管理中心：博客更新必须回传全部 boolean 与完整 tags；新建不带 id；清空封面/简介传空字符串。随笔保存不读 `published/recommend`，新建后要单独调发布接口；修改不改发布状态。友链同时回传 `url` / `linkUrl`，更新省略 `applyText`。PersonInfo 可选字段传空串。重置密码按新口令协议发（明文 + `passwordMd5`）。admin-file 过期 Token 返回 403，上传 Dio 必须同时处理 401/403。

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

- [系统架构](../docs/architecture.md) / [关键决策](../docs/decisions.md) / [运维与发布](../docs/operations.md)
- [Android 交接文档（接口与踩坑蓝本）](../android/HANDOVER.md)
- [长期登录 / OAuth](../docs/auth/README.md)
- [聊天协议](../docs/chat/android-protocol.md)
