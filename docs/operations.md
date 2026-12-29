# 运维与发布手册

> 本文面向日常开发/发布/排障；各服务细节见对应 `DEPLOYMENT.md`（[server](/server/DEPLOYMENT.md)、[web](/web/DEPLOYMENT.md)、[chat](/docs/chat/DEPLOYMENT.md)、[judge](/judge-server/DEPLOYMENT.md)）。开发命令与安全基线见 [AGENTS.md](../AGENTS.md)。

## 1. 日常运行速查

| 服务 | 启动/构建 | 默认端口 | 生产进程 / 入口 |
| --- | --- | --- | --- |
| Spring Boot | `cd server && mvn spring-boot:run` | 8090 | systemd/Docker；nginx `/api` |
| Next.js | `pnpm --filter web dev` / `build` | 3000 | pm2/systemd；nginx `/` + `/next-api` |
| 文件服务 | `pnpm --filter admin-file start` | 4000 | `file.hanphone.cn` |
| 聊天服务 | `pnpm --filter chat-server dev` / `build` | 4010 | pm2 `hanphone-chat-server`（跑 `dist`，改完需重新 build + restart） |
| 照片墙后端 | `cd photo-wall-server && node app.js` | 4001 | 配合 nginx `/atlas/` |
| MCP Server | `pnpm --filter hanphone-blog-mcp build && start` | 4002 | nginx `/mcp` |
| 判题服务 | `pnpm --filter judge-server dev` | 5051 | 需 go-judge `:5050` + `judge-pg` |

- 依赖安装：仓库根目录 `pnpm install`；后端首次 `cp server/env.example server/.env`；各 Node 服务各自 `env.example`。
- 文档索引：[project.md](../project.md)（总览）、[module.md](../module.md)（模块/端口/职责）、[docs/architecture.md](architecture.md)（架构与数据流）、[docs/decisions.md](decisions.md)（关键决策）。

## 2. 发布流程

### Android 原生（`v*`）
1. 同步 `android/app/build.gradle.kts` 的 `versionCode` / `versionName`，写 `docs/releases/<tag>.md`（必须含 Release 页面 + 直接下载链接）。
2. 推 tag `vX.Y.Z` 触发 `.github/workflows/android.yml`：校验签名材料、打包、生成并上传 `SHA256SUMS-<版本>.txt` 与 `SHA256SUMS-v<版本>.txt`（旧客户端兼容）。
3. 签名：本机 `~/.hanphone-keys/hanphone-release.jks` + 口令；CI 从 `ANDROID_RELEASE_KEYSTORE_B64` 还原。缺 keystore 的 release 构建直接失败。
4. 校验：`scripts/setup-signing.sh`、APK 证书 SHA-256 `a8b9fec9…3c37`。

### Flutter 多端（`app-v*`）
1. 同步 `flutter/pubspec.yaml` 的 `version`（`+build`）与 `flutter/lib/core/config.dart` 的 `AppConfig.version`（测试会拦截不一致）；发布说明写 `docs/releases/<tag>.md`（不含「debug 签名」字样，保留签名变更提示）。
2. 推 tag `app-vX.Y.Z` 触发 `.github/workflows/flutter.yml`：全平台构建（含 arm64），`manifest` job 校验 12 个安装包齐全，创建 **draft** Release（不设 Latest）。
3. 本地校验并转正：
   ```bash
   cd flutter
   tool/finalize_release.sh app-vX.Y.Z
   tool/finalize_release.sh app-vX.Y.Z --verify-only   # 只校验
   ```
4. 补包/重发：`gh workflow run flutter.yml --ref main -f tag=app-vX.Y.Z -f update_existing=true`。
5. 发布后检查 `releases/latest` 仍为原生 `v*`、Release 列表同时存在两个版本。

### 本地构建与真机覆盖
```bash
# 原生（保留数据覆盖安装必须用 release 正式签名）
cd android && ./gradlew :app:assembleRelease
adb install -r app/build/outputs/apk/release/app-release.apk

# Flutter 验证正式覆盖升级：用同 ABI split 包（versionCode = ABI 编码×1000 + buildNumber，armv8 为 2000+23）
cd flutter && bash tool/package_android.sh
adb install -r build/package/hanphone-blog_<版本>_android-armv8.apk

# 只做调试（.debug 包名，与正式包并存，不用卸载正式包）
./gradlew :app:assembleDebug
flutter build apk --debug
```
> 调试包已使用 `.debug` 后缀（`com.hanphone.blog.debug` / `cn.hanphone.blog.app.debug`），应用名「云林有风 Debug」，使用 debug key 签名；不要用抬高 build number 的调试包去覆盖正式包。原生 debug 跳过 google-services（无 FCM 推送），debug 不参与 App Links 校验（OAuth 走浏览器中转页）。

