# 前端技术文档

> [返回前端文档](./README.md)

---

## 项目结构

```
web/src/
├── app/                        # Next.js App Router
│   ├── (main)/                 # 前台路由组
│   │   ├── page.tsx            # 首页
│   │   ├── layout.tsx          # 前台布局
│   │   ├── about/              # 关于我页面
│   │   ├── blog/               # 博客模块
│   │   │   ├── page.tsx        # 博客列表
│   │   │   └── [id]/           # 博客详情
│   │   ├── docs/               # 文档中心
│   │   │   ├── page.tsx        # 文档列表
│   │   │   └── [id]/           # 文档详情
│   │   ├── essays/             # 随笔页面
│   │   ├── links/              # 友情链接
│   │   ├── messages/           # 留言板
│   │   ├── projects/           # 项目展示
│   │   ├── privacy/            # 隐私政策
│   │   ├── terms/              # 用户协议
│   │   ├── error/              # 错误页面
│   │   ├── components/         # 前台专用组件
│   │   └── hooks/              # 前台专用 Hooks
│   │
│   ├── admin/                  # 管理后台
│   │   ├── page.tsx            # 管理后台首页
│   │   ├── layout.tsx          # 后台布局
│   │   ├── blogs/              # 博客管理
│   │   ├── blog-input/         # 博客编辑/新建
│   │   ├── blog-files/         # 博客文件管理
│   │   ├── essays/             # 随笔管理
│   │   ├── links/              # 友情链接管理
│   │   ├── projects/           # 项目管理
│   │   ├── tags/               # 标签管理
│   │   ├── types/              # 分类管理
│   │   ├── users/              # 用户管理
│   │   ├── comments/           # 评论管理
│   │   └── personal/           # 个人资料管理
│   │
│   ├── api/                    # API 路由 (文档相关)
│   ├── next-api/               # Next.js API 路由 (元数据)
│   ├── offline/                # PWA 离线页面
│   ├── layout.tsx              # 根布局
│   ├── globals.css             # 全局样式
│   ├── sw.ts                   # Service Worker
│   ├── manifest.ts             # PWA Manifest
│   ├── sitemap.ts              # 站点地图
│   └── robots.ts               # 爬虫配置
│
├── components/                 # 全局组件
│   ├── Header.tsx              # 导航头部
│   ├── Footer.tsx              # 页脚
│   ├── LoginForm.tsx           # 登录表单
│   ├── RegisterForm.tsx        # 注册表单
│   ├── UserInfoForm.tsx        # 用户信息表单
│   ├── Live2DWidget.tsx        # Live2D 看板娘
│   ├── JsonLd.tsx              # JSON-LD SEO
│   ├── BackgroundImage.tsx     # 背景图组件
│   ├── BackgroundSettings.tsx  # 背景设置
│   ├── AdminHeader.tsx         # 后台头部
│   ├── charts/                 # 图表组件
│   └── shared/                 # 共享 UI 组件
│
├── contexts/                   # React Context
│   ├── ThemeProvider.tsx       # 主题管理
│   └── UserContext.tsx         # 用户状态管理
│
├── hooks/                      # 自定义 Hooks
│   ├── useCachedData.ts        # 数据缓存
│   ├── useDebounce.ts          # 防抖
│   ├── useImageUpload.ts       # 图片上传
│   ├── useInfiniteScroll.ts    # 无限滚动
│   ├── useInlineEdit.ts        # 行内编辑
│   ├── useLocalStorage.ts      # LocalStorage
│   ├── usePagination.ts        # 分页
│   └── usePersonalProfile.ts   # 个人资料
│
├── lib/                        # 工具库
│   ├── api.ts                  # API 请求封装
│   ├── constants.ts            # 常量定义
│   ├── labels.ts               # 文案标签
│   ├── location.ts             # 地理位置
│   ├── site-config.ts          # 站点配置类型与兜底默认值
│   ├── site-config-server.ts   # 服务端读取 /site-config
│   ├── seo-config.ts           # 统一 Metadata 生成
│   ├── slugify.ts              # URL  slug 生成
│   ├── utils.ts                # 通用工具函数
│   └── Alert.tsx               # 全局弹窗
│
├── types/                      # TypeScript 类型
└── assets/                     # 静态资源
```

---

## 路由设计

### 前台路由 (app/(main)/)

