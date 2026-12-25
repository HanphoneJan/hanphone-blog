### 修复

- 修复管理员账号消息页中「公共聊天室」固定在顶部（不随列表滚动）的问题：
  - 公共聊天室仍是统一会话列表的第一项，但与私信/用户会话处于同一个可滚动列表中，向下滑动时随列表一起滚出；
  - 管理员分支由「公共聊天室 + 独立滚动区」改为单个 `ListView`；
  - 加载骨架改为可嵌入列表的行布局，空态也放入列表内部。

### 变更

- 调试构建改用独立 `.debug` 包名（`cn.hanphone.blog.app.debug`，应用名「云林有风 Debug」，debug key 签名），可与正式包同机并存，不需要卸载正式包。
- 文档同步「公共聊天室位于列表第一项、随列表滚动，不固定在顶部」的表述，并记录调试包与正式包的隔离规则。

### 平台支持

- Android：armv8 / armv7 / amd64（正式签名，附 `SHA256SUMS-1.3.1.txt` 校验和）。
- Linux：amd64 / arm64 的 deb、rpm、AppImage。
- Windows：amd64 portable zip + setup，arm64 portable zip；MSI 需手动触发。
- macOS / iOS：无 Apple 开发者账号，暂不分发签名安装包。
