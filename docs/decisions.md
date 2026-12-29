# 关键决策记录（ADR 摘要）

> 只记录影响跨模块边界、数据/安全/发布口径的已生效决策与原因；具体实现与踩坑细节见 [AGENTS.md](../AGENTS.md)。新增重大决策时在此追加「日期 + 决策 + 原因 + 约束」。

| 主题 | 决策（当前生效） | 主要原因 / 约束 |
| --- | --- | --- |
| 客户端形态 | **Android 原生与 Flutter 多端并存**，独立包名 `com.hanphone.blog` / `cn.hanphone.blog.app`、独立版本线 `v*` / `app-v*` | 原生持续作为主力移动端与功能蓝本；Flutter 用一套代码覆盖 Linux/Windows/macOS/Android/iOS。Flutter 不声明 App Links，避免与原生抢深链 |
| 平台优先级 | Flutter 已出包 Linux / Windows / Android；macOS/iOS 因无 Apple 开发者账号跳过签名、构建与分发 | 用户明确要求跳过 Apple 账号；桌面端不做内置 WebView、不做通话入口与 FCM 推送 |
| 跨端视觉 | Android 与 Flutter **共用同一套 token 与组件口径**（白画布 + 发丝边卡片、行式表单、搜索胶囊、线性图标等），不做两套视觉 | 两端长期维护，样式必须逐项对齐；以 `AGENTS.md`「客户端视觉口径」为唯一口径 |
| 调试/正式包隔离（2026-12） | 两端 debug 变体加 `applicationIdSuffix=".debug"` + `versionNameSuffix="-debug"`，应用名「云林有风 Debug」；release 保持原包名与正式签名 | 调试包与正式包可同机并存，避免签名冲突；禁止用 9999/10000 build-number 抬版本覆盖正式包（会让后续官方更新被判降级）；原生 debug 跳过 google-services、无推送；debug 不参与 App Links 校验 |
| Web 渲染 | 列表/详情页 `revalidate = 300`（ISR，必须字面量）；发布后约 5 分钟内生效；重建前删 `.next/cache` | 早期详情页漏 `revalidate` 被当构建期快照（一年不更新）；Next 的 fetch 默认 `force-cache` 会跨构建复用旧正文 |
| 文库统一阅读 | 服务端渲染 docx/md/html（`admin-file/lib/doc-render.js`），客户端不各自解析；Web 用 sandbox iframe，移动端用原生/受控 WebView；PDF 用 PDF.js / PdfRenderer / pdfrx，不回退浏览器原生 iframe | 统一阅读样式与安全边界；避免各端解析差异；`file.hanphone.cn` 强制附件下载导致直接 WebView 白屏 |
| 口令哈希 | 新口令 **Argon2id**；客户端发明文 `password` + `passwordMd5` 标记；老账号 `bcrypt(md5)` 兼容并双写 `password_legacy`，命中明文时就地升级 | 纯 md5 方案安全强度不足；需要老客户端兼容窗口；收口时同时拒绝 32 位 hex password 并删除 legacy |
| 长期登录 | access 30 分钟 + refresh 90 天（哈希入库、每次轮换、重放吊销整会话）；Web refresh 放 HttpOnly Cookie BFF，App 本地安全存储 | 兼顾安全与长期登录；改密提升 `password_version` 并吊销其他会话 |
| 文件域与上传 | 文件服务独立域 `file.hanphone.cn`（`admin-file`）；服务间 `x-internal-key`；公开链接只接受 http/https；列表只加载缩略图 | 历史存储与 nginx 配置已分离；外链不作为托管文件删除；避免大图拖垮带宽与客户端缓存 |
| 即时通信 | Socket.IO 走 `/chat-api`；access 30 分钟，重连前过期先 refresh；Flutter 强制 websocket transport | 轮询 transport 在 native 端会挂起握手；服务端 60s 无心跳强制断连 |
| 聊天附件（2026-12） | 由 `chat-server` 自己存储与鉴权（`chat_files` + `CHAT_UPLOAD_DIR`），不复用 `admin-file` 公开静态目录；消息 `kind='file'` + 占位 `content`，单文件 ≤20MB | 私信附件需要会话级 ACL 与删消息回收，公开静态 URL 无法撤销；旧客户端至少能显示占位文本；同一服务内绑定/清理/备份最简单 |
| 1:1 语音/视频通话 | 复用现有「用户 ↔ 管理员」私信关系，WebRTC P2P + 自建 coturn TURN 中继；信令复用 Socket.IO `call:*`；通话结束写一条 `kind=call` 消息；首版被叫需在线，离线推送后续做 | 不引入新关系模型与媒体服务器；TURN 凭证短时效签发，静态密钥不下发客户端；Flutter 桌面不提供通话入口 |
| 热点聚合 | 每日定时 + 后台手动触发采集，公开接口 `/hot/*`；厂商归一仅做展示层（可开关），实体合并按规范化规则；`/hot/models/featured` 已删除，选择器从榜单实时构建 | 归一展示与实体拆分分开，避免合并错模型；不维护写死的代表模型清单 |
| 搜索 | 公开搜索 SQL 侧评分 + LIMIT；可选 `pg_trgm` GIN 索引（无权限降级顺序扫描）；搜索历史只存本机，热搜进程内缓存 6h 并由首页预取 | 手机访问热搜单程 1.5–2s，不能每次进页现拉；搜索记录属于隐私，不放服务端 |
| 发布与签名 | 两个 Android 包共用自管 release keystore（`~/.hanphone-keys/hanphone-release.jks`，CI Secret `ANDROID_RELEASE_KEYSTORE_B64`）；缺 key 构建直接失败，**绝不用 debug key 签正式包**；资产统一命名 `hanphone-blog_<版本>_<os>-<arch>[-<form>].<ext>` 并附 `manifest.json` + `SHA256SUMS-<版本>.txt` | debug key 口令公开可签发「官方更新」；统一命名后客户端可推导地址并校验 SHA-256，不依赖 Release 列表顺序 |
| Release 渠道 | 原生 `v*` 为 Latest；Flutter `app-v*` **不设 Latest、不标 pre-release**；tag 触发 CI 建 draft，校验资产后转正；Flutter `AppConfig.version` 与 pubspec 同步由测试拦截 | 原生更新检查读 `/releases/latest`，Flutter 抢 Latest 会让原生解析成 0.x 判定无更新；客户端会跳过 prerelease |
| 应用内更新（Android） | 下载在 Kotlin 前台服务（`dataSync`）执行，切后台/锁屏/划任务继续；失败提示区分网络/HTTP/校验和各阶段；要求 `REQUEST_INSTALL_PACKAGES` + 通知权限 | Dart/dio 随 Flutter 引擎销毁会断；错误文案必须与实际原因一致；校验和缺失或摘要不符直接拒绝安装 |
| Flutter 动效与图片基线（2026-12-25） | 页面转场 200ms 淡入 / 150ms 淡出；Tab 默认 fade 交叉淡化（旧设置一次性迁移）；筛选面板 200/150ms 展开；骨架共享 1200ms 呼吸；网络图统一 `CachedNetworkImage` 按显示宽度×DPR 解码、180ms 淡入；主题切换 120ms | 对齐原生 NavHost 200/150ms 与 M3 动效；消除 Flutter 默认 450ms FadeForwards、每图转圈、全尺寸解码造成的卡顿观感 |
| 外部 Agent 接口 | 独立 `mcp-server` 无状态 Streamable HTTP，`/mcp` 对外 Bearer MCP API Key（后台生成、存哈希、可轮转），对内 `X-Internal-Key` 调 Spring Boot `/internal/mcp/**` | 与博客登录态隔离、可独立扩容；写操作经内部接口统一鉴权与审计 |
| 代码评测 | `judge-server` + go-judge 沙箱，首期只支持 Python 3.9（与 docs.hanphone.cn 题解兼容下限一致） | 浏览器 Pyodide 版本不代表服务端；不同语言后续通过配置扩展，不改 API 结构 |
