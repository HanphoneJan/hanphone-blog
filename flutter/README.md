# 云林有风 · Flutter 多端客户端

一套 Dart 代码覆盖 Linux / Windows / macOS / Android / iOS，与 [`android/`](../android) 原生客户端**并存**（不替代它）。计划、决策与里程碑见 [`docs/flutter/PLAN.md`](../docs/flutter/PLAN.md)。

> 当前进度：**M0（工程骨架 + 首页阅读）**。文章详情、随笔、搜索从 M1 开始。

## 已实现（M0）

- Light / Dark 两套主题（主色 `#2C7BE5`，中文字体回退），三档响应式外壳（底部 Tab / 图标轨 / 侧栏）
- `dio` 网络层：`Result<T>` 解码、服务端文案映射、`X-Request-Id`、debug 日志
- 鉴权骨架：`md5(明文)`、`Token` / `Bearer` 两套头、access 过期单飞刷新 + 401 重放一次、JWT `exp` 检查
- 三层缓存：内存 LRU → 磁盘 JSON（应用支持目录）→ 网络，首页冷启动秒显后静默刷新
- 首页：站点统计、功能宫格、最新文章列表（真实接口）、骨架屏 / 空态 / 错误态
- 安全存储：移动 Keystore/Keychain；Linux 用纯 Dart Secret Service 实现（不依赖 libsecret 开发包），keyring 不可用时降级「仅本次登录」
- 测试：38 个（md5 / JWT / Result / 日期与宽松 JSON / 分页 / 深链 / 断点 / 首页数据与 widget）
- Linux release 构建通过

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

本机没有 keyring 时安全存储会降级；如需完整功能安装 `libsecret-1-0` 并保持 gnome-keyring / KWallet 运行。

> **Flutter 3.50 起 Material 组件移出 framework**：统一 `import 'package:material_ui/material_ui.dart';`，`package:flutter/material.dart` 已弃用。

## 目录

```
lib/
  app/          MaterialApp.router、三档断点外壳、路由
  core/         net（dio/拦截器）、auth、cache、platform、theme、utils
  data/         api（1:1 移植原生 BlogApi）、model、repo
  features/     home / placeholder（M1 起补 article、essay、search…）
  ui/           共享组件（骨架、空态、错误、图片、宽度约束）
test/           纯 Dart 单测 + widget 测试
linux/ windows/ macos/ android/ ios/
```

规则：`features/*` 只依赖 `data/repo`、`ui`、`core`，feature 之间不互相 import；平台差异只出现在 `core/platform/`。

## 接口约定（从 Android 端继承，改动前必读）

- 登录/注册/改密的密码先 `md5(明文)`；后端校验 `bcrypt(md5)`。
- 博客 REST 用 `Token` 头，聊天 REST 用 `Authorization: Bearer`。
- 所有响应是 `{ flag, code, message, data }`；`flag=false` 直接展示 `message`。
- 分页基准不统一：`/blogs` 用 `pagenum`（1 起始），`/types`、`/tags` 用 Spring `page`（0 起始），`/essays`、`/messages` 用 `page`（1 起始）——统一走 `ApiPaging`。
- access 30 分钟、refresh 90 天；刷新必须单飞，`/login`、`/auth/*`、`/oauth/*`、`/chat-api/**` 不触发刷新。
- 日期字段可能是毫秒数、数字字符串、ISO 字符串或 `null`，一律走 `parseApiDate`；可空字段不要写死非空。
- 图片列表只用缩略图（`thumbPath` / 服务端 WebP），原图单张可达十几 MB。

## 平台差异

| 能力 | 现状 |
| --- | --- |
| 桌面内置 WebView | 不做：Linux 无官方实现，照片墙 / HTML 文库走系统浏览器（M4） |
| 桌面推送 | 不做：改为前台轮询未读数 + 本地通知（M2） |
| 更新 | 桌面只做「检查 Release → 打开下载页」；iOS 走 App Store（M3/M7） |
| Android 包名 | `cn.hanphone.blog.app`，**不声明 App Links**，避免与原生 `com.hanphone.blog` 抢深链 |

## 验证提示

- 本机是 GNOME Wayland 时，Flutter 默认后端可能不注册 X11 窗口；需要 `xwininfo` / 截图核对时用 `GDK_BACKEND=x11 ./hanphone_blog`。
- 截图前先确认屏幕未锁屏，否则 `ffmpeg -f x11grab` 只能拿到黑屏。

## 相关文档

- [多端计划与里程碑](../docs/flutter/PLAN.md)
- [Android 交接文档（接口与踩坑蓝本）](../android/HANDOVER.md)
- [长期登录 / OAuth](../docs/auth/README.md)
- [聊天协议](../docs/chat/android-protocol.md)
