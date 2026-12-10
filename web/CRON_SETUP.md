# 网易云 Cookie 定时刷新 Cron 配置教程

本文档说明如何在 Ubuntu 服务器上配置 cron 定时任务，自动刷新网易云音乐 Cookie。

## 背景

music 页面使用的网易云 Cookie 会过期，需要定期调用刷新接口保持有效。系统提供了一个内部 HTTP 端点供外部定时任务触发：

```
GET /next-api/cron/refresh-netease-cookie/
```

- 刷新策略：距离上次刷新 12~24 小时（随机阈值）才真正执行，避免固定频率触发风控；超过 24 小时必定刷新
- 触发记录写入 `web/data/netease-cookie-refresh.log`（最多保留 1000 行）
- 刷新失败时自动向管理员发送告警邮件
- 刷新结果可在 admin/personal 页面查看（"距离上次刷新" 与 "自动刷新记录"）

## 重要前提：URL 必须带尾斜杠

本项目 `next.config.ts` 开启了 `trailingSlash: true`，对**所有路由（含 API 路由）**生效：

- 请求 `/next-api/cron/refresh-netease-cookie`（**无**尾斜杠）会收到 **308 重定向**
- 未跟随重定向的客户端（如不加 `-L` 的 curl）会**静默失败**：curl 退出码为 0，但刷新处理器从未执行
- 这是最容易踩的坑，务必使用带尾斜杠的 URL，并建议加 `-L`

验证是否存在重定向：

```bash
curl -v http://127.0.0.1:3000/next-api/cron/refresh-netease-cookie
# 若返回 HTTP/1.1 308 Permanent Redirect，说明该 URL 不可用
```

## 配置步骤

### 1. 确认环境变量

确保 Next.js 应用的 `.env` 中已配置：

```bash
INTERNAL_API_KEY=你的内部密钥
NETEASE_COOKIE_KEY=你的cookie加密密钥
```

### 2. 编辑 crontab

```bash
crontab -e
```

如果定时任务属于 root 用户（视部署方式而定）：

```bash
sudo crontab -e
```

### 3. 添加定时任务

推荐每 12 小时触发一次（实际刷新由 12~24 小时随机阈值控制）：

```cron
0 */12 * * * cd <你的项目部署目录> && curl -sSL -H "x-internal-key: 你的INTERNAL_API_KEY" http://127.0.0.1:3000/next-api/cron/refresh-netease-cookie/ >> data/netease-cookie-refresh.log 2>&1
```

> 将 `<你的项目部署目录>` 替换为你实际的部署路径（例如 `web/` 所在目录）。
> 日志会写到项目 `data/` 目录下并自动创建。cron 任务默认工作目录是 crontab 属主的家目录，因此**必须**用 `cd` 显式切到项目目录后再用相对路径；直接 `>> /var/log/...` 会因 `/var/log` 仅 root 可写而报 Permission denied。

参数说明：

| 参数 | 作用 |
| ---- | ---- |
| `-s` | 静默模式 |
| `-S` | 出错时仍显示错误信息 |
| `-L` | 跟随重定向（双保险） |
| `>> ... 2>&1` | 记录每次返回的 JSON，便于排查 |

> 也可以把密钥放入环境文件避免明文出现在 crontab：
>
> ```cron
> 0 */12 * * * cd <你的项目部署目录> && . ./.env && curl -sSL -H "x-internal-key: $INTERNAL_API_KEY" http://127.0.0.1:3000/next-api/cron/refresh-netease-cookie/ >> data/netease-cookie-refresh.log 2>&1
> ```

保存退出（nano：`Ctrl+O` → 回车 → `Ctrl+X`；vim：`:wq`）。

### 4. 立即手动验证

```bash
curl -sSL -H "x-internal-key: 你的INTERNAL_API_KEY" \
  http://127.0.0.1:3000/next-api/cron/refresh-netease-cookie/
```

预期返回（三选一）：

```json
{"success":true,"refreshed":true,"skipped":false}
{"success":true,"refreshed":false,"skipped":false}   // cookie 无字段变化，属正常
{"success":true,"refreshed":false,"skipped":true,"reason":"Cookie 尚未到期，无需刷新"}
```

## 验证配置生效

