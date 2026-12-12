### 新增

- 更新下载弹窗新增「后台下载」：点它关掉弹窗、下载继续，App 可以照常用。进度显示在通知栏，通知里可取消；下载完成后点通知即可安装。
- 切到其他 App、锁屏、甚至从最近任务划掉，下载都不会中断（下载跑在前台服务里）。

### 修复

- 下载完成后不再无条件弹系统安装器打断当前操作：只有下载弹窗还开着时才自动安装，转后台后改为通知提示。
- 补上 Android 清单里缺失的 `REQUEST_INSTALL_PACKAGES`：此前应用内安装会直接失败（`SecurityException`）。
- 下载前申请通知权限（Android 13+），否则后台下载的进度与「点此安装」通知会被系统静默丢弃。

### 变更

- 设置页「检查更新」一行改为状态行：下载中显示百分比、下载完成显示「点按安装」、失败显示「点按重试」。

### 平台支持

- Android：三架构 APK（armv8 / armv7 / amd64）。
- Linux：amd64 / arm64 各 deb、rpm、AppImage。
- Windows：amd64 portable zip + setup，arm64 portable zip。