| 路由 | 文件 | 说明 |
|------|------|------|
| `/` | page.tsx | 首页 |
| `/about` | about/page.tsx | 关于我 |
| `/blog` | blog/page.tsx | 博客列表 |
| `/blog/[id]` | blog/[id]/page.tsx | 博客详情 |
| `/docs` | docs/page.tsx | 文档列表 |
| `/docs/[id]` | docs/[id]/page.tsx | 文档详情 |
| `/essays` | essays/page.tsx | 随笔 |
| `/links` | links/page.tsx | 友情链接 |
| `/rss` | rss/page.tsx | RSS 订阅 |
| `/messages` | messages/page.tsx | 留言板 |
| `/music` | music/page.tsx | 音乐库（网易云歌单 / 歌词 / 倍速） |
| `/projects` | projects/page.tsx | 项目展示 |
| `/privacy` | privacy/page.tsx | 隐私政策 |
| `/terms` | terms/page.tsx | 用户协议 |
| `/error` | error/page.tsx | 错误页面 |
| `/insight` | insight/page.tsx | 热点聚合（热点流 / 模型榜单 / 模型对比） |
| `/search` | search/page.tsx | 全局搜索结果页（类型筛选、snippet 高亮；noIndex） |
| `/notifications` | notifications/page.tsx | 站内通知（评论/回复；需登录；noIndex） |
| `/bookmarks` | bookmarks/page.tsx | 我的收藏（博客/随笔/文档；需登录；noIndex） |
| `/sessions` | sessions/page.tsx | 登录设备（当前设备高亮、单个下线；需登录；noIndex） |

### 认证路由 (app/(auth)/)

| 路由 | 文件 | 说明 |
|------|------|------|
| `/login` | login/page.tsx | 独立登录页（复用 `LoginForm` 的 `mode="page"` 双态）；支持 `?next=` 登录后回跳，noIndex |
| `/register` | register/page.tsx | 独立注册页（复用 `RegisterForm` 的 `mode="page"` 双态）；支持 `?next=`，noIndex |

> 主站 Header 里的登录/注册弹窗仍复用同一对表单组件的默认 `mode="modal"`；后台 401 跳 `/login?next=...`，`/admin/*` 由 `AdminGuard` 在客户端校验登录态（等 `UserContext.authReady` 后判断，避免刷新时误踢）。

### 管理后台 (app/admin/)

| 路由 | 文件 | 说明 |
|------|------|------|
| `/admin` | page.tsx | 后台首页/仪表盘 |
| `/admin/blogs` | blogs/page.tsx | 博客列表管理（顶部二级导航：列表/分类/标签） |
| `/admin/blogs/new` | blogs/new/page.tsx | 撰写博客 |
| `/admin/blogs/categories` | blogs/categories/page.tsx | 博客分类管理 |
| `/admin/blogs/tags` | blogs/tags/page.tsx | 博客标签管理 |
| `/admin/files` | files/page.tsx | 文件管理 |
| `/admin/docs` | docs/page.tsx | 文档管理 |
| `/admin/essays` | essays/page.tsx | 随笔管理 |
| `/admin/links` | links/page.tsx | 友情链接管理 |
| `/admin/projects` | projects/page.tsx | 项目管理 |
| `/admin/users` | users/page.tsx | 用户管理 |
| `/admin/comments` | comments/page.tsx | 评论管理 |
| `/admin/personal` | personal/page.tsx | 个人资料设置 |
| `/admin/insight` | insight/page.tsx | 热点聚合（手动采集 / 信源健康 / AI 摘要配置） |
| `/admin/stars` | stars/page.tsx | GitHub Stars 展示管理 |

---

## 组件架构

### 全局组件 (components/)

| 组件 | 用途 |
|------|------|
| Header.tsx | 前台导航头部，包含登录状态 |
| Footer.tsx | 页脚 |
| LoginForm.tsx | 登录弹窗表单 |
| RegisterForm.tsx | 注册弹窗表单 |
| UserInfoForm.tsx | 用户信息编辑表单 |
| Live2DWidget.tsx | Live2D 看板娘挂件 |
| JsonLd.tsx | JSON-LD 结构化数据（SEO） |
| BackgroundImage.tsx | 背景图组件 |
| BackgroundSettings.tsx | 背景设置 |
| AdminHeader.tsx | 后台顶部导航 |
| charts/ | ECharts 数据可视化组件 |
| shared/ | 共享 UI 组件（Button, Modal 等） |

### 前台专用组件 (app/(main)/components/)

前台页面特定的组件，如博客卡片、评论列表等。

---

## 状态管理

### ThemeProvider (contexts/ThemeProvider.tsx)

