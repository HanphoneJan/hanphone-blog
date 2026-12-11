import 'package:flutter/services.dart';

/// 应用内安装 APK 的平台通道（对齐原生 `/data/update/AppUpdateManager`）。
///
/// Dart 侧只负责下载，**拉起系统安装器**与「安装未知应用」授权必须走 Android：
/// - `canInstall`：是否已允许本应用安装 APK（Android 8+ 需要用户授权一次）
/// - `openInstallSettings`：跳系统「安装未知应用」授权页
/// - `install`：用 FileProvider 把缓存里的 APK 交给系统安装器
///
/// 非 Android 平台调用会抛 [MissingPluginException]，调用方先用
/// [HostPlatform.android] 判断。
class ApkInstaller {
  ApkInstaller({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('hanphone/updater');

  final MethodChannel _channel;

  Future<bool> canInstall() async {
    final allowed = await _channel.invokeMethod<bool>('canInstall');
    return allowed ?? false;
  }

  Future<void> openInstallSettings() async {
    await _channel.invokeMethod<void>('openInstallSettings');
  }

  Future<void> install(String path) async {
    await _channel.invokeMethod<bool>('install', <String, Object?>{'path': path});
  }
}
