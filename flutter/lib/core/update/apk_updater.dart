import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/log.dart';
import 'apk_installer.dart';
import 'update_service.dart';

/// 应用内更新（Android）。
///
/// **下载在 Kotlin 的前台服务里**（见 `flutter/android/.../UpdateDownloadService.kt`）：
/// 这样切后台、锁屏、甚至划掉任务都能下完 —— Flutter 引擎会随 Activity 销毁，
/// 把下载放在 Dart 里只能做到「进程内后台」。Dart 这里只维护一份镜像状态给 UI。
///
/// 状态机与原生端一致：idle → downloading → ready / failed；
/// `backgrounded` 表示「用户点了后台下载」，此时 App 内不再弹下载弹窗、也不自动拉安装器，
/// 进度与安装入口交给通知栏。
enum ApkUpdatePhase { idle, downloading, ready, failed }

/// 失败发生在哪个阶段：决定弹窗标题（下载 / 校验 / 准备）与提示文案。
enum ApkUpdateFailureKind { checksum, setup, download }

@immutable
class ApkUpdateState {
  const ApkUpdateState({
    this.phase = ApkUpdatePhase.idle,
    this.version = '',
    this.received = 0,
    this.total = 0,
    this.path,
    this.error,
    this.failureKind,
  });

  final ApkUpdatePhase phase;
  final String version;
  final int received;
  final int total;
  final String? path;
  final String? error;
  final ApkUpdateFailureKind? failureKind;

  bool get isDownloading => phase == ApkUpdatePhase.downloading;
  bool get isReady => phase == ApkUpdatePhase.ready;
  double get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : 0;
  int get percent => (progress * 100).round();
  File? get file => path == null ? null : File(path!);
}

class ApkUpdater extends ChangeNotifier {
  ApkUpdater({ApkInstaller? installer})
    : installer = installer ?? ApkInstaller();

  final ApkInstaller installer;

  ApkUpdateState _state = const ApkUpdateState();
  ApkUpdateState get state => _state;

  /// 「后台下载」：隐藏弹窗、不自动安装，进度交给通知栏
  bool _backgrounded = false;
  bool get backgrounded => _backgrounded;

  StreamSubscription<ApkDownloadSnapshot>? _sub;

  /// App 启动时调一次，保证「上次没下完 / 正在后台下」的状态能立刻显示出来
  void ensureListening() {
    if (_sub != null) return;
    _sub = installer.watchProgress().listen(
      _onSnapshot,
      onError: (Object error) {
        AppLog.w('update: progress stream error $error');
      },
    );
  }

  void _onSnapshot(ApkDownloadSnapshot snapshot) {
    final isFailed = snapshot.phase == ApkDownloadPhase.failed;
    final message = snapshot.message;
    final failureKind = !isFailed
        ? null
        : (message != null &&
              (message.contains('校验和') || message.contains('校验失败')))
        ? ApkUpdateFailureKind.checksum
        : ApkUpdateFailureKind.download;
    final next = ApkUpdateState(
      phase: switch (snapshot.phase) {
        ApkDownloadPhase.downloading => ApkUpdatePhase.downloading,
        ApkDownloadPhase.ready => ApkUpdatePhase.ready,
        ApkDownloadPhase.failed => ApkUpdatePhase.failed,
        ApkDownloadPhase.idle => ApkUpdatePhase.idle,
      },
      version: snapshot.version,
      received: snapshot.received,
      total: snapshot.total,
      path: snapshot.path,
      error: message,
      failureKind: failureKind,
    );
    // 后台态只服务于「不弹窗」这一件事，下载结束后自动回落，免得下次检查更新还憋着
    if (next.phase == ApkUpdatePhase.idle ||
        next.phase == ApkUpdatePhase.failed) {
      _backgrounded = false;
    }
    _state = next;
    notifyListeners();
  }

  /// 起前台服务下载。返回值只表示「已发起」，进度走 [state]。
  Future<bool> download(AppRelease release, UpdateTarget target) async {
    final url = release.urlFor(target);
    if (url == null || url.isEmpty) {
      _state = ApkUpdateState(
        phase: ApkUpdatePhase.failed,
        version: release.version,
        // 架构不匹配时 urlFor 返回 null，宁可报错也不装错架构的包
        error: target.arch == null
            ? '无法识别本机架构，找不到可用的安装包'
            : '找不到适用于 ${target.os}-${target.arch} 的安装包',
        failureKind: ApkUpdateFailureKind.setup,
      );
      notifyListeners();
      return false;
    }
    final name = target.canonicalName(release.version);

    // 先取官方校验和：拿不到就拒绝安装（宁可让用户手动去 Release 页面，也不装一个没校验的包）
    final String expected;
    try {
      expected = await fetchReleaseSha256(release, name);
    } catch (error) {
      AppLog.w('update: fetch checksum failed $error');
      final message = error is UpdateException
          ? error.message
          : '获取校验和失败：${describeUpdateError(error)}';
      _state = ApkUpdateState(
        phase: ApkUpdatePhase.failed,
        version: release.version,
        error: message,
        failureKind: ApkUpdateFailureKind.checksum,
      );
      notifyListeners();
      return false;
    }

    _backgrounded = false;
    _state = ApkUpdateState(
      phase: ApkUpdatePhase.downloading,
      version: release.version,
    );
    notifyListeners();
    try {
      await installer.startDownload(
        url: url,
        version: release.version,
        name: name,
        sha256: expected,
      );
      return true;
    } catch (error) {
      AppLog.w('update: start download failed $error');
      _state = ApkUpdateState(
        phase: ApkUpdatePhase.failed,
        version: release.version,
        error: '无法开始下载：${describePlatformError(error)}',
        failureKind: ApkUpdateFailureKind.setup,
      );
      notifyListeners();
      return false;
    }
  }

  Future<void> sendToBackground() async {
    _backgrounded = true;
    notifyListeners();
  }

  void bringToForeground() {
    _backgrounded = false;
    notifyListeners();
  }

  /// 调起系统安装器。没有安装权限时抛 [InstallPermissionDenied]。
  Future<void> install(File file) async {
    if (!await installer.canInstall()) {
      throw const InstallPermissionDenied();
    }
    AppLog.d('update: install ${file.path}');
    await installer.install(file.path);
  }

  Future<void> cancel() async {
    await installer.cancelDownload();
    _backgrounded = false;
    _state = const ApkUpdateState();
    notifyListeners();
  }

  /// 关掉 UI 上的下载/完成状态（不影响通知栏与已下载的文件）
  void reset() {
    _backgrounded = false;
    _state = const ApkUpdateState();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }
}

class InstallPermissionDenied implements Exception {
  const InstallPermissionDenied();
  @override
  String toString() => '需要允许安装未知应用';
}

/// 平台通道异常 → 可读原因（不把 `PlatformException(...)` 内部结构直接给用户）。
String describePlatformError(Object error) {
  if (error is PlatformException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) return message;
    return error.code;
  }
  if (error is MissingPluginException) return '当前平台不支持应用内更新';
  return '$error';
}

/// 全局单例：设置页与启动检查共用（同一份进度、同一次下载）
final ApkUpdater apkUpdater = ApkUpdater();