```bash
# 确认 crontab 内容
crontab -l

# 查看 cron 执行记录（Ubuntu）
grep CRON /var/log/syslog | tail

# 查看每次触发的返回结果
tail <你的项目部署目录>/data/netease-cookie-refresh.log

# 查看刷新日志与数据文件时间戳
ls -l <你的项目部署目录>/data/
tail -3 <你的项目部署目录>/data/netease-cookie-refresh.log

# 查看应用日志中的调度器输出
pm2 logs blog_nextjs --lines 50
```

最后访问 admin/personal 页面，确认"距离上次刷新"小时数与"自动刷新记录"时间正常更新。

## 常见问题

| 现象 | 原因 | 解决 |
| ---- | ---- | ---- |
| admin 页面"距离上次刷新"一直增大 | cron 请求被 308 重定向吞掉 | URL 加尾斜杠、`curl` 加 `-L` |
| 返回 `{"success":false,"error":"未授权"}` | `x-internal-key` 与 `INTERNAL_API_KEY` 不一致 | 检查密钥配置 |
| 返回 `{"success":false,"error":"服务未配置 INTERNAL_API_KEY"}` | 应用 `.env` 缺少该变量 | 配置后重启应用（`pm2 restart blog_nextjs`） |
| 返回 301 跳转到其它域名 | cron 使用了 www 域名或 http 协议 | 改用 `http://127.0.0.1:3000` 直连 |
| 刷新失败并收到告警邮件 | Cookie 已失效（如二维码登录的 Cookie） | 在 admin/personal 页面手动重新配置 Cookie |

## 相关代码

| 文件 | 说明 |
| ---- | ---- |
| `web/src/app/next-api/cron/refresh-netease-cookie/route.ts` | cron 触发端点 |
| `web/src/lib/netease-cookie/scheduler.ts` | 刷新检查、日志读写 |
| `web/src/lib/netease-cookie/refresh.ts` | 刷新逻辑、随机阈值判断 |
| `web/src/app/next-api/admin/music/cookie/route.ts` | admin 页面状态/手动刷新接口 |

---

# 音乐归档（定期保存歌单音频）

`web/scripts/music-archive.mjs` 把歌单里的音频存到本机，**只做备份，不参与站点播放链路**：播放页仍然由浏览器直连网易云 CDN，归档目录不在任何 web 根目录下，也不加回退播放。

数据流：

```
本机 BFF (/next-api/music/) 用 Cookie 换直链 → 音频从网易云 CDN 下载到本机 → ffmpeg -c copy 写 ID3
```

脚本不接触 Cookie 与 `NETEASE_COOKIE_KEY`，只调用 `http://127.0.0.1:3000`。生产机的 Next 进程必须在线。

## 目录结构

```
/home/hanphone/music-archive/
├── tool/music-archive.mjs        # 脚本（从仓库 scp 过去）
├── 2093306814/
│   ├── manifest.json             # 状态索引，唯一事实来源
│   ├── [30394891] Seve - Tez Cadey.mp3
│   ├── [30394891] Seve - Tez Cadey.lrc
│   ├── [30394891] Seve - Tez Cadey.zh.lrc
│   └── covers/30394891.jpg
├── logs/2026-12-10.jsonl         # 每次运行的结构化日志
└── cron.log                      # cron 的 stdout/stderr
```

- 文件名 `[歌曲id] 标题 - 歌手.mp3`：id 前缀保证歌单增删/排序不会改动已有文件。
- `manifest.json` 每处理一首就原子写回，中断后下一轮从断点继续。
- **只增不减**：每一轮只处理歌单中尚未归档的曲目，已归档的从不重复下载；歌单移除的曲目不会删除，也不再参与扫描，`manifest.json` 记录与音频原样保留。只有显式传 `--prune` 才会移到 `_removed/`，cron 默认不带该参数。

## 节奏与风控

| 项 | 首次/补全 | 日常增量 |
| --- | --- | --- |
| 单曲间隔 | 8–20 s 随机 | 4–10 s 随机 |
| 子请求间隔 | 0.3–1.2 s 随机（song → 下载 → lrc → pic） | 同左 |
| 长休息 | 每 20–35 首停 60–240 s | 每 25–40 首停 30–120 s |
| 每轮上限 | 250 首 / 150 分钟 | 250 首 / 150 分钟 |

