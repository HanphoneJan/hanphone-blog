import 'dart:async';

import 'package:flutter/services.dart';

/// 下载状态（来自 Kotlin 的 `hanphone/updater/progress` 事件流）。
enum ApkDownloadPhase { idle, downloading, ready, failed }

class ApkDownloadSnapshot {
  const ApkDownloadSnapshot({
    this.phase = ApkDownloadPhase.idle,
    this.percent = 0,
    this.received = 0,
    this.total = 0,
    this.version = '',
    this.path,
    this.message,
  });

  final ApkDownloadPhase phase;
  final int percent;
  final int received;
  final int total;
  final String version;
  final String? path;
  final String? message;

  double get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : 0;

  factory ApkDownloadSnapshot.fromMap(Map<Object?, Object?> map) {
    ApkDownloadPhase phase = switch (map['phase']) {
      'downloading' => ApkDownloadPhase.downloading,
      'ready' => ApkDownloadPhase.ready,
      'failed' => ApkDownloadPhase.failed,
      _ => ApkDownloadPhase.idle,
    };
    return ApkDownloadSnapshot(
      phase: phase,
      percent: (map['percent'] as num?)?.toInt() ?? 0,
      received: (map['received'] as num?)?.toLong() ?? 0,
      total: (map['total'] as num?)?.toLong() ?? 0,
      version: (map['version'] as String?) ?? '',
      path: map['path'] as String?,
      message: map['message'] as String?,
    );
  }
}

extension on num {
  int toLong() => toInt();
}

/// 应用内安装 APK 的平台通道（对齐原生 `/data/update/AppUpdateManager`）。
///
/// **下载本身在 Kotlin 的前台服务里**：用户划掉任务时 Flutter 引擎会被销毁，
/// 但服务会继续下载并把「点此安装」留在通知栏。Dart 只负责发起、监听、以及
/// 在 App 内需要时随时调起安装器。
class ApkInstaller {
  ApkInstaller({
    MethodChannel? channel,
    EventChannel? progressChannel,
  }) : _channel = channel ?? const MethodChannel('hanphone/updater'),
       _progressChannel =
           progressChannel ?? const EventChannel('hanphone/updater/progress');

  final MethodChannel _channel;
  final EventChannel _progressChannel;

  /// 下载状态流：服务在跑就有事件，即使 App 已经退到后台
  Stream<ApkDownloadSnapshot> watchProgress() {
    return _progressChannel
        .receiveBroadcastStream()
        .map((event) => ApkDownloadSnapshot.fromMap(event as Map<Object?, Object?>));
  }

  /// Android 13+ 要通知权限，否则后台下载看不到进度
  Future<void> ensureNotifications() async {
    await _channel.invokeMethod<void>('ensureNotifications');
  }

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

  /// 起前台服务下载（切后台、锁屏、划掉任务都会继续）
  ///
  /// [sha256] 是 Release 里 `SHA256SUMS-<版本>.txt` 给出的摘要；Kotlin 下载完必须核对，
  /// 不一致就删包并置失败状态（不给用户一个可能被替换过的安装包）。
  Future<void> startDownload({
    required String url,
    required String version,
    required String name,
    required String sha256,
  }) async {
    await _channel.invokeMethod<bool>('startDownload', <String, Object?>{
      'url': url,
      'version': version,
      'name': name,
      'sha256': sha256,
    });
  }

  Future<void> cancelDownload() async {
    await _channel.invokeMethod<bool>('cancelDownload');
  }
}
