# coturn 部署说明（1:1 语音/视频通话）

1. DNS：为 `turn.hanphone.cn` 添加 **A 记录并关闭 Cloudflare 代理**（DNS only）。TURN 使用 UDP/TCP 端口，不能经 Cloudflare 代理，也不走 Nginx。
2. 安装：`apt install coturn`（或等价包），把 `turnserver.conf.example` 复制到 `/etc/coturn/turnserver.conf`，修改 `external-ip`、证书路径与 `static-auth-secret`。
3. 证书：用 Let's Encrypt 签发 `turn.hanphone.cn` 证书（certbot），续期后执行 `systemctl reload coturn`（或 restart）。
4. 防火墙/安全组放行：
   - `3478/udp`、`3478/tcp`
   - `5349/tcp`
   - `49160-49300/udp`（与配置里的 min-port/max-port 保持一致）
5. systemd：`systemctl enable --now coturn`，确认 `/etc/default/coturn` 中 `TURNSERVER_ENABLED=1`。
6. chat-server 的 `.env` 配置同一个密钥与域名：
   ```dotenv
   TURN_HOST=turn.hanphone.cn
   TURN_PORT=3478
   TURN_TLS_PORT=5349
   TURN_TLS_ENABLED=true
   TURN_AUTH_SECRET=<与 static-auth-secret 相同>
   TURN_TTL_SECONDS=3600
   ```
   若暂时没有 TURN 域名/可信证书，可把 `TURN_HOST` 设为服务器公网 IP、`TURN_TLS_ENABLED=false`，只使用 3478 UDP/TCP。
   重启 `hanphone-chat-server` 后，`GET /chat-api/api/rtc/ice` 才返回带临时凭证的 TURN 地址。
7. 验证：
   - `curl -H "Authorization: Bearer <access>" https://hanphone.cn/chat-api/api/rtc/ice` 应返回 `turn:` / `turns:` 与临时 `username/credential`。
   - 两台不同网络的设备通话，在浏览器 `chrome://webrtc-internals` 或客户端日志中确认出现 relay candidate（host/srflx 失败时自动落到 relay）。
   - 禁止把 `TURN_AUTH_SECRET` 写进前端；客户端每次呼叫前向 chat-server 取短时效凭证。
