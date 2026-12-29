### 变更

- 博客 API 迁移到独立域名 `api.hanphone.cn`，旧 `hanphone.cn/api` 保留兼容转发。
- 统一域名配置来源 `config/domains.json`，移除客户端中分散写死的域名。

### 平台支持

- Android：armv8 / armv7 / amd64（正式签名，附 `SHA256SUMS-1.4.2.txt` 校验和）。
- Linux：amd64 / arm64 的 deb、rpm、AppImage。
- Windows：amd64 portable zip + setup，arm64 portable zip；MSI 需手动触发。
- macOS / iOS：无 Apple 开发者账号，暂不分发签名安装包；签名变更时需卸载重装。