主题切换管理（亮色 / 暗色 / 马卡龙 / 赛博朋克）。主题以 `html` 上的 class 表示
（`light` / `dark` / `theme-macaron` / `theme-cyber`），首屏由 `layout.tsx` 的内联脚本
在绘制前写入，避免闪白。该脚本会在 React hydration 前修改 `<html>` 的 class，因此根节点
必须保留 `suppressHydrationWarning`，否则会报 HTML 属性 hydration mismatch（仅 dev 可见，
但会污染控制台并弹出错误遮罩）。

`globals.css` 同时按主题声明 `color-scheme`（暗色主题为 `dark`），让日期选择器、
复选框、自动填充底色、滚动条等浏览器原生 UI 跟随主题；新增主题时需要一并补上。

### UserContext (contexts/UserContext.tsx)

用户登录状态全局管理。

### BookmarkContext (contexts/BookmarkContext.tsx)

收藏状态（只存 `Set<"BLOG:12">` 这样的 key 集合，不存标题/封面）。登录后只拉一次
`GET /bookmarks`；`add/remove/toggle` 先乐观更新、失败回滚；401 后停止请求，退出登录清空。
放在 `(main)/layout.tsx` 的 `ChatNotifyProvider` 内层，保证 Header 与所有页面都能用。
收藏列表页自己拉 `/bookmarks?type=` 取元数据。

---

## 自定义 Hooks (hooks/)

| Hook | 用途 |
|------|------|
| useCachedData | 带缓存的数据获取 |
| useDebounce | 防抖处理 |
| useImageUpload | 图片上传逻辑 |
| useInfiniteScroll | 无限滚动加载 |
| useInlineEdit | 行内编辑功能 |
| useLocalStorage | LocalStorage 封装 |
| usePagination | 分页逻辑 |
| usePersonalProfile | 个人资料管理 |

---

## API 封装 (lib/api.ts)

统一封装后端 API 调用，包含：
- 请求拦截（添加 Token）
- 响应拦截（错误处理）
- 各模块 API 方法（blogApi, userApi 等）

---

## 热点聚合页 (app/(main)/insight)

集热点流、模型榜单与模型对比于一体，数据来自后端 `/hot/*` 公开接口。

- `page.tsx` 为 **`force-dynamic`** 按请求渲染（数据每日更新，避免构建期预渲染/缓存导致空数据）。服务端取数优先使用 `API_INTERNAL_BASE_URL`（**内网直连后端 8090，无 `/api` 前缀**），未配置时回落到 `NEXT_PUBLIC_API_BASE_URL`。
- 同目录组件：
  - `InsightClient.tsx` — 热点 / 榜单 / 对比 三视图、分区与模态切换、趋势图容器；页脚「数据来源」为**换行 chips**
  - `ComparePanel.tsx` — **结果优先**布局 + 紧凑工具栏；选择器为弹层（**按榜单 / 按公司 / 搜索**，数据来自 `/hot/leaderboards`、`/hot/vendors`、`/hot/models?vendor=&sort=newest|name|price|context`），**默认预置六家代表厂商各自最强**（DeepSeek / Z.ai / Kimi / Anthropic / OpenAI / Google，取自文本榜排序）；能力雷达、价格-能力散点、明细表（只列至少一个模型有分的口径）、**导出图片**（`html-to-image`）与**分享链接**（`?view=compare&models=...`）
  - `LeaderboardTrend.tsx` — 榜单近 30 天分数趋势折线（echarts 按需加载）
- 后端接口：`/hot/models` 支持 `vendor`+`sort`，`/hot/vendors` 返回归一后的厂商（重点厂商置顶）；写死的 `/hot/models/featured` 已移除。
- 后台 `/admin/insight`（导航「聚合数据」）：**异步触发采集**（`POST /admin/hot/collect` + 轮询 `GET /admin/hot/status`）、信源健康、**采集记录（服务端分页 + 筛选 + 排序：触发方式 / 结果 / 明细关键词 / 日期区间 / 时间正倒序 / 每页条数）**、**AI 摘要配置**（URL / Key / Model / 自定义 Header；OpenAI 兼容接口。opencode zen 注意选对入口：Console 按量付费 `https://opencode.ai/inference/openai/v1`（旧 `/zen/v1`），Go 订阅 `https://opencode.ai/inference/go/openai/v1`（旧 `/zen/go/v1`，需 `x-opencode-session`）——把 Go 的 Key 配到 Console 入口会报 402 `Insufficient account funds`；推理模型需给足 `max_tokens`）、**模型归一重建**（`POST /admin/hot/models/rebuild-normalization`，先「预演」再「执行重建」，合并历史重复实体）。
- 页面标题统一由 `createMetadata(title, desc, { path, keywords })` 生成，形如 `{title} | 云林有风 | 寒枫的博客`。

