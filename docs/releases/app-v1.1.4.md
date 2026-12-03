## Flutter 1.1.4

- 版本：`pubspec.yaml` 1.1.4+15，运行期 `AppConfig.version` 1.1.4；Release 不设为 Latest
- 「我的」新增「技术文档」入口：打开 `docs.hanphone.cn`（系统浏览器，支持站点自带的 PWA 离线包）
- 管理中心改为独立的「管理」分组，与原生 Android 逐行对齐；图标统一为实心
- 设置页精简：「外观 / 语言 / 数据管理 / 登录设备」去掉副标题，只保留「检查更新」的版本号；移除「关于」区的客户端说明
- 「关于本站」改为「关于我」（仍然打开 `hanphone.cn/about/`）
- 产物：Android 三架构 APK（armv8 / armv7 / amd64）、Linux amd64/arm64 deb/rpm/AppImage、Windows amd64 portable zip + setup、Windows arm64 portable zip
- 每个 Release 附 `manifest.json` 与 `SHA256SUMS-1.1.4.txt`，客户端按规范资产名取包
