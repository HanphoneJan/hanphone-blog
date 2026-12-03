# 发布说明

每次 Flutter 发版前，在这里提交 `app-v<版本>.md`（例如 `app-v1.1.4.md`）。

- 文件名必须与 tag 完全一致；`flutter.yml` 的 `release` job 找不到文件会直接失败。
- 这里只写 changelog（新增 / 变更 / 修复 / 平台支持）。`manifest` job 会把它包进 `<!-- hanphone:changelog:begin/end -->`，再自动生成「按系统下载」表格与校验信息，拼成 FlClash 风格的 Release 页面。
- App 的更新弹窗只展示标记之间的 changelog（`releaseChangelog`），不会把下载表塞进对话框。
- 发布流程见 [flutter/README.md](../../flutter/README.md)「发布」一节。
