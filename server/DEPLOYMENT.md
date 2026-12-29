# 后端部署指南

本文档介绍 Hanphone's Blog 后端的两种生产部署方式：

| 方式 | 适用场景 | 说明 |
| ---- | -------- | ---- |
| [方式一：Systemd 原生部署](#方式一systemd-原生部署当前使用) | 已有主机 + JDK，轻量 | **当前生产使用**，直接托管 jar |
| [方式二：Docker Compose](#方式二docker-compose-部署) | 需要一键拉起依赖 | 连同 PostgreSQL / Redis 一起容器化 |

---

## 通用前置

- JDK 17+（方式一）、Docker + Docker Compose（方式二）
- PostgreSQL 12+、Redis 5.0+
- 环境变量文件 `.env`（由 `env.example` 复制，完整字段见 [环境变量](#环境变量)）

## 构建产物

两种方式共用同一个 Spring Boot 可执行 fat jar：

```bash
cd server
mvn clean package
# 产物：target/blog-3.0.jar
```

---

## 方式一：Systemd 原生部署（当前使用）

### 1. 准备目录

```bash
mkdir -p /home/hanphone/server_blog/logs
# 将构建产物放到该目录
# /home/hanphone/server_blog/blog-3.0.jar
```

### 2. 配置环境变量

```bash
cp env.example .env
vim /home/hanphone/server_blog/.env
```

Systemd 原生支持加载 `.env` 文件，无需 `export` 前缀（与 [环境变量](#环境变量) 格式一致）。

### 3. 创建服务文件

```bash
sudo vim /etc/systemd/system/blog.service
```

```ini
[Unit]
Description=Blog Spring Boot Application
After=network.target

[Service]
Type=simple
WorkingDirectory=/home/hanphone/server_blog
# 关键点：直接指定 .env 文件，Systemd 会自动解析并注入为环境变量
EnvironmentFile=/home/hanphone/server_blog/.env
ExecStart=/usr/bin/java -Xmx1024M -Xms256M -XX:+UseG1GC -jar /home/hanphone/server_blog/blog-3.0.jar
Restart=on-failure
RestartSec=10
StandardOutput=append:/home/hanphone/server_blog/logs/out.log
StandardError=append:/home/hanphone/server_blog/logs/error.log

[Install]
WantedBy=multi-user.target
```

### 4. 启动并设置开机自启

```bash
sudo systemctl daemon-reload
sudo systemctl start blog
sudo systemctl enable blog
```

### 5. 升级（重新部署）

> ⚠️ **不要用 `scp` 原地覆盖正在运行的 jar**：`scp` 是「截断 + 写入」，运行中的 JVM 之后再去加载尚未加载的类时会报 `NoClassDefFoundError`（曾导致线上 API 卡死）。**先传临时文件，再原子 `mv` 替换**（`mv` 是 rename，运行中的进程仍持有旧 inode）。

```bash
# 1) 上传到临时文件
scp target/blog-3.0.jar <user>@<server>:/home/hanphone/server_blog/blog-3.0.jar.new

# 2) 原子替换（不影响运行中的进程）
ssh <user>@<server> 'mv -f /home/hanphone/server_blog/blog-3.0.jar.new /home/hanphone/server_blog/blog-3.0.jar'

# 3) 重启服务
ssh <user>@<server> 'sudo systemctl restart blog'
```

回滚：升级前先备份 `cp -a blog-3.0.jar blog-3.0.jar.bak`，出问题用备份覆盖 + 重启即可。

### 6. 查看日志

```bash
sudo journalctl -u blog -f                      # 实时查看系统日志
tail -f /home/hanphone/server_blog/logs/out.log # 或看输出文件
```

---

### 7. 访客 IP 定位库自动更新

后端使用 **DB-IP City Lite** 离线库把访客 IP 解析成国家/省份。该库每月更新一次，可用 `scripts/update-dbip.sh` 配 cron 自动拉取覆盖并重启服务。

**默认无需配置 `.env`**：后端未设置 `GEO_DB_PATH` 时，会自动加载**当前工作目录**（即 systemd `WorkingDirectory`，如 `/home/hanphone/server_blog`）下的 `dbip-city-lite.mmdb`。而 `update-dbip.sh` 不传 `-p` 时也默认下载到脚本所在目录——因此只需把脚本放在后端服务目录并运行一次，即完成配置。

```bash
# 1. 把脚本放到后端服务目录（即 systemd WorkingDirectory，如 /home/hanphone/server_blog）
sudo cp scripts/update-dbip.sh /home/hanphone/server_blog/update-dbip.sh
sudo chmod +x /home/hanphone/server_blog/update-dbip.sh

# 2. 立即手动执行一次验证（-s 为 systemd 服务名；mmdb 会下载到脚本同目录）
sudo /home/hanphone/server_blog/update-dbip.sh -s blog

# 3. 加入 crontab：每月 1 号凌晨 3 点自动更新
sudo crontab -e
# 添加一行（换成你的实际路径）：
# 0 3 1 * *  /home/hanphone/server_blog/update-dbip.sh -s blog >> /var/log/update-dbip.log 2>&1
```

脚本会：下载 db-ip 官方当月 mmdb → 校验为有效 MaxMind DB 格式 → 覆盖目标文件（保留 `.bak` 备份）→ 重启 `-s` 指定的服务。不传 `-p` 时，mmdb 默认下载到脚本所在目录（`dbip-city-lite.mmdb`）。若需自定义路径，可设 `GEO_DB_PATH` 并配 `-p` 指向同一文件。

> 参数说明见脚本头部注释（`-p` 可选默认脚本目录，`-s` 可选，`-n` 预演不落库）。所有路径/服务名由调用方传入，脚本本身不包含任何部署信息。
>
> 排查：若执行报 `sudo: update-dbip.sh: command not found`，是脚本不在 PATH 且未加执行权限。用绝对路径执行 `sudo /home/hanphone/server_blog/update-dbip.sh -s blog`，并先 `chmod +x`。

### 8. 服务器侧代理（供 LMArena 等被墙信源采集）

生产服务器在国内，`datasets-server.huggingface.co` / `lmarena.ai` 直连不可达。方案：在服务器本机跑一个轻量代理客户端（mihomo / clash-meta），采集器通过 `HOT_PROXY` 走它；**只有 LMArena 走代理，其它信源直连**。

```bash
# 1) 下载 mihomo（GitHub 直连被墙，用镜像）
mkdir -p ~/mihomo && cd ~/mihomo
curl -sL -o mihomo.gz "https://gh-proxy.com/https://github.com/MetaCubeX/mihomo/releases/download/v1.19.32/mihomo-linux-amd64-compatible-v1.19.32.gz"
gunzip -f mihomo.gz && chmod +x mihomo

# 2) 用机场/订阅节点生成最小 config.yaml：
#    mixed-port: 7890, allow-lan: false, bind-address: 127.0.0.1, rules: ['MATCH,自动选择']
#    （仅本机可用；节点信息只放服务器，不要入库）

# 3) 后台运行 + 保活（无 sudo，用 crontab）
cat > ~/mihomo/start.sh <<'EOF'
#!/bin/bash
cd /home/hanphone/mihomo || exit 0
if ! pgrep -f "mihomo -d" >/dev/null 2>&1; then
  nohup ./mihomo -d /home/hanphone/mihomo -f /home/hanphone/mihomo/config.yaml >> /home/hanphone/mihomo/mihomo.log 2>&1 &
fi
EOF
chmod +x ~/mihomo/start.sh
crontab -l 2>/dev/null | { cat; echo "@reboot /home/hanphone/mihomo/start.sh"; echo "*/5 * * * * /home/hanphone/mihomo/start.sh >/dev/null 2>&1"; } | crontab -

# 4) 后端 .env 打开（改完重启 blog）
# HOT_LMARENA_ENABLED=true
# HOT_PROXY=http://127.0.0.1:7890
```

- 验证：`curl -x http://127.0.0.1:7890 "https://datasets-server.huggingface.co/splits?dataset=lmarena-ai%2Fleaderboard-dataset"` 应 200。
- 代理挂了只会导致 **LMArena 采集失败**，其它信源不受影响。
- 注意：`HOT_PROXY` 目前只被 LMArena 采集器使用（`HttpJsonSupport.getJsonViaProxy`）。

---

## 方式二：Docker Compose 部署

Docker 方式会把 PostgreSQL、Redis、后端一起容器化，适合需要一键拉起完整依赖的场景。

### 1. 配置环境变量

```bash
cp env.example .env
# 编辑 .env（PG_PASSWORD / REDIS_PASSWORD / TOKEN_SECRET 等）
```

### 2. 启动

```bash
# 构建镜像并后台启动（PostgreSQL + Redis + 后端）
docker compose up -d

# 查看状态与日志
docker compose ps
docker compose logs -f blog
```

### 3. 升级（重新部署）

```bash
# 拉取代码后重建镜像并重启
docker compose up -d --build
```

### 4. 常用运维命令

```bash
docker compose restart blog          # 仅重启后端
docker compose down                  # 停止（保留数据卷）
docker compose exec blog bash        # 进入容器
docker stats                         # 查看资源占用
```

更完整的 Docker 说明（生产配置、备份恢复、监控）见 [DOCKER_DEPLOYMENT.md](./DOCKER_DEPLOYMENT.md)。

---

## 环境变量

`.env` 由 `env.example` 复制而来，关键字段：

| 变量                  | 说明                  | 必需 |
| --------------------- | --------------------- | ---- |
| `SPRING_PROFILES_ACTIVE` | 运行环境（prod/dev） | ✓   |
| `TOKEN_SECRET`        | JWT 签名密钥（**≥ 32 字符**，否则拒绝启动；四处共用，见「安全基线」） | ✓   |
| `PG_HOST` / `PG_USERNAME` / `PG_PASSWORD` | 数据库连接 | ✓   |
| `REDIS_HOST` / `REDIS_PORT` / `REDIS_PASSWORD` | Redis 连接 | ✓   |
| `EMAIL_USERNAME` / `EMAIL_PASSWORD` / `EMAIL_HOST` | 邮件服务 | ✓   |
| `SERVER_PORT`         | 应用端口（默认 8090） |    |
| `CORS_ALLOWED_ORIGINS`| CORS 白名单（逗号分隔）|    |
| `INTERNAL_API_KEY`    | 内部服务通信密钥      |    |
| `GITHUB_*` / `GOOGLE_*` | OAuth 登录配置      |    |
| `APP_OAUTH_REDIRECT`  | 客户端第三方登录的深链（默认 `hanphone://oauth/callback`，与 App Manifest 对应） |    |
| `APP_OAUTH_RETURN_URL`| 客户端登录的 https 中转页（留空取 `FRONTEND_URL/api/oauth/app/return`；国内浏览器会拦 302→scheme） |    |

> 后端启动时也会从 `WorkingDirectory/.env` 兜底加载（见 `BlogApplication.loadDotEnv()`）；方式一通过 systemd `EnvironmentFile` 注入，两种途径最终效果一致。

---

## 安全基线（2026-12 渗透测试后）

这一节是**必做项**，不是可选项。2026-12 的评估里最严重的一条就是「生产环境的 JWT 密钥是 8 位弱口令，可以离线伪造管理员令牌」。

### 1. 共享 JWT 密钥（四处同源，必须同窗口轮换）

同一枚密钥被四个服务共用，任何一个漏改都会造成「改了却没人能登录」或者「改了但漏洞还在」：

| 服务 | 文件 | 变量 |
| --- | --- | --- |
| 后端 | `server/.env` | `TOKEN_SECRET` |
| 文件服务 | `admin-file/.env`（`server_file/.env`） | `SECRET_KEY` |
| 聊天服务 | `chat-server/.env` | `JWT_SECRET` |
| 照片墙 | `photo-wall-server/.env` | `SECRET_KEY`（以及 `SESSION_SECRET`） |

- 生成：`openssl rand -base64 48`（≥ 32 字符；后端启动时会校验长度，过短直接拒绝启动）。
- 轮换：仓库根目录 `scripts/rotate-jwt.sh`（先 `--dry-run` 看清单）。脚本会把 `.env` 权限降到 `600`。
- **轮换后必须吊销全部 refresh 会话**，顺序不能反：

  ```sql
  UPDATE t_user_session
     SET revoked_at = now(), revoked_reason = 'SEC_KEY_ROTATION'
   WHERE revoked_at IS NULL;
  ```

  原因：`refresh` 是随机串的哈希，与 JWT 密钥无关。只换密钥的话，攻击者事先用伪造令牌走 `/auth/adopt` 换到的 90 天会话依然有效。吊销 = 全站用户重新登录一次，这是硬轮换的代价。

### 2. 反向代理后的真实 IP

`PublicWriteRateLimitFilter`、登录节流、匿名上传限流全部以「客户端 IP」为键，IP 取错等于限流不存在。

```nginx
# 站点最外层是 Cloudflare 时（先装 ngx_http_realip_module，各发行版默认自带）
set_real_ip_from 173.245.48.0/20;   # 以及 Cloudflare 其它回源段
set_real_ip_from 103.21.244.0/22;
# ...
real_ip_header CF-Connecting-IP;

# 转发给上游：覆盖，不要追加
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $remote_addr;
```

完整回源段列表见仓库 `server/nginx/00-cloudflare-realip.conf`（2026-12 已安装到生产 `/etc/nginx/conf.d/`，改完 `nginx -t` 再 reload）。

`$proxy_add_x_forwarded_for` 会把客户端自己写的 XFF 一起带下去；`admin-file` 的 `app.set("trust proxy", 1)` 只信任最近一跳，于是 `req.ip` 变成边缘节点 IP —— 表现就是「每 IP 的 10 次/小时上传额度变成全站共享」。

### 3. 安全响应头

主站 `hanphone.cn`、文件域 `file.hanphone.cn`、子应用 `/atlas/`、`/chat/` 统一：

```nginx
add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
add_header X-Content-Type-Options nosniff always;
add_header X-Frame-Options SAMEORIGIN always;      # 文件域用 DENY
add_header Referrer-Policy no-referrer-when-downgrade always;
```

### 4. 生产环境不暴露接口清单

`application-prod.properties` 已关闭 springdoc（`/v3/api-docs`、`/swagger-ui` 在 prod 下 404），Actuator 只留 `health` 且不回显细节。需要临时排障时用 `SPRING_PROFILES_ACTIVE=dev` 起本地实例，不要在生产打开。

### 5. 内置限流与节流

| 位置 | 额度 | 说明 |
| --- | --- | --- |
| `PublicWriteRateLimitFilter` | 公开 POST/DELETE 默认 120/分钟/IP/接口 | 管理端与 `/internal/**` 不按 IP 掐流量 |
| 同上 | `/login` 10/分钟/IP | 用户名维度另加 10 次失败/15 分钟锁定（`LoginThrottleService`） |
| 同上 | `/user/sendCaptcha` 5/分钟/IP | 服务层另有同邮箱 60 秒间隔 + 全站每日 300 封上限（`captcha.daily-limit`） |
| 同上 | `/search/keyword` 15/分钟/IP | 搜索词长度上限 64、控制字符直接丢弃 |
| `judge-server` | 提交/运行另有队列与每分钟/每日配额 | 见 `judge-server/README.md` |

### 6. 口令哈希迁移（Argon2id，2026-12 起）

- 新口令用 Argon2id 存在 `t_user.password`，同时写 `t_user.password_legacy`（bcrypt(md5)）供老客户端登录。列由 `ddl-auto=update` 自动创建。
- 登录拿到明文且命中老哈希时会就地升级；老客户端继续发 md5 也能通过。
- 收口时（1–2 个版本后）：删 `password_legacy`、删 md5 分支、拒绝 32 位 hex 形态的 `password`。
- 复杂度校验只对明文生效 —— 之前它校验的是 md5，规则等于不存在。

### 7. 回归测试

```bash
cd server && mvn test                 # 含令牌校验、adopt、限流、评论邮箱等安全用例
cd photo-wall-server && pnpm test     # 管理员路由大小写绕过 / 匿名写入
cd judge-server && npx tsc --noEmit
```

---

## 数据库 Schema

后端使用 `spring.jpa.hibernate.ddl-auto=update`：启动时自动创建缺失的表、字段与 `@Table(indexes=...)` 声明的索引，**无需手工执行迁移**。

- 首次部署可用 `init.sql` 初始化基础结构与数据。
- 索引若需提前单独上线，可直接执行 `init.sql` 中对应的 `CREATE INDEX` 语句（带 `IF NOT EXISTS`）。

---

## 升级与回滚

| 方式 | 升级 | 回滚 |
| ---- | ---- | ---- |
| Systemd | 覆盖 jar → `systemctl restart blog` | 换回旧 jar → `systemctl restart blog` |
| Docker | `docker compose up -d --build` | `git revert <commit>` → 重建 |

回滚前建议先备份数据库：

```bash
pg_dump -U <user> blog > backup_$(date +%Y%m%d_%H%M%S).sql
```

---

## 注意事项

1. **单实例运行**：站点统计（Caffeine 进程内缓存）与访问量计数（进程内 `AtomicLong`）依赖单实例。若横向扩容为多实例，需改用 Redis 统一计数/缓存。
2. **反向代理需设置 `X-Real-IP`**：公共写接口限流依赖 nginx 的 `proxy_set_header X-Real-IP $remote_addr`，否则退化为按 `remoteAddr` 限流。
3. **健康检查**：`GET /actuator/health`，可用于探活。
4. **端口**：默认 `8090`，通过 `SERVER_PORT` 覆盖。
