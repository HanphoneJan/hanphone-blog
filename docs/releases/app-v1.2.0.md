### 重要：需要卸载旧版后重新安装

从 1.2.0 起改用正式发布签名（不再复用调试证书）。已经安装 1.1.x 的设备无法覆盖升级，请先卸载旧版再安装本版本。安装时若提示「签名冲突 / 应用未安装」，就是这个原因。

### 新增

- 强制更新：低于站点下发的「最低可用版本」时，更新弹窗不可关闭（策略文件 `https://hanphone.cn/update-policy.json`）。
- 下载安装包后校验 SHA-256：与 Release 里的 `SHA256SUMS-<版本>.txt` 比对，不一致删除并拒绝安装；取不到校验和同样拒绝。

### 变更

- 安装包改为正式签名证书（RSA 4096 / 30 年）。
- 登录/注册/改密改为「明文 + md5 标记」，服务端 Argon2id 存储，老账号首次登录自动升级。

### 平台支持

- Android：armv8 / armv7 / amd64 三个 APK。
- Linux：amd64 / arm64 各 deb、rpm、AppImage。
- Windows：amd64 portable zip + setup，arm64 portable zip。