## 3. 密钥与安全操作

- **JWT 轮换**：四处共用同一密钥（server / admin-file / chat-server / photo-wall-server）。用 `scripts/rotate-jwt.sh`；顺序必须是**先换密钥再吊销全部 `t_user_session`**（refresh 是随机串哈希，换密钥杀不掉已建会话）。密钥长度 <32 字符服务端拒绝启动。
- **release keystore**：`~/.hanphone-keys/hanphone-release.jks` + `password.txt`（600），离线 GPG 备份并存异地；换机器复制，绝不重新生成；新机器跑 `scripts/setup-signing.sh` 复核指纹。CI 使用 4 个 Secret：`ANDROID_RELEASE_KEYSTORE_B64`、`HANPHONE_KEYSTORE_PASSWORD`、`HANPHONE_KEY_PASSWORD`、`HANPHONE_KEY_ALIAS`。
- **内部服务密钥**：`INTERNAL_API_KEY` 需在 `server/.env`、`admin-file`、`chat-server`、`mcp-server` 保持一致；缺失时服务间调用失败（文件删除会静默失败、MCP 写操作失败等）。
- **Nginx 真实 IP**：Cloudflare 场景必须用 `CF-Connecting-IP` 覆盖 `X-Forwarded-For`（`server/nginx/` 模板），否则按 IP 限流与上传额度退化为全站共享。
- **生产开关**：`springdoc.api-docs.enabled=false`（仅 dev 开 Swagger）；`SEARCH_TRGM_ENABLED` 可按数据库权限关闭；FCM 缺 `google-services.json` 时自动禁用但构建仍成功。

## 4. 常见排障

| 现象 | 优先检查 |
| --- | --- |
| 改数据库后页面不变 | 确认路由有 `revalidate = 300`（字面量）且响应头为 `s-maxage=300`；重建前清 `web/.next/cache` |
| 全站/子系统 502 | 进程是否在监听（pm2 状态），特别是 photo-wall-server 的 `NODE_ENV !== 'test'` 启动判断与 chat-server 是否重新 build |
| 登录后很快失效/私信报令牌过期 | access 仅 30 分钟；检查客户端是否在首次连接/重连前 refresh；检查 JWT 密钥是否四处一致 |
| 文件管理/上传报无法连接服务器 | `AppConfig.fileBase` 无尾斜杠需客户端补 `/`；检查 `INTERNAL_API_KEY`、admin-file 进程与 `file.hanphone.cn` 域名 |
| WebView 打开文库/HTML 白屏 | `file.hanphone.cn` 对所有文件带 `Content-Disposition: attachment`，必须走服务端渲染/拉文本 `loadDataWithBaseURL` |
| App 更新提示异常 | 检查 Release 资产命名/校验和清单、`releases/latest` 是否被 Flutter Release 抢占、版本号与 `AppConfig.version` 是否同步 |
| 图片加载慢/发糊/列表卡 | 列表是否只加载缩略图；Flutter 图片是否走 `CachedNetworkImage` 且按显示宽度×DPR 解码；Android 是否走 Coil `ImageCaches` |
| 首页动画/转场卡顿 | Flutter 页面转场应为 200/150ms、Tab 默认交叉淡化；不要启用每图转圈/全尺寸解码；液态玻璃仅用于导航栏/侧栏 |
| 手机端只能装回旧版/签名冲突 | 检查手机已装包的签名；正式包必须用当前 release keystore；日常调试请装 `.debug` 包（与正式包并存），不要用抬高 versionCode 的包覆盖正式包 |

## 5. 周期性维护

- 访客 IP 库：`server/scripts/update-dbip.sh`（DB-IP City Lite，建议每月 cron）。
- 热点采集：`HotCollectScheduler` 每日 03:30，后台 `/admin/insight` 可手动触发；GitHub 展示数据每日 03:40，空库首次启动会自动补采。
- 网易云 Cookie 刷新：外部 cron 调 `/next-api/cron/refresh-netease-cookie/`（见 `web/CRON_SETUP.md`）。
- 音乐归档：`node web/scripts/music-archive.mjs --dry-run` 先看计划（只存本机，不参与播放链路）。
- 依赖与安全：定期跑 `pnpm audit`、Maven/Gradle 更新与 `server/test.py` 安全回归；发布前确认 `flutter analyze`、`flutter test`、Android `testDebugUnitTest` 全绿。