- 全串行、零并发；间隔每首重新随机，不是固定值。
- 891 首的首次补全按 250 首/轮分 4 夜完成，不会一夜跑完。
- 熔断：连续 8 首空 `url`、连续 5 次 BFF 5xx、连续 3 次 403/429 都会中止整轮（退出码 3），且**回滚本轮被标成“不可用”的曲目**，不会把风控误记成版权下架。
- 版权下架/无会员权益：空 `url` 记为 `unavailable`，默认 7 天后再试。
- 启动前检查剩余空间 ≥ 5 GB；磁盘不足直接退出，不发任何请求。

## 部署

```bash
# 1. 建立目录并传脚本
ssh blog 'mkdir -p /home/hanphone/music-archive/tool && chmod 700 /home/hanphone/music-archive'
scp web/scripts/music-archive.mjs blog:/home/hanphone/music-archive/tool/music-archive.mjs

# 2. 先 dry-run（只读歌单，不写盘）
ssh blog '/usr/bin/node /home/hanphone/music-archive/tool/music-archive.mjs --dry-run'

# 3. 小批量验证 ffmpeg 包装脚本与标签
ssh blog '/usr/bin/node /home/hanphone/music-archive/tool/music-archive.mjs \
  --ffmpeg /home/hanphone/ffmpeg/run-ffmpeg --ffprobe /home/hanphone/ffmpeg/run-ffprobe \
  --max-tracks 2 --delay-min 2000 --delay-max 3000'
```

生产机的 ffmpeg/ffprobe 不在 PATH，必须显式传包装脚本 `/home/hanphone/ffmpeg/run-ffmpeg`、`run-ffprobe`（它们负责 `LD_LIBRARY_PATH`）。缺 ffmpeg 时脚本会退化为只保存原始音频，不会失败。

## cron

```bash
# 每天 04:20 一轮；flock 防重入，--max-tracks/--max-minutes 控制单轮体量
20 4 * * * flock -n /tmp/music-archive.lock /usr/bin/node /home/hanphone/music-archive/tool/music-archive.mjs --out /home/hanphone/music-archive --ffmpeg /home/hanphone/ffmpeg/run-ffmpeg --ffprobe /home/hanphone/ffmpeg/run-ffprobe >> /home/hanphone/music-archive/cron.log 2>&1
```

首次全量也可以手动在 tmux/nohup 里跑，参数同上（建议带 `--initial` 强制慢档）。脚本自身也有 `.archive.lock`，与 cron 的 flock 双保险。

## 常用参数

```bash
--dry-run                 只打印计划，不写盘
--max-tracks 250          本轮最多处理多少首（0 为不限）
--max-minutes 150         本轮时长上限，到点优雅退出
--initial / --incremental 强制节奏档位（默认按已归档数量自动判断）
--verify                  只校验已归档文件的 sha256，不下载
--retag                   给 tagged=false 的文件补写 ID3
--prune                   把已移出歌单的曲目移到 _removed/
--retry-unavailable       立即重试 unavailable（忽略 7 天等待）
```

退出码：`0` 正常；`2` 本轮有单曲失败；`3` 中止（风控/依赖不可用）；`4` 已有实例在运行。

## 排错

| 现象 | 原因 | 处理 |
| ---- | ---- | ---- |
| 立即退出码 3，提示“歌单请求失败” | Next 进程没起 / BFF 地址错 | `pm2 list` 看 `client-blog`，本机用默认 `127.0.0.1:3000` |
| 连续 8 首不可用后中止 | Cookie 失效或失去会员权益 | 在 admin/personal 重新配置 Cookie，再跑一次 |
| 全部文件都是裸 mp3、manifest `tagged=false` | ffmpeg 路径不对 | 传 `--ffmpeg /home/hanphone/ffmpeg/run-ffmpeg` |
| 单曲 403 反复重试 | 直链过期 | 脚本会自动重新取地址；持续 403 会按限流熔断 |
| 低码率占比 > 30% 告警 | Cookie 权益不足 | 检查 admin/personal 的网易云账号状态 |

## 相关代码

| 文件 | 说明 |
| ---- | ---- |
| `web/scripts/music-archive.mjs` | 归档脚本（零 npm 依赖，Node 18+） |
| `web/package.json` | `archive:music` 脚本入口 |
