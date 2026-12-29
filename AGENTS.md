# AGENTS.md

This file provides guidance to AI coding agents when working with code in this repository.

## Project Overview

个人博客系统 (Hanphone's Blog / 云林有风)，前后端分离架构，pnpm workspace monorepo。

## Key Commands

```bash
# Install all workspace dependencies
pnpm install

# === Frontend (web/) ===
pnpm --filter web dev              # Next.js dev server (port 3000)
pnpm --filter web build            # Production build
pnpm --filter web lint             # ESLint (flat config)
pnpm --filter web test             # Vitest unit tests
pnpm --filter web test:watch       # Vitest watch mode

# === Backend (server/) ===
cd server && mvn spring-boot:run   # Spring Boot dev (port 8090)
cd server && mvn test              # Java unit tests
cd server && mvn clean package -DskipTests  # Build JAR

# === Android (android/) ===
cd android && ./gradlew :app:assembleDebug       # debug APK（.debug 包名，与正式包并存）
cd android && ./gradlew :app:testDebugUnitTest   # JVM 单测（43 例）
cd android && ./gradlew :app:assembleRelease     # release APK（正式 keystore，缺 key 直接失败）

# === Flutter 多端客户端 (flutter/) ===
cd flutter && flutter run -d linux               # 桌面调试（Flutter 3.50.1）
cd flutter && flutter analyze && flutter test
cd flutter && flutter build linux --release
cd flutter && flutter build apk --release        # Android 发布包（正式 keystore 签名，缺 key 失败）
cd flutter && flutter build apk --debug          # debug APK（.debug 包名，与正式包并存）

# === Sub-apps ===
pnpm build:gomoku                  # Build gomoku game (Uni-app → web/public/games/gomoku/)
pnpm build:photo-wall              # Build photo wall (Vite → apps/photo-wall/atlas/；生产由 nginx alias /home/hanphone/html/atlas 托管)
pnpm build:chat                    # Build chat client (React → apps/chat-client/dist；nginx /chat/ 托管)
pnpm --filter chat-server dev      # Chat server (port 4010，/chat-api；生产 pm2 hanphone-chat-server)

# === Code judge (judge-server/) ===
pnpm --filter judge-server dev          # Express API (port 5051，需本地 go-judge + judge-pg)
pnpm --filter judge-server migrate
pnpm --filter judge-server import:problems
pnpm --filter judge-server smoke
pnpm --filter judge-server test

# === File services ===
pnpm --filter admin-file start     # Express file service (port 4000)
# photo-wall-server: node app.js (port 4001)
cd photo-wall-server && pnpm test  # 管理员路由大小写绕过 / 匿名写入回归

# === Backend security regression tests ===
cd server && python3 test.py       # 39 security test cases；注册/找回密码用例需本地 Redis + redis-py（从 Redis 读取验证码）

# === 音乐归档（只存本机，不参与播放链路）===
node web/scripts/music-archive.mjs --dry-run            # 只打印本轮计划，不写盘
node web/scripts/music-archive.mjs --max-tracks 250     # 手动跑一轮（cron 配置见 web/CRON_SETUP.md）

# === 域名配置唯一事实源（config/domains.json）===
node scripts/sync-config.mjs                           # 生成 web/android/flutter/admin-file/server 域名常量
node scripts/sync-config.mjs --check                   # CI 校验生成文件是否同步
node scripts/check-hardcoded-domains.mjs               # 禁止业务源码再散落写死域名
```

## Architecture

### Monorepo Structure

| Package               | Directory              | Stack                                                   |
| --------------------- | ---------------------- | ------------------------------------------------------- |
| `hanphone-blog-web`     | `web/`               | Next.js 15 + React 18 + TypeScript + Tailwind CSS 4     |
| `blog`              | `server/`            | Spring Boot 3.2.12 + Java 17 + JPA + MyBatis-Plus 3.5.9 |
| `admin-file`        | `admin-file/`        | Express.js 5 + Multer (file storage)                    |
| `photo-wall-server` | `photo-wall-server/` | Express.js 5 + PostgreSQL                               |
| `uni-preset-vue`    | `apps/gomoku/`       | Uni-app 3 + Vue 3                                       |
| `atlas`             | `apps/photo-wall/`   | Vue 3 + Vite + Element Plus + Pinia                     |
| `chat-client`       | `apps/chat-client/`  | React 18 + Vite + shadcn/ui + socket.io-client（聊天站，nginx `/chat/` 托管，base `/chat/`） |
| `chat-server`       | `chat-server/`       | Express 4 + socket.io + PostgreSQL（聊天/私信实时服务，`/chat-api`，独立 pm2/DB） |
| `judge-server`      | `judge-server/`      | Express 5 + PostgreSQL + go-judge（Python 代码评测，`/judge-api`，沙箱见 README/DEPLOYMENT） |
| `android`           | `android/`           | Kotlin 2.4 + Jetpack Compose (M3) + Retrofit            |
| `hanphone_blog`     | `flutter/`           | Flutter 3.50 + Riverpod 3 + go_router（M0–M6/M8/M9，Android/Windows/Linux 已出包） |

### Data Flow

- Next.js frontend calls Spring Boot REST API at `https://api.hanphone.cn`（`hanphone.cn/api` 保留兼容反代）
- **改数据库 → 页面多久生效**：列表页/首页等 11 个页面本来就有 `export const revalidate = 300`（ISR）；**博客详情页 `app/(main)/blog/[id]/page.tsx` 与文库详情 `docs/[id]/page.tsx` 曾漏掉这条**，于是被 Next 当成构建期快照（响应头实测 `cache-control: s-maxage=31536000`、`x-nextjs-prerender: 1`），改完数据库一年都不会变，只能重新构建部署。2026-11 已给两页补 `revalidate = 300`：改完内容最多 5 分钟自动更新。
  - 排查口诀：`curl -sI https://hanphone.cn/blog/1/ | grep -i cache-control` —— `s-maxage=300, stale-while-revalidate=…` 是 ISR 正常；`s-maxage=31536000` 说明 ISR 没生效（检查该路由有没有 `revalidate`）。
  - `revalidate` 必须是**字面量**：写成三元/环境变量表达式会被 Next 判定为「invalid segment configuration export」直接让构建失败。
  - 详情页正文在**构建期**也会被 `fetch` 写进预渲染产物，所以仍然受下面那条 fetch 缓存影响。
- **重建前必须删 `web/.next/cache`**：Next 的 `fetch` 默认 `force-cache`，响应存在 `.next/cache/fetch-cache` 里跨构建复用。只跑 `next build` 会把上一次构建拿到的旧正文再塞进产物（这次实测：正文更新后重建，56 个文件里一个 `持续更新版` 都没有，删掉缓存重建才出现）。部署只上传 `.next` 是对的，但**构建前**要清。
- File uploads go to `admin-file` Express service on separate domain (`file.hanphone.cn`)
- Photo wall has its own Express backend (`photo-wall-server`) on port 4001
  - **PM2 fork 模式下 `require.main === module` 恒为 false**（pm2 通过 `ProcessContainerFork.js` 加载脚本），用它包住 `app.listen` 会让进程「在线但不监听端口」，整站表现为 502。要按 `NODE_ENV !== 'test'` 判断，测试自己 `app.listen(0)`。2026-12 已踩过。
  - 管理员鉴权挂在 router 上（`app.use('/admin', requireAdmin, adminRoutes)`），且 `req.path` 判断要小写归一 —— Express 路由匹配大小写不敏感，`/Admin/` 会绕过 `startsWith('/admin/')`。
- Backend uses PostgreSQL (primary DB) + Redis (rate limiting, sessions, captcha); hot public reads (tags/types/site-stats) cached in-process via Caffeine (TTL 300s, evicted on writes)
- JWT-based auth: TokenInterceptor validates tokens on admin endpoints (`/admin/**`); public endpoints use IndexController/UserController etc.
- **登录用户接口（2026-11）**：`CurrentUserService` 统一解析 `token`（JWT 签名 + `pwdv`），`UserAuthInterceptor` 保护 `/bookmarks/**`、`/notifications/**`（未登录 401）。`DELETE /comments/{id}`、`/essays/comments/{id}` 要求本人或管理员（匿名评论仅管理员），`DELETE /messages/{id}` 仅管理员；评论/随笔评论的身份以 token 为准，**忽略 body 里的 `userId`**（避免冒充触发错误通知）。
- **长期登录（access + refresh）**：access JWT 30 分钟（`JWT_EXPIRE_TIME=1800000`），refresh 90 天、只存哈希于 `t_user_session`，每次刷新轮换，旧值被重放即吊销整个会话；改密码令 `password_version+1` 并吊销会话（保留当前 sid）。接口 `/auth/{refresh,logout,sessions,adopt}`，Web 用同源 BFF（`/next-api/auth/*`，refresh 在 HttpOnly Cookie），Android 直连并本地存 refresh。详见 [docs/auth/README.md](docs/auth/README.md)。chat-server 与 admin-file 只验 access，无需改动。
- **第三方登录**：网页 GitHub（授权跳转）/ Google（GSI ID Token，服务端用 tokeninfo 验签并核对 aud）；Android 走**系统浏览器 + https 中转页 `/api/oauth/app/return` + `hanphone://oauth/callback` + 一次性 code**（`POST /oauth/app/exchange`，码 2 分钟、单次消费），token 不进 URL；中转页是因为国内浏览器会静默忽略 302→自定义 scheme，App Links 校验通过（`web/public/.well-known/assetlinks.json`，指纹=签名证书）时系统直接开 App。服务端 `web/OAuthController.java` + `service/OAuthExchangeCodeStore.java`，客户端 `android/.../data/auth/OAuthLogin.kt`。Google 服务端出站需代理（`GOOGLE_OAUTH_PROXY_*`，留空回退 `HOT_PROXY`）。详见 [docs/auth/README.md](docs/auth/README.md) §3。
- **桌面 SSO（2026-12）**：Flutter 登录页「使用网页登录状态」→ 系统浏览器 `/desktop-login` → BFF `/next-api/auth/desktop-code/` → 后端 `POST /auth/desktop-code`（校验 access、为桌面新建独立会话、签发 2 分钟一次性 code）→ `hanphone://oauth/callback?code=…` → `POST /oauth/app/exchange`。Linux 回跳依赖 GApplication 单实例：`flutter/linux/runner/my_application.cc` 用 `HANDLES_COMMAND_LINE|HANDLES_OPEN`、`local_command_line` 返回 `FALSE`，**不能** `NON_UNIQUE`（否则每次回跳新开进程）；设备名必须走 JSON body（HTTP 头不接受中文，会让 Node fetch 抛 ByteString 错误、表现成 502）。

### Frontend Architecture (web/src/)

- **App Router**: Pages in `app/(main)/` (public) and `app/admin/` (dashboard)
- **热点聚合页** `/insight`（「分享」菜单 → 热点聚合）：GitHub / HF / AI 要闻 热点流 + 模型榜单（文本 / 代码 / Agent / Embedding / 生图 / 生视频 / 语音）+ 综合对比（能力雷达 / 价格散点 / 明细表，可导出图片与分享链接）。页面为 `force-dynamic` 按请求渲染，服务端经内网 `API_INTERNAL_BASE_URL` 取数；后台 `/admin/insight`（导航「聚合数据」）可异步触发采集并配置 AI 摘要（URL/Key/Model/自定义 Header）。
- **GitHub Stars / 开源项目页**（2026-12 从 `docs.hanphone.cn` 迁来）：`/stars` 与 `/opensource`（「分享」菜单里两项），server component 经内网 `API_INTERNAL_BASE_URL` 取 `GET /stars`、`GET /opensource`，`export const revalidate = 300`（字面量）；取数失败回落空数据，页面仍能渲染。组件在 `app/(main)/stars/StarsClient.tsx` + `styles.module.css` 与 `app/(main)/opensource/OpenSourceClient.tsx` + `styles.module.css`：搜索 / 标签筛选 / 排序 / 卡片与列表视图 / localStorage 视图记忆都搬自原 docs 站。样式按原 Docusaurus Infima 变量写成，`globals.css` 的 `.showcase-scope` 把 `--ifm-*` 映射到 blog 主题变量（四种主题自动跟随，别删）；`web/src/global.d.ts` 的 `*.css` 声明是类名映射对象而非 `string`（否则 CSS Modules 的 `styles.xxx` 会报 TS2339）。后台 `/admin/stars`（`ROUTES.ADMIN_STARS` / `ADMIN_NAV_LABELS.STARS`）维护标签与置顶、手动触发采集（采集进行中每 2 秒轮询状态）；`sitemap.ts` 已收录两页。
- **站点展示配置（2026-12）**：个人展示资料（首页侧栏 / `/about` Hero、社交/外链/站内链接）、页脚联系方式与备案信息、站点名称/SEO 作者信息集中在后端 `t_site_config`（单例行，JSON 文本存储），公开 `GET /site-config`、后台 `GET/PUT /admin/site-config`（`/admin/**` TokenInterceptor 保护），后台页面 `/admin/site`（导航「系统 → 站点设置」）。首次启动 `SiteConfigService` 在表为空时用 `SiteConfigDefaults` 初始化，后台保存时校验 URL/邮箱/备案时间并驱逐 Caffeine `siteConfig` 缓存。前端 `SiteConfigProvider`（root layout 注入首屏配置）每 30 秒刷新，`usePersonalProfile` 从 context 取数；`web/public/personal-profile.json` 与 `web/src/lib/personal-profile.ts`、`NEXT_PUBLIC_FOOTER_*`、`NEXT_PUBLIC_SITE_START_DATE` 已废弃，不要再恢复静态数据源。`createMetadata` 改为异步读取配置，路由布局/页面使用 `generateMetadata` + `revalidate=300`；`SITE_URL` 仍由部署环境变量 `NEXT_PUBLIC_SITE_URL` 决定（域名非后台配置）。
- **站内通知 / 收藏 / 搜索 / 登录设备**：`/notifications`（评论/回复通知，顶栏铃铛 + 未读轮询 + 通知页）、`/bookmarks`（博客/随笔/文档收藏，`BookmarkContext` 登录后一次拉取 + 乐观更新）、`/search`（独立结果页，类型筛选 + 服务端纯文本 `snippet` 高亮）、`/sessions`（登录设备列表，当前设备高亮、可单个下线）。通知/收藏/设备/搜索四页均 `noIndex`，`robots.ts` 已 Disallow。
- **页面层级（2026-11）**：`BackgroundImage` 的背景图（`fixed z-0`）与遮罩（`fixed z-[1]`，白昼不透明度 90%）会盖住没有定位的正文——表现为「内容能点但看不见」。`PageTransition` 已统一加 `relative z-10` 兜底；页面自定义根容器仍应保留 `relative z-10`（必要时加 `bg-[rgb(var(--bg)/0.8)]` 提升可读性），新增 `(main)` 页面不要裸写静态根节点。通知/收藏/设备/搜索页统一走 `web/src/components/shared/PageShell.tsx`（`PageShell` / `PageHeader` / `LoginRequired`）。骨架屏采用**同组件双态**：视觉块用 `components/shared/Skeleton.tsx` 的 `SkeletonBlock` / `SkeletonGroup`，真实行/卡片组件自己支持 `skeleton` 模式（`SkeletonScope` + `SkeletonSlot`，children 传函数延迟读数据，见 `components/shared/SkeletonMode.tsx`），布局/断点/内边距只维护一份，不再新增独立 `*Skeleton.tsx` 行组件。加载判定统一用 `resolveLoadingState({ loading, hasData, forceSkeleton })`：首次无数据或强制预览显示骨架，已有数据翻页/筛选/搜索/刷新时用 `RefreshingContent` 保留旧内容（dim + aria-busy），不闪骨架。`(main)/loading.tsx` 已删除，路由级 fallback 放对应路由目录下并复用真实组件的 `skeleton` 模式。开发环境可用 `?skeleton=1` 或左下角「骨架预览」开关强制显示骨架（`useSkeletonPreview()`，生产恒为 false）；`/dev/skeleton-lab` 并排展示关键组件骨架/真实态，`pnpm --filter web test:visual` 用 Playwright 校验 375/768/1280 下尺寸同构。
- **Static sub-apps**: Gomoku builds to `web/public/games/` and is served by Next.js rewrites at `/games/`. Photo wall (`apps/photo-wall`) builds to its own `atlas/` and is served **by nginx alias** `/home/hanphone/html/atlas` at `/atlas/` (不在 Next.js / `web/public/` 内托管)
- **类型闸门**：`next.config.ts` 的 `typescript.ignoreBuildErrors` 已为 `false`；CI 另跑 `pnpm exec tsc --noEmit`。`eslint.ignoreDuringBuilds` 仍为 `true`（历史 ESLint 错误较多，不在本轮范围）。
- **PWA**: Serwist v9 service worker (`app/sw.ts`) with offline page
- **Themes**: 4 themes (light, dark, macaron, cyberpunk) via CSS custom properties + Tailwind variants; theme persisted in cookie set by middleware
- **Middleware** (`middleware.ts`): Domain redirect (non-www → www), theme cookie, security headers
- **图片输入约定（2026-11）**：所有图片字段（博客封面、头像、分类图、项目封面、友链头像/截图、关于页配图、随笔附件、正文插图）统一同时支持「本地上传」和「手填 http(s) URL」。Web 用 `web/src/components/shared/ImageField.tsx`（内部 `useImageUpload`，自动带登录 Token）；Android 用 `ui/admin/AdminCommon.kt` 的 `AdminImageField` + `AdminRepository.uploadImage()`。未登录场景（前台申请友链）走 admin-file `POST /upload/public-image`（仅图片、≤10MB、每 IP 每小时 10 次，固定落 `blog/public/`），前端用 `web/src/lib/publicUpload.ts` / Android `FileRepository.uploadPublicImage()`。只接受 http/https，拒绝 `javascript:`/`data:`；后端删除逻辑用 `isManagedFileUrl` 限定 `blog/` 托管文件，外链不会被误删。

### 客户端视觉口径（2026-12，Android 与 Flutter 共用）

- **白日是「白画布 + 发丝边分卡」**：页面 `#FFFFFF`、卡片 `#FFFFFF` + 1dp `#EBEBEB` 描边、`elevation 0`、圆角 10（表单大卡 16）；正文纯黑，二级文字 `#7B818F`，三级文字（表单空值/占位）`#B0B6C3`，分隔线 `#EBEBEB`，主色 `#0066FF`。两端统一小圆角尺度（`ui/theme/Radius.kt` / `core/theme/app_radius.dart`）：徽章/标签 4、chips 6、按钮/浮层小控件 8、卡片/气泡/输入框 10、仅表单卡/弹窗/底部弹层 16；头像和圆形图标按钮保留圆形，不再使用 22/24/28 及药丸形按钮。两端的值分别在 `android/app/src/main/java/com/hanphone/blog/ui/theme/Color.kt` 与 `flutter/lib/core/theme/app_theme.dart`，改一处必须同步另一处。
  - 2026-12 从「灰画布 `#F6F6F6` + 无描边白卡」改成现在这套：那版实测首页纯白只占 43.7%、随笔 8.3%、文库 1.7%，整屏读起来偏灰；腾讯会议的内容页（消息 93.4%、历史会议 94.6%）都是整页白 + 发丝线。**不要改回灰画布**，也不要用投影分卡。
  - 卡片用 `OutlinedCard`（Android）与 `cardTheme` 的 `RoundedRectangleBorder(side:)`（Flutter）承载描边，别再在卡片调用点手写 `BorderStroke`。
- **搜索框**（首页 / 文库 / 项目 / 搜索页 / 后台列表共用 `SearchField`）：44dp 高、圆角 10、左右内边距 16dp、图标 20dp `#4E5461`(tertiary)、占位 15sp `#7B818F` 全不透明、白底 + 1px `#EBEBEB`（腾讯用「填充低一档 + 柔和阴影」，我们是 0 投影体系，改发丝线）、无聚焦框，聚焦时占位隐藏。首页那种「点了进搜索页」的入口用 `readOnly + onClick` 复用同一组件，不要再手写一份灰底搜索条。
- **行式表单**（登录 / 注册 / 忘记密码 / 友链申请 / 后台新增编辑 / 编辑资料）：白卡圆角 16 + 52dp 行 + label 左列 84dp（16sp 纯黑）+ 值 16sp + 空值 `#B0B6C3` + 0.5dp 发丝线（左端对齐 label，右端由卡片内边距内缩 20dp），聚焦只有光标、没有描边框。窄容器与多行文本用 `stacked`（label 在上）。组件：`ui/components/FormField.kt`（`FormCard` / `FormField` / `FormDivider`）与 `ui/components/form_field.dart`（`FormCard` / `FormRow` / `FormDivider`；Flutter 的 `FormField` 已被表单校验占用，所以叫 `FormRow`）。
- **弹窗只留给破坏性确认与极短提示**：新增/编辑/重置密码/改资料一律整页（Android `AdminFormPage`，Flutter `AdminFormPage` / `showAdminFormDialog` 内部是整页路由），选择器用半屏 sheet。理由：254dp 宽的弹窗里 84dp 的 label 列会把「新密码（可选）」折成两行、值被截断。
- **阅读页 / 会话页铺白**：文章详情、随笔详情、私信、文档预览、隐私条款、WebView 用 `surface`。Flutter 的 `appBarTheme` 背景是透明的，顶栏跟随页面底色，不用为两类页面各配一套 AppBar 主题。白画布之后两类页面都是白，区别只剩列表页要不要卡片。
- **动效口径（2026-12-25）**：页面 push/pop 统一 **200ms 淡入 / 150ms 淡出**（`flutter/lib/core/theme/app_theme.dart`；Android / 桌面「跟随系统」用自定义 fade，iOS/macOS 保留 Cupertino 转场，iOS 依赖 `cupertino_ui`）；禁止回退到 Flutter 默认 450ms 的 FadeForwards 横向滑动。底部 Tab 默认 `AppTabTransition.fade`：自定义 `StatefulShellRoute` 容器（`BranchTransitionContainer`）保留各分支 Navigator 状态并做旧页 150ms 淡出 + 新页 200ms 淡入；旧设置保存过 `none` 的由 `AppSettings` 一次性迁移（`tabTransitionMigrated`），用户之后仍可手动选「无」。首页筛选面板展开/收起 200/150ms + 淡入；主题切换 120ms。
- **骨架屏 / 图片（2026-12-25）**：Flutter 骨架块全部走 `SkeletonBox`，由根部 `SkeletonPulseScope` 单一控制器驱动 1200ms 呼吸（不要每块各开 Ticker，`SkeletonBox` 自动登记/停表）；网络图片统一 `CachedNetworkImage`（`RemoteImage` / `Avatar`），按显示宽度 × DPR 设 `memCacheWidth` / `maxWidthDiskCache`，180ms 淡入、占位静态块（不要逐图转圈）。Android 对应 Coil `ImageCaches`（内存 + 分功能磁盘缓存）+ `crossfade(180)`、`Skeleton.kt` 扫光。
- **副文字 / 徽章口径（2026-12-25）**：入口行（友链 / 技术文档 / 设置 / 管理中心 / 我的收藏）不加描述副标题；「我的 → 通知」仅在有未读时显示「N 条未读」。管理员徽章统一「博主」徽章（Flutter `AuthorBadge`、Android `AdminBadge`），不要再写「站长」或纯文本「【博主】」。用户可见文案禁止出现 ISR / admin-file / 重新构建部署等内部术语。
- **调试包与正式包并存（2026-12）**：Android 原生与 Flutter 的 debug buildType 都设 `applicationIdSuffix = ".debug"` + `versionNameSuffix = "-debug"`，应用名「云林有风 Debug」；包名分别为 `com.hanphone.blog.debug` / `cn.hanphone.blog.app.debug`，debug key 签名，与正式包同机共存、互不覆盖。**禁止再用 `--build-number=9999/10000` 这类手法抬高调试包 `versionCode` 去覆盖正式包**（会导致后续官方更新被判降级）。原生 debug 跳过 google-services（`FCM_CONFIGURED=false`，无推送），release 仍用 `google-services.json`；debug 不参与 App Links 校验（OAuth 走 https 中转页回 `hanphone://`，与正式包同注册 scheme，同机可能弹选择）。
- **图标以线性为主**：`Icons.Outlined.X` / `Icons.x_outlined`。三类保留实心：≤16dp 的小图标、点赞/收藏与 `*Border` 配对的「已选中」态、播放控制（`PlayArrow`/`Pause`/`Skip*`/`Shuffle`/`Repeat`）。底部导航未选中线性、选中实心（Android `MainTab.iconSelected`、Flutter `_NavItem.selectedIcon`）。注意 Material 的 outlined 并不都是线稿：`Bookmark` / `MenuBook` 仍是实心，收藏用 `BookmarkBorder`、文档用 `AutoStories`。
- **下拉刷新只跟随手势**：`ui/components/PullRefresh.kt` 里有手势闸门，VM 把 `refreshing` 别名成 `loading` 也不会进页面就转圈；首次加载走 `refresh(fromPull = false)` 或 `load()`，别再在 `init` 里调 `refresh()`（那是 `PullRefreshHost` 的下拉接口）。

### 应用内更新（两端同构，2026-12）

- 下载跑在**前台服务**里：原生 `data/update/UpdateDownloadService`、Flutter 端 `flutter/android/.../UpdateDownloadService.kt`（`foregroundServiceType=dataSync` + `stopWithTask=false`）。切后台、锁屏、从最近任务划掉都继续；Flutter 的下载**必须在 Kotlin 里**——Dart 的 dio 会随 Flutter 引擎（Activity 销毁）一起断。
- 弹窗底部是 `[取消] [后台下载]`：后台模式只关弹窗，进度与安装入口在通知栏；**完成后不抢焦点自动装**，只有弹窗还开着时才自动拉起安装器。通知的 PendingIntent 直接带 FileProvider URI，进程被杀也能装。
- 设置页「检查更新」行是状态行（下载中 x% / 已下载 · 点按安装 / 失败重试）。
- 清单口径：Flutter 端必须有 `REQUEST_INSTALL_PACKAGES`（缺了 `canRequestPackageInstalls()` 直接抛 `SecurityException`）、`FOREGROUND_SERVICE_DATA_SYNC`；Android 13+ 下载前申请 `POST_NOTIFICATIONS`，否则后台下载的通知会被静默丢掉。

### Flutter 多端客户端 (flutter/)

- 一套 Dart 代码覆盖 Linux / Windows / macOS / Android / iOS，与 `android/` 原生**并存**（不替代它）；应用 id `cn.hanphone.blog.app`，**不声明 App Links**，避免与原生 `com.hanphone.blog` 争抢深链。
- 开发说明：[flutter/README.md](flutter/README.md)；架构、决策与运维见 [docs/architecture.md](docs/architecture.md)、[docs/decisions.md](docs/decisions.md)、[docs/operations.md](docs/operations.md)。
- 分层：`app/`（路由与断点外壳）→ `features/`（页面 + Riverpod ViewModel）→ `data/repo` → `data/api`；平台差异只在 `core/platform/`，feature 之间不互相 import。
- **Flutter 3.50 起 Material / Cupertino 移出 framework**：Material 一律 `import 'package:material_ui/material_ui.dart';`，Cupertino 组件（如 `CupertinoPageTransitionsBuilder`）用 `package:cupertino_ui/cupertino_ui.dart`（已在 `pubspec.yaml` 直接依赖）；`package:flutter/material.dart` 已弃用。只依赖旧 Material 的第三方包（gpt_markdown 除外，它已用 material_ui）由根部的 `MaterialUiCompatibilityBridge` 兜底，别再手写一套 Theme 桥。
- Markdown 用 `gpt_markdown`（依赖 material_ui）；**不要**换回 `flutter_markdown` / `flutter_markdown_plus`，它们的 `ThemeData` 与 `material_ui` 不是同一类型。
- 接口约定照搬原生：口令按「明文 + `passwordMd5` 标记」发（见「口令哈希」）；博客 `Token` 头、聊天 `Bearer`；`Result<T>` 解包；分页 0/1 基准走 `ApiPaging`；refresh 单飞且 `/login`、`/auth/*`、`/oauth/*` 不触发；日期走 `parseApiDate`。
- 缓存三层（内存 → 磁盘 → 网络），首页冷启动先读磁盘再静默刷新；模型手写 `fromJson`，不引 freezed / build_runner。
- 桌面降级：Linux 无内置 WebView（照片墙/HTML 文库走系统浏览器）、桌面无推送（前台轮询未读数）。
- 构建产物：`flutter/build/package/` 下有 Android release APK（`cn.hanphone.blog.app`，自管 release keystore 签名，见 CI 小节）、Linux deb/AppImage、Windows zip（CI 下载）。Android 已在真机 realme 验证；Windows 仅 CI 编译验证。
- CI：`.github/workflows/flutter.yml` 在任意分支改 `flutter/` 时触发；Linux 跑 analyze/test/打包+debug APK，Windows 出 zip；Apple 任务仅手动 `apple=true` 时跑（无签名，无 Apple 账号不分发）。
- 音频：`media_kit` + `audio_service`（移动端后台/通知，桌面托盘控制）；Android 前台服务与 iOS 后台模式已配置。
- 聊天 Socket：`socket_io_client` **3.1.x 在 native 端只实现了 WebSocket**，但默认 transports 以 `polling` 开头，会生成 `transport=polling` 的 WebSocket 握手并被服务端挂起。`flutter/lib/data/chat/chat_socket.dart` 必须显式 `.setTransports(['websocket'])`；不要改回默认 transports。
- 骨架屏与真实内容同构（2026-12）：同一 `ContentWidth`/`maxWidth`、相同头像尺寸与顶部区块（首页：宫格→最近随笔→最新文章；文章详情：标题→元信息→封面→正文；随笔详情：头像行→正文；随笔列表：6 行正文 + 9 宫格）。Android 用 `components/Skeleton.kt` 里的 `ArticleDetailSkeleton` / `EssayDetailSkeleton` / `DocPreviewSkeleton` / `RecentEssaysSkeleton` / `BookmarkListSkeleton`，不要再用通用 `DetailSkeleton`。
- 聊天 token：access 只有 30 分钟。原生 `ChatSocket` / Flutter `ChatSocket` 都必须在首次连接和每次重连前检查过期并先 `/auth/refresh` 再 `authenticate`；否则服务端会回 `jwt expired` / `认证失败，无效的令牌`，用户看到的就像「消息页令牌过期」。
- **消息页统一会话列表（2026-12）**：Android `ChatScreen.kt` 与 Flutter `chat_screen.dart` 去掉「聊天室 / 私信」双 Tab 以及顶部公告、连接状态栏；消息页展示统一会话列表：**公共聊天室排在会话列表第一项（随列表滚动，不固定在顶部）**（普通用户下方是寒枫（博主），管理员下方是用户会话列表）。点会话按微信/QQ 做法 push 到 Shell/主 Tab 之外的独立会话页（Flutter `/chat/public`、`/chat/:userId`，Android `chat/public`、`chat/user/{userId}`），天然不显示应用 Tab 栏，返回 pop 回列表；私信头部只有一个通话按钮，点击从底部弹层选择语音/视频通话；未登录显示登录门禁。公共聊天室未读按账号在本地记录最后阅读消息 id（Android `chat_public_read_<uid>.json`、Flutter `chat.public.read.v1.<uid>`），服务端没有公共房间已读接口；底部消息红点同时计入公共群未读。
- **Flutter 字体对齐原生（2026-12）**：未自定义字体时 Android 上 Flutter 必须用系统 `sans-serif`（真机上是 MiSans 等系统字体），不要沿用 Material 默认 `Roboto` + `AppTones.fontFallback` 的 Noto CJK 回退，否则中文 Glyph 与原生不一致，且 Noto CJK 缺 w500/w600 会合成粗体导致部分文字莫名加粗；用户自选字体时仍保留 fallback。
- **Flutter 1:1 通话（2026-12）**：`flutter_webrtc` 必须声明 `ACCESS_NETWORK_STATE`（`flutter/android/app/src/main/AndroidManifest.xml`）；缺失时原生 WebRTC 的 `NetworkMonitor` 在接听/建连时抛 `SecurityException`，JNI 侧触发 `vng.cc / jvm.cc Check failed`，表现为两端同时 SIGABRT（`libjingle_peerconnection_so.so`, network_thread）。Melos/Flutter 桌面端无通话入口（`CallController.supported` 仅 Android/iOS）；调试用 `.debug` 包名已可与正式版并存，不需要用发布证书重签 debug APK（也不要在调试机装抬高 versionCode 的包）。`flutter/lib/features/call/call_overlay.dart` 挂在 `MaterialApp.builder` 根节点，**必须**用 `DefaultTextStyle`（白色、`TextDecoration.none`）包裹，否则文字落入 Flutter fallback 样式出现黄色下划线；覆盖层底色用不透明 `0xFF0B0B0C`，半透明会透出底下聊天记录像「莫名其妙的小字」。
- **chat-server 鉴权稳定性（2026-12）**：`blogApiClient.ts` 调 blog 必须带 5s 超时，`getUserById` 并发请求单飞（同一 userId 共用一次 fetch），失败结果只缓存 3s；`ecosystem.config.cjs` 的 `max_memory_restart` 调为 `512M`。此前 blog API 抖动时鉴权热路径并发打爆（实测 `/rtc/ice` 触发 1900+ 次 `/api/user/1000` 请求，内存冲过 300M 被 PM2 杀，正在进行的通话直接中断）。
- **多语言 / 主题（M9，2026-12）**：`flutter/lib/core/i18n/l10n.dart` 用中文原文作 key（`context.tr('中文')`，非 widget 层 `L10n.tr`），英文词表 `translations_en_*.dart`；缺失自动回退中文，新增 UI 不要裸写中文。中文 key 是全局唯一的，同一个词在不同语义下要用不同原文（如设备「下线」与后台「取消发布」），否则英文会被其中一处覆盖。`app.dart` 的 `L10nScope` 让 `context.tr` 建立依赖，切换语言时整棵页面树（含后台缓存的 Tab）即时重建；只改静态 `L10n.configure` 会让已构建页面停留在旧语言。主题设置收在 `AppSettings.theme`（`ThemePreferences`）：默认值必须保持原 light/dark 品牌色板，只有非默认 accent 或 style 才走 `ColorScheme.fromSeed`；`pureBlack` 只覆盖深色 surface，不影响浅色。字体不打包 CJK，`FontCatalog` 桌面枚举 + 手填 family；液态玻璃是 `BackdropFilter` 近似，只用在导航栏/侧栏，不铺列表。
- **缓存分组（2026-12）**：`DiskCache` 文件名带 `CacheGroups` 前缀（`home-<sha1>.json`），数据管理页按 `CacheGroup` 统计/清理；新增缓存 key 必须能被 `flutter/lib/core/cache/cache_group.dart` 的 `CacheGroups.of` 归类，否则会落到「其他缓存」。旧版纯 sha1 文件名仍可读取，写入后自动迁移。
- **发布资产命名与更新检查（2026-12）**：资产名是**唯一规则** `hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>`（Android 64 位用 `_android-armv8.apk`，Linux/Windows 用 `arm64`；如 `_linux-amd64.rpm`、`_windows-amd64-setup.exe`），客户端 `flutter/lib/core/update/update_service.dart` 与 `flutter/tool/release_manifest.dart` 共用它，**不靠资产列表顺序**。`release_manifest.dart` 生成 `manifest.json` + `SHA256SUMS-<版本>.txt` 随 Release 上传；CI 的 `manifest` job 汇总各平台产物，`--require-release` 要求 12 个安装包齐全，`--check-manifest` 校验已有清单。更新检查先查 Release 列表 API，失败/为空回退 `releases.atom`，再按规范名拼下载地址（FlClash 同款：推导地址 + 校验和，不依赖列表接口）。有架构标记但都不匹配时**拒绝回退**到别的架构，宁可打开 Release 页面；只有名称里完全没有架构标记时才用第一个匹配项。
- **发布流程（2026-12）**：`app-v*` tag 推送触发全平台构建（含 arm64），`manifest` job 用 `--require-release` 校验 12 个安装包，`release` job 直接建 **draft** Release（不设 Latest）；本地 `flutter/tool/finalize_release.sh <tag>` 校验 tag/版本、资产名称/大小/sha256 后取消 draft。分支推送只做 CI，不发布；补包/重发用 `gh workflow run flutter.yml --ref main -f tag=app-vX -f update_existing=true`。发布说明放 `docs/releases/<tag>.md`（只写 changelog），CI 自动生成 FlClash 风格下载表并包进 `hanphone:changelog` 标记；App 端只展示标记之间的内容。缺文件即失败。arm64 任务失败会因必需矩阵不齐挡住发版。
- **发布说明要带下载入口（2026-12）**：原生 Release 直接用 `docs/releases/<tag>.md` 作为正文，里面必须有「Release 页面 + 直接下载」两条链接（应用内安装失败时用户要能跳浏览器）；Flutter 的下载表由 `release_manifest.dart` 自动生成，但底部固定文案里不要写「debug 签名」（2026-12 起是正式证书），并保留「签名变更需卸载重装」的提示。更新弹窗里也加了「下载页」按钮，链接取 Release API 的 `html_url`。
- **原生 Android `v*` Release 必须带 `SHA256SUMS-<版本>.txt`**：Android 端下载更新后会强制校验该资产，缺失直接报「缺少安装包校验和，已拒绝安装」（M-08）。`android.yml` 的 tag 任务会自动生成并上传 `SHA256SUMS-<版本>.txt` 与兼容旧客户端的 `SHA256SUMS-v<版本>.txt`；若手动补 Release，必须同时上传这些资产。原生客户端已修正清单名去掉 `v` 前缀，旧版（≤1.5.1）仍按带 `v` 的文件名请求，别名在旧客户端淘汰前不要删。
- **更新错误提示必须与实际原因一致（2026-12）**：校验和获取阶段要区分网络超时/无法连接/HTTP 状态/清单为空/格式异常/清单缺少目标文件名/摘要不一致；下载阶段映射网络异常为可读中文（不要把英文 `timeout` 或 `PlatformException(...)`/`DioException(...)` 原文直接展示）；检查更新失败要带上真实原因，只有「确实没有新版本」才提示已是最新版本。原生与 Flutter 的失败弹窗按阶段显示「更新校验失败 / 下载失败 / 无法开始更新」，失败弹窗保留「下载页」入口，重试必须真正复位状态。
- **Flutter Release 必须 `--latest=false`（2026-12 实测）**：原生 App 的更新检查读 `releases/latest`，若 Latest 被 `app-v1.x` 的 Flutter Release 抢走，`tag_name` 以 `app-` 开头 → 版本号解析成 `0.x` → 原生端会判定「没有新版本」，更新提示直接消失。发布 Flutter Release 后用 `gh api .../releases/latest --jq .tag_name` 确认仍是原生 `v*`。
- **Release 索引（2026-12）**：`app-v*` 的 tag 不要和原生 `v*` 的 Latest Release 共用 commit，否则 GitHub 可能把 Flutter Release 从 `/releases` 列表和 API 里漏掉（直接 tag URL 仍可访问）。修复：在 GitHub 网页逐个打开缺失 Release → Edit release → 原样 Update release（API PATCH 不触发索引刷新）；仍为空再找 Support reindex。发布后必须用 `gh api repos/.../releases` 确认两个版本都在。索引异常时 `/releases.atom` 仍然正常，客户端已用它兜底。Flutter Release 不要标 pre-release：客户端检查更新会跳过 draft/prerelease。
- **桌面打包/图标（2026-12）**：Windows / Linux / macOS 桌面端统一使用自绘标题栏（`TitleBarStyle.hidden` + `WindowCaption`），**原生标题栏不显示图标**；Linux runner 已默认 `GDK_BACKEND=x11`（Wayland 原生会话可能不出窗口）。Windows 任务栏用 material 仓库的 1024 头像原图（`flutter/tool/icon/zhuxun-1024.png`），不裁切，只去最外层白底，`dart run tool/make_avatar_icon.dart` 生成单个 256px ICO（Windows shell 上限）。不要再生成 16/20px 简化标记。Linux 打包 `tool/package_linux.sh` 产出 `linux-<arch>.deb` / `.rpm` / `.AppImage`（rpm 需 fpm+rpm；本机无 fpm 时可用 Debian Docker 临时安装后执行）；Windows CI 产出 `windows-amd64-portable.zip` + `windows-amd64-setup.exe`，`msi=true` 手动跑 WiX `.msi`；安装包中文语言文件 `flutter/tool/ChineseSimplified.isl` 随仓库提供（Inno Setup 6.7 起不再自带），`.iss` 不要改回 `compiler:Languages\ChineseSimplified.isl`。
- **桌面 arm64（2026-12）**：Flutter 3.50.1 的 **stable 渠道不发布 Linux/Windows arm64 SDK 归档**，`arm_linux` / `arm_windows` 手动任务必须用 `channel: master`（版本号仍固定 3.50.1），action 会按 tag clone SDK 源码并抓宿主 Dart SDK（FlClash 同款）。Linux arm64 的 AppImage 由 `linuxdeploy-aarch64.AppImage` 生成（`APPIMAGE_EXTRACT_AND_RUN=1`，runner 无 FUSE）。不要改回 stable，否则报 `Unable to determine Flutter version ... architecture: arm64`。master 渠道有兼容风险，需真机验证；Windows arm64 还要确认 `media_kit` / `window_manager` 的 arm64 DLL。
- **Android 启动图 / 体积（2026-12）**：Android 12+ 启动画面用 `res/values-v31/styles.xml` 的 `windowSplashScreenAnimatedIcon` 指向 `drawable-nodpi/splash_icon.png`（1152 原图），不要回退到 108dp adaptive icon（系统会放大发糊）。**图形必须只占画布中间 2/3（768/1152）**：系统会把图标缩放到 288dp 画布并裁成居中 192dp 圆，满幅图形会被裁掉外圈（1024 满幅那版实测被裁切）。通用 release APK 含 3 个 ABI（约 170MB，2026-12 实测），仅本地调试；正式分发用 `tool/package_android.sh` 生成 `android-armv8` / `android-armv7` / `android-amd64` 三个 APK（参考 FlClash）。Android 64 位 ABI 是 arm64-v8a，资产名统一叫 **armv8**；客户端 `Abi.androidArm64` 映射到 armv8，同时兼容旧版 arm64 文件名的资产。桌面端同样按架构命名/分发：Linux `amd64`/`arm64`，Windows `amd64`/`arm64`。体积主要来自 Flutter 引擎 `libflutter.so`、Dart AOT `libapp.so` 和 media_kit 的 `libmpv.so`。
- **管理中心（M8，2026-12）**：`flutter/lib/features/admin/` + `data/api/admin_api.dart`、`admin_file_api.dart`、`data/repo/admin_repository.dart`、`admin_payloads.dart`。入口仅在「我的」页 `User.isAdmin`；`AdminGate` 先判权限，非管理员不创建 provider、不发请求。14 个模块与原生 `ui/admin/` 对齐，接口坑见 `flutter/README.md`「接口约定」。
  - 博客更新必须回传全部 boolean 与完整 tags；新建不带 id；清空封面/简介传空字符串（`null` 会被忽略）。
  - 随笔保存不读 `published/recommend`：新建后单独调发布接口，修改不改发布状态；空附件列表会清空并回收物理文件。
  - 友链同时回传 `url` / `linkUrl`，更新省略 `applyText`；PersonInfo 的可选字段传空串（库是 NOT NULL）；重置密码按新口令协议发（明文 + `passwordMd5`，见「口令哈希」）。
  - admin-file 使用独立 Dio（Token + 180s），**过期 Token 返回 403**（不是 401），上传/删除/目录接口必须同时按 401/403 续期一次。
  - 图片命名空间沿用生产目录：`blog/blogs`、`blog/docs`、`blog/essay/<标题>`、`blog/friendlink`、`blog/project`、`blog/type`、`blog/personal`；头像走公共 `upload/avatar`。
  - `AppConfig.fileBase` 本身没有结尾斜杠；`ApiClient._build` 统一补 `/`。Dio 是直接拼接 baseUrl+path，漏掉会得到 `https://file.hanphone.cnfiles`，真机表现为「无法连接服务器」，上传/目录全部失败。
  - 博客详情页已有 `revalidate = 300`，保存后最多 5 分钟更新；不要再写「需要重新构建部署」。

### Backend Architecture (server/src/main/java/com/example/blog/)

- **Layered**: `web/` (controllers) → `service/impl/` → `dao/` (JPA repositories)
- **Security filters**: `XssFilter` (**只设安全响应头，不改写请求**；输入侧不再做 HTML 转义——库里/JSON 出参一律原值，转义由渲染层负责), `RequestValidationFilter` (URL length limits, recursive path blocking), `PublicWriteRateLimitFilter`（**默认限流**：公开 POST/DELETE 一律按 IP 限流，敏感接口再收紧；不要把新接口加进"白名单"——白名单式限流等于新接口默认裸奔）
- **JWT interceptor**: `TokenInterceptor` protects `/admin/**` routes
- **Swagger**: SpringDoc OpenAPI 3 at `/swagger-ui/index.html`; public and admin controllers separated；**prod 由 `application-prod.properties` 关闭**（`springdoc.api-docs.enabled=false`），只有 dev 可用
- **安全基线（2026-12 渗透测试后，改动前先读 `server/DEPLOYMENT.md` §安全基线）**：
  - JWT 密钥由 **四处共用**（`server` TOKEN_SECRET / `admin-file` SECRET_KEY / `chat-server` JWT_SECRET / `photo-wall-server` SECRET_KEY）。轮换用 `scripts/rotate-jwt.sh`，**轮换后必须吊销全部 `t_user_session`**（refresh 是随机串哈希，换密钥杀不掉已建立的会话；顺序不能反）。密钥 <32 字符后端直接拒绝启动。
  - access token 的 `pwdv` 是**必填 claim**，缺失即 401；`iat` 由 `TokenUtil.sign` 显式写入——`/auth/adopt` 依赖它把「刚签发的 access + 有效 sid」作为补建长期会话的前提。
  - 点赞/评论/上传等身份一律取自 token，**不认 body 里的 `userId`，更不认 `x-user-id` 请求头**；路由鉴权挂在 router 上（`app.use('/admin', requireAdmin, routes)`），不要用 `req.path.startsWith('/admin/')` 这种字符串判断——Express 路由匹配大小写不敏感，`/Admin/` 会绕过去。
  - 真实 IP 必须由 nginx 用 `real_ip_header CF-Connecting-IP` 解出后**覆盖** `X-Forwarded-For`（`$remote_addr`，不要 `$proxy_add_x_forwarded_for`），否则按 IP 的限流会退化成全站共享额度。生产已装 `/etc/nginx/conf.d/00-cloudflare-realip.conf`（模板见 `server/nginx/`）。
  - `location /` 里的 `add_header` **不会继承**到 `try_files` 回落的 named location（如 `@backend`），兜底位置要单独写一遍安全头。
- **口令哈希（2026-12 起，评估 I-02）**：新口令用 **Argon2id**（`PasswordHasher`，m=19456/t=2/p=1，`bcrypt+jbcrypt` 只用于老账号），**客户端不再只发 md5**。
  - 协议：`password` 放明文，另带 `passwordMd5` 说明「这是明文」；只有 `passwordMd5` 缺失且 `password` 长得像 32 位 hex 时才按老客户端处理。
  - 兼容：`t_user` 新增 `password_legacy`（bcrypt(md5)），迁移期双写 —— 否则「新客户端登录一次、老版本就登不上」。
  - 登录命中老哈希且拿到明文时**就地升级**为 Argon2id；复杂度校验只对明文生效（以前校验的是 md5，规则等于没有）。
  - 收口：一两个版本后删 `password_legacy` 与 md5 分支，同时拒绝 32 位 hex 形态的 `password`。
- **强制更新与版本标识（2026-12 起）**：站点 `GET /update-policy.json` 下发 `{android:{minVersion}, flutter:{minVersion}}`；客户端检查更新时读它，低于 minVersion 就弹**不可关闭**的更新框（只留「立即更新」）。读不到一律按「不强制」处理。客户端每个 API 请求都带 `X-App-Version` / `X-App-Platform`（1.5.0 / 1.2.0 起），留给服务端做版本闸门；**更早的版本没有这个头，认不出来**，所以强制更新对历史版本无效。
  - 换签名那一版（1.5.0 / 1.2.0）不要指望强制：老客户端没有策略代码，而且覆盖安装会报签名冲突，只能靠公告 + 应用内说明推动手动卸载重装；真正的强制从下一个版本开始。
- **CSP（2026-12 起）**：`web/middleware.ts` 全站只上零风险子集（`frame-ancestors/base-uri/form-action/object-src`，不含 `script-src`，不影响内联脚本与 ISR）；`/admin` 额外上带 nonce 的严格策略，**目前是 `Content-Security-Policy-Report-Only`** + `report-uri /next-api/csp-report/`（只记日志）。观察期确认没有正常脚本被拦后，才把 header 名改成 `Content-Security-Policy`。
- **Two query layers**: JPA repositories in `dao/` for most queries, MyBatis-Plus for some complex ones
- **站内通知与收藏（2026-11）**：`t_notification`（博客/随笔评论回复；收件人=父评论作者，匿名父评论回退内容作者；**独立 `REQUIRES_NEW` 事务**，写失败只记日志，不影响评论）与 `t_bookmark`（唯一约束 `user_id+content_type+content_key`，DOC 的 key 是 `docId`）；接口 `/notifications/*`、`/bookmarks/*`。全局搜索改为 SQL 侧评分 + `LIMIT`，`SearchIndexInitializer` 启动时尽力创建 `pg_trgm` GIN 索引（`SEARCH_TRGM_ENABLED`，无权限/失败只告警，不阻断启动）。
- **搜索热度与搜索记录（2026-12）**：`POST /search/keyword`（body `{"keyword":"…"}`，旁路统计，永远返回成功、不记用户/IP）与 `GET /search/hot?limit=8`（`t_search_keyword` 按 `cnt desc, last_at desc`；行数不足时用热门标签补齐）。表由 `ddl-auto=update` 自动建，无需手工迁移。客户端搜索页空态显示「搜索记录」与「猜你想搜」：记录只存本机（Android DataStore、Flutter `getApplicationSupportDirectory()/search-history.json`，**不要放 cache 目录**，最多 10 条、去重、可单条删/清空），热搜三段兜底 `/search/hot → /getFullTagList → 整块隐藏`，失败不弹错。**热搜不能每次进页面都现拉**：服务端只要 3ms，但手机经 CDN 单程实测 1.5–2s，实测「猜你想搜延迟一下才出来」就是这段网络等待。客户端用进程内缓存 6h（`SearchSuggestCache`）+ 首页/启动预取，请求没回来时显示占位胶囊而不是空着，避免版式先空后蹦。
- **Android 深链（2026-11）**：`https://hanphone.cn/blog/*`、`/essays/*`、`/docs/*` 走 App Links（只注册 `hanphone.cn`；`middleware.ts` 会把其他 host 301 到它）。解析在 `android/.../util/DeepLink.kt`（纯函数 `java.net.URI`，便于 JVM 单测），`MainActivity` → `DeepLinkBus` → `AppNav` 导航。
- **热点聚合（Insight）**：`hot/` 包，采集器接口 `HotCollector`（热点条目）与 `ModelLeaderboardCollector`（模型榜单），`HotCollectScheduler` 每日 03:30 采集、`HotTriggerService` 提供后台异步手动触发。表：`hot_source` / `hot_item` / `hot_item_snapshot` / `hot_collect_run` / `hot_setting` / `model_entity` / `model_alias` / `model_benchmark` / `model_benchmark_snapshot` / `model_pricing` / `benchmark_meta`。公开接口 `/hot/{overview,feed,sources,leaderboards,benchmarks,models,vendors}`（`models` 支持 `q`/`vendor`/`sort=newest|name|price|context`/`limit`；`vendors` 返回归一后的厂商、重点厂商置顶），管理接口 `/admin/hot/*`（`collect` 异步、`status`、`settings/summary`）。信源：GitHub、Hugging Face（可用 `HF_ENDPOINT` 镜像）、AI 要闻（RSS）、Artificial Analysis、LMArena（可关）、MTEB、SWE-bench、Terminal-Bench、VBench、OpenRouter。厂商归一/重点排序见 `hot/model/VendorRegistry`（合并大小写、连字符、子品牌别名，如 Alibaba/Alibaba-ATH/Qwen、z-ai/Z.ai、Mistral/mistralai）。另：`hot/{leaderboards,models,vendors,models/compare}` 支持 `normalized` 参数（默认 true）——**仅展示层**，关闭则在 web/App 顶部「名称归一」开关处显示信源原始厂商名与名称后缀（实体合并不受影响）。

- **GitHub 展示数据采集（`github/` 包，2026-12）**：三张表由 JPA `ddl-auto=update` 自动建 —— `t_github_star`（`GithubStar`，主键=GitHub 仓库 id、含 `sort_index`、`pinned`、`topics` JSON 字符串、`fetched_at`）、`t_github_star_tag`（`GithubStarTag`，`repo_id+tag` 唯一）、`t_github_pages_repo`（`GithubPagesRepo`，主键=仓库名）。`GithubShowcaseCollector` 拉 `/users/HanphoneJan/starred`（分页保持 GitHub 返回顺序 → `sortIndex`）以及 `/users/hanphonejan/repos` + 逐仓库 `/repos/{owner}/{repo}/pages`（只保留 200 且带 `html_url` 的，404 视为未启用；403/429 视为限流放弃整轮）。`GithubShowcaseStore` 按 id/name upsert，采集**不覆盖** `pinned` 与标签，不再出现的仓库连同孤儿标签一起删。`GithubShowcaseScheduler` 每日 `github.collect.cron`（默认 `0 40 3 * * *`，与洞察 03:30 错开，`github.collect.enabled` 开关）；空库首次启动时 `GithubShowcaseBootstrap` 会异步补采一次，不必等定时任务或后台点击；`GithubShowcaseTriggerService` 异步手动触发（`AtomicBoolean` 单飞）；Token 配置 `github.collect.token=${GITHUB_TOKEN:}`（占位符回退 `hot.github.token`）。旧 docs 站 `star-tags.json` 已放在 `server/src/main/resources/github-star-tags-legacy.json`，`GithubShowcaseLegacySeeder` 只在 `t_github_star` 与 `t_github_star_tag` **都为空**时一次性导入标签（之后后台删空不会重灌）。接口：公开 `GET /stars`（`{lastUpdated,count,repositories,tags,pinned}`，`tags` 是 `repoId -> [tag]`）、`GET /opensource`（`{lastUpdated,count,projects}`）；后台 `/admin/github/*`：`GET /stars`（带 tags/pinned）、`PUT /stars/{repoId}/tags`（body `{"tags":["..."]}`）、`PUT /stars/{repoId}/pinned`（`{"pinned":true}`）、`POST /collect`、`GET /status`，都在 `/admin/**` 的 `TokenInterceptor` 之后。

### 文库统一阅读（2026-12）

- 文库不再由客户端各自解析原始文件，统一走服务端渲染：
  - `GET /api/docs/{docId}/render` → `{ docId, title, type, html, version }`（docx 用 mammoth、md 用 marked、html 清洗；pdf 只返回 type/version）。
  - `GET /api/docs/{docId}/file?download=1` → 原文件流；PDF 默认 `inline` 并透传 `Range`，供 Web iframe / App 内嵌阅读。
  - `GET /api/docs/{docId}/html` → 原始 HTML 文档，响应带 `Content-Security-Policy: sandbox allow-scripts ...`（不含 `allow-same-origin`）；Web 阅读页用 `sandbox="allow-scripts ..."` 的 iframe 加载，保留完整样式/交互但脚本无法读取本站登录态。
- 渲染在 `admin-file/lib/doc-render.js`（`GET /internal/docs/render`，仅 `x-internal-key` 可调，只读 `blog/docs/`），**必须在 admin-file 执行 `pnpm install`**（新增 mammoth / marked / sanitize-html）。
- `file.hanphone.cn` 对 `.svg/.html/.xml` 仍强制 `Content-Disposition: attachment`（安全基线 M-05），阅读路径不要再直连 `file.hanphone.cn` 原始 HTML；`XssFilter` 的 `X-Frame-Options: SAMEORIGIN` 已能允许 Web 同源 iframe 加载 `/api/docs/{id}/file` 与 `/api/docs/{id}/html`，无需放宽 `file.hanphone.cn` 的 `X-Frame-Options: DENY`。
- 三端阅读页：Web `/docs/[...slug]/`（可读路径如 `/docs/寒枫的作品集/《风》/`，由 `docPrettySegments`/`buildDocPrettyPath` 生成；旧 docId / 编码文件名链接在页面内跳转到可读路径；HTML 用 sandboxed iframe，文本用 `doc-read-prose`，PDF 用 `PdfReader.tsx` 的 PDF.js + canvas 连续滚动阅读器——**不要回退到浏览器原生 PDF iframe**，深色工具条不可控且内嵌滚动会卡住；worker 由 `web/scripts/copy-pdf-worker.mjs` 在 predev/prebuild 复制到 `public/pdf.worker.min.mjs`；`docLoader` 的 fetch 必须用 `revalidate: 300`，写成 `0` 会让 `[...slug]` 无法静态预渲染、页面每次动态 SSR 很慢）；HTML 头部提供「新标签页打开」直链 `/api/docs/{docId}/html`；Android `DocReaderScreen`（文本 WebView 关闭 JS、PDF 用 `PdfRenderer` 带缩放；HTML 走 `WebViewScreen(loadAsHtml=true, injectAuth=false)`）；Flutter `DocReaderScreen`（`flutter_widget_from_html_core` 渲染文本，`pdfrx` 渲染 PDF）。原文件下载统一由各端显式「下载」按钮触发。
- 后端 `DocReaderServiceImpl` 调 admin-file 走 `file.service.internal-url`（默认 `http://127.0.0.1:4000`），不要再绕公网 `file.hanphone.cn`（会多 5-10 秒）；原始 HTML 响应会把外链 CSS 改成非阻塞、Tailwind CDN 加 `defer` 并注入 `window.tailwind.config` 占位（`DocShowController.optimizeRawHtml`）。
- 移动端/桌面阅读器顶栏统一两个操作：**下载到本机**（Android 原生走 OkHttp + MediaStore `Downloads/`；Flutter Android 走 `hanphone/docs` MethodChannel 的 `saveToDownloads`，桌面走 `file_selector` 保存对话框）与**用其他应用打开**（下载到缓存 `cacheDir/docs/` 后经 FileProvider + `Intent.createChooser(ACTION_VIEW)`；Flutter 桌面用 `xdg-open`/`open`/`cmd start`）。Android 的 `file_paths.xml` 与 Flutter 的 `update_paths.xml` 都必须保留 `<cache-path name="docs" path="docs/" />`。Flutter 移动端（Android/iOS）的 HTML 用 `webview_flutter` 渲染原始页面（`loadHtmlString` + 同页锚点用 JS `scrollIntoView`），桌面回退纯 Dart 渲染。
- 阅读器第一期（2026-12）：三端都有字号/行距/背景主题（跟随、白、护眼、夜间）与按文档的阅读进度记忆；Web 偏好存 `localStorage['doc-reader-prefs.v1']`、进度 `doc-reader-progress.v1:{docId}`，PDF 头部有页码输入跳转；Android 存 SharedPreferences `doc_reader_prefs`（`progress_{docId}`），Flutter 存 `settings/reader_prefs.json` 与 `settings/doc_progress.json`（`DocProgressStore`）。旧独立小说页 `/play/read/replicant` 已删除并 308 到文库《复制人》。

### Environment Variables

- Frontend env: copy `web/env.example` → `web/.env.local`
- 聊天前端构建变量：`apps/chat-client/.env` 需有 `VITE_API_BASE_URL=/chat-api`、`VITE_AUTH_BASE_URL=https://hanphone.cn`（生产）；漏配时产物里会留 `{}.VITE_*`，登录地址变成 `undefined/api/login`，Nginx SPA 兜底返回 200 HTML，所以只报「登录请求失败」、没有 404。
- 聊天附件（2026-12）：由 `chat-server` 自管，**不要放进 `admin-file` 的公开静态目录**。`POST /chat-api/api/files`（Bearer，单文件 ≤20MB，单消息一个文件）→ 消息存 `kind='file'` + `meta={fileId,name,size,mime,image,width?,height?}`，`content` 存 `[图片]` / `[文件] 文件名` 让旧客户端按占位文本降级；私信附件校验上传者/会话对方，公共聊天室附件公开；位图生成最长边 1600 的 webp 预览并去 EXIF，非位图（含 SVG/HTML）一律 `Content-Disposition: attachment` + octet-stream + sandbox CSP，绝不 inline。文件落 `CHAT_UPLOAD_DIR`（`originals/`/`previews/`/`tmp/`，生产 `/home/hanphone/server_file/chat-uploads`，需纳入备份），未绑定附件 24 小时清理，管理员删公共消息同步删文件；nginx `/chat-api` 必须 `client_max_body_size 25m` + `proxy_request_buffering off`。Web/Android/Flutter 私信均已接（Web 回形针/粘贴/拖拽；Android/Flutter 系统文件选择器、上传进度、图片带 Bearer 预览并点开大图、其余下载卡片；Android 下载走 MediaStore Downloads，Flutter 走 `doc_file_actions.saveDocFile`；上传/下载前处理 access 过期与 401 刷新重试）；公共聊天室 Web / Android / Flutter 发送入口暂未开放。主站悬浮聊天 iframe sandbox 已加 `allow-downloads`（待随主站发布生效）。协议细节见 `docs/chat/android-protocol.md`。
- 访客地图：腾讯位置 `LOCATION_KEY` 是域名白名单 key，服务端 `fetch` 必须带 `Referer`（`web/src/lib/location.ts` 已处理），否则返回 `status 110` 并回退到默认坐标。
- Backend env: copy `server/env.example` → `server/.env`
- 全局搜索索引：`SEARCH_TRGM_ENABLED=true`（默认开）。启动时 `SearchIndexInitializer` 创建 `pg_trgm` 扩展与 GIN 索引；DB 用户无权限时只打 warn，搜索退化为顺序扫描（SQL 仍只回最多 N 行）。
- Internal service auth: `INTERNAL_API_KEY` in backend `.env` for service-to-service calls (e.g., hanphone-chat → blog API)。**admin-file 也要配同一个 key**（`server_file/.env`）：博客 server 用它以 `x-internal-key` 调文件服务上传/回收文件；缺失时内部认证被禁用，删除文件会静默失败（2026-11 已补上，外链头像转存也依赖它）。
- FCM 推送（Android 杀进程兜底）：**热点更新由博客 server 直接发送**——`FcmPushService` 自实现 FCM v1 REST（HTTP/1.1 + `FCM_PROXY`，如 mihomo `http://127.0.0.1:7890`；`firebase-admin` messaging 走 HTTP/2 直连、不支持代理，国内服务器必走代理否则 ETIMEDOUT）。热点采集完成后 blog 向 `device_token` 表全部设备广播（`data.type=hot`，通知渠道 `hot_updates`）；设备经 `POST /api/devices` 上报（`token` 头关联用户 / 匿名仅收热点），凭证 `FCM_SERVICE_ACCOUNT`。**过渡兜底**：博客尚无设备 token（App 未升级到上报博客的版本）时经 `CHAT_API_BASE_URL`（默认 `http://127.0.0.1:4010`）调 chat-server `/chat-api/internal/push` 广播（`x-internal-key` = chat↔blog 共享密钥，即 chat-server 的 `BLOG_INTERNAL_KEY` == blog 的 `INTERNAL_API_KEY`；用 `HOT_PUSH_CHAT_FALLBACK=false` 可关）。私信推送仍由 chat-server 发送（同样 `FCM_SERVICE_ACCOUNT`/`FCM_PROXY`），**仅当接收方无在线 socket 时**才推（在线走 socket 通知，天然去重，`data.type=private`），设备上报端点 `POST /chat-api/api/devices`；需放置 `android/app/google-services.json`，**缺失时 FCM 自动禁用、构建仍成功**。
- Visitor IP geo stats: `GEO_DB_PATH` in backend `.env` points to a **DB-IP City Lite** mmdb file (globally covers IP→country/region; missing file degrades to "unknown region"). Auto-update monthly via `server/scripts/update-dbip.sh` (see `server/DEPLOYMENT.md` §7). Frontend world map displays country names in Chinese via `web/src/lib/countryZh.ts` mapping.
- 热点聚合：`GITHUB_TOKEN`（GitHub 配额）、`AA_API_KEY`（Artificial Analysis 免费 key）、`HF_ENDPOINT`（国内可设 `https://hf-mirror.com`）、`HOT_LMARENA_ENABLED`、`HOT_PROXY`（服务器侧代理，如 `http://127.0.0.1:7890`；LMArena 与 **`*.hf.space`（MTEB / VBench）自动走它**，其余信源直连——`datasets-server.huggingface.co` 国内直连不可达、hf.space 会 DNS 抖动；服务器跑 mihomo 见 server/DEPLOYMENT.md §8）、`HOT_COLLECT_ENABLED` / `HOT_COLLECT_CRON`；AI 摘要可用 `HOT_SUMMARY_*` 或在后台「聚合数据」配置 URL/Key/Model/自定义 Header（**注意**：opencode zen 分两个入口——Console 按量付费 `https://opencode.ai/inference/openai/v1`（旧别名 `/zen/v1`），Go 订阅 `https://opencode.ai/inference/go/openai/v1`（旧别名 `/zen/go/v1`，须带 `x-opencode-session`）；**把 Go 的 Key 配到 Console 入口会报 402 `Insufficient account funds`**，看起来像没额度，实际是入口用错；推理模型 `max_tokens` 要给足否则空摘要）。前端服务端取内网后端用 `API_INTERNAL_BASE_URL`（**直连 8090，无 `/api` 前缀**，nginx 才加 `/api`）。榜单口径/归一/采集器的坑见 server/TECHNICAL_DOCUMENT.md「热点聚合」→「经验与坑」。
- 网易云音乐 Cookie 自动刷新：外部 cron 调用 `GET /next-api/cron/refresh-netease-cookie/`（须带尾斜杠 + `x-internal-key`），见 `web/CRON_SETUP.md`。

## CI (GitHub Actions)

Three jobs on push/PR to main: server tests (Maven), web unit tests (Vitest) + `tsc --noEmit`, build verification (Gomoku + Photo Wall + Web). Web 测试不再 `|| true`，失败会让流水线红。See `.github/workflows/ci.yml`.

**Android 正式签名（2026-12 起，自管 offline release keystore）**：
- keystore 是 `~/.hanphone-keys/hanphone-release.jks`（RSA 4096 / 30 年，别名 `hanphone`），口令同目录 `password.txt`（600）。**绝不用 debug key 签正式包** —— 那把 key 口令是公开的 `android`、文件同机可读，谁拿到机器谁就能发「官方更新」。
- 两个包（原生 `com.hanphone.blog`、Flutter `cn.hanphone.blog.app`）共用这一把，证书 SHA-256 `a8b9fec9…3c37`。
- 本机 release 构建：直接读 `~/.hanphone-keys/`；CI：`flutter.yml` 从 Secret `ANDROID_RELEASE_KEYSTORE_B64` 还原到 `$RUNNER_TEMP`，并通过 `HANPHONE_KEYSTORE{,_PASSWORD}` / `HANPHONE_KEY_ALIAS` / `HANPHONE_KEY_PASSWORD` 注入（四个 Secret 已配好）。**没有 keystore 时 release 任务直接失败**（两个 gradle 里都有 `taskGraph.whenReady` 守卫），不会悄悄出一个 debug 签名的包。
- `tool/package_android.sh` 打包后逐个 APK 校验指纹，必须等于上面的 `a8b9fec9…`。
- 换签名 = 老用户必须卸载重装：`web/public/.well-known/assetlinks.json` 过渡期要**同时列新旧指纹**，迁移完成后才删旧的 `0fa2ee10…`。
- **换机器构建**：把 keystore + 口令复制过去，**绝不重新生成**（新 key = 新 App 身份，装过的设备全部签名冲突）。放到 `~/.hanphone-keys/` 后跑 `scripts/setup-signing.sh` 校验指纹；CI 构建不需要本机密钥（走 4 个 Secret）。
- GitHub 的 Secret **值读不回来**，所以 keystore 与口令必须另做离线备份：`gpg -c --cipher-algo AES256 hanphone-release.jks`，口令放进密码管理器，备份文件放另一处（两份异地）。

## Key Documentation

- [项目总览](project.md) / [模块地图](module.md)（产品定位、仓库结构、各模块职责与依赖）
- [前端开发指南](web/README.md) / [前端技术文档](web/TECHNICAL_DOCUMENT.md)
- [后端开发指南](server/README.md) / [后端技术文档](server/TECHNICAL_DOCUMENT.md)
- [测试指南](TESTING.md)
- [媒体加载：原片保留 + HLS](docs/media-delivery.md)（admin-file 视频转码 / 图片 srcset / nginx / Cloudflare Cache Rule）
- [部署指南](server/DEPLOYMENT.md)（Systemd / Docker）
- [Swagger 使用说明](server/SWAGGER_USAGE.md)
- [Android 客户端 AI 交接文档](android/HANDOVER.md)（架构/接口坑/设计规范/踩坑记录/开发规矩 —— 接手 Android 开发必读）
- [Flutter 多端客户端](flutter/README.md)（Linux/Windows/macOS/iOS/Android 一套代码；代码目录 `flutter/`，M0–M6/M8/M9 已落地并出包）
- [系统架构](docs/architecture.md) / [关键决策](docs/decisions.md) / [运维与发布](docs/operations.md)
- [聊天协议/部署文档](docs/chat/)（`android-protocol.md` ← App 对接 hanphone-chat 的协议"唯一事实来源"；`DEPLOYMENT.md` 生产部署；`technical/` 设计文档）