---

## 搜索 / 站内通知 / 收藏 / 登录设备（2026-11）

- **搜索**：Header 下拉仍只展示前 10 条；回车或「查看全部结果」进入 `/search/?q=…&type=…`。
  结果来自 `GET /api/search`，服务端返回 `snippet`（Jsoup 去 HTML 的纯文本）；前端用 React 片段包
  `<mark>` 高亮，**不用 `dangerouslySetInnerHTML`**。类型：博客/随笔/项目/文档。
- **站内通知**：`NotificationBell` 在 Header（未登录不渲染），每 60s + focus 拉
  `/notifications/unread-count`；点开才拉最近 6 条。`/notifications/` 支持全部/未读筛选、分页、
  全部已读。点条目先 `POST /{id}/read` 再跳 `url`；随笔目标 `/essays/#id` 依赖
  `EssayClient` 的 `hashchange` 定位。
- **收藏**：`BookmarkButton` 接入博客详情、随笔卡片、文库列表/详情；`/bookmarks/` 按类型分 Tab。
  登录后 `BookmarkContext` 一次拉全集，按钮只读 Context，避免每张卡片发 `status` 请求（N+1）。
- **登录设备**：`/sessions/` 走 BFF `/next-api/auth/sessions`，当前设备高亮；下线前弹确认，
  下线当前设备会直接退出登录。BFF 请求带 15s 超时，避免上游卡住时页面永远停在骨架屏。
- **页面外壳**：搜索/通知/收藏/设备四页统一用 `components/shared/PageShell.tsx`
  （`PageShell` 负责 `relative z-10` 与页面底色，`PageHeader` / `LoginRequired` / `ListSkeleton` 复用）。
  背景遮罩是 `fixed z-[1]`，新增 `(main)` 页面必须位于 `relative z-10` 容器内。
- **预渲染**：`/search` 用 `useSearchParams`，页面必须包 `Suspense`；四个页面均 `noIndex`。

## 音乐库（app/(main)/music）

- 数据：站点 BFF `/next-api/music`（`type=playlist|song|lrc|pic`，网易云歌单 `2093306814`），
  服务端带加密 Cookie 换取播放地址，客户端只负责展示与播放。
- 播放：原生 `HTMLAudioElement`；进度条/音量/循环模式/播放列表均在底部控制条。
- 倍速：`0.5×–2.0×` 六档，写 `playbackRate` 与 `defaultPlaybackRate`（换源不被重置），
  随 `music_player_state` 存 localStorage，刷新恢复。

## 聊天未读角标与浏览器通知 (contexts/ChatNotifyProvider.tsx)

主站自身没有聊天 UI（悬浮按钮 `FloatingChat` 打开 `/chat/public` 公共聊天室 iframe），但需要未读角标与系统通知，因此 `(main)/layout.tsx` 用 `ChatNotifyProvider` 包住前台，自行连一条 socket：

- 连接：`io(NEXT_PUBLIC_CHAT_SOCKET_URL || 同源)`，path `/chat-api/socket.io`；已登录则用博客 JWT `authenticate`（与 chat-client 同一鉴权）；25s 心跳。
- 公共未读：`publicHistory` 首次访问建立基线（不把历史算未读），此后按 `localStorage.chat_public_last_read_id` 计未读；`publicMessageBroadcast` 实时 +1。打开悬浮聊天窗即视为已读（清零并落盘最新 id）→ 悬浮按钮红色数字角标（>99 显示 99+）。
- 浏览器通知（Notification API）：收到非本人私信（`message`，跳过 AI 自动回复）始终弹；公共新消息仅在页面切到后台（`document.visibilityState !== 'visible'`）时弹，前台只更新角标。权限在首次打开聊天窗（用户手势）或点击角标头部的铃铛按钮时申请。
- 未登录访客连接 socket 也能统计公共未读；私信通知需登录（取 `useUser()` 的 token/userInfo）。
- 生产依赖 nginx 将 `/chat-api` 反代到 chat-server（同源，无需额外 CORS）。

---

## 技术栈

- **框架**: Next.js 15.x + React 18.x
- **语言**: TypeScript 5.x
- **样式**: Tailwind CSS 4.x
- **UI**: Ant Design 5.x
- **PWA**: Serwist 9.x
- **测试**: Vitest + @testing-library/react + Playwright
