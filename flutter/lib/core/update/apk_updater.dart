import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/log.dart';
import 'apk_installer.dart';
import 'update_service.dart';

/// 应用内更新下载器（对齐原生 `AppUpdateManager` 的下载 + 安装状态机）。
///
/// 只处理 Android 的 APK：下载到缓存目录，交 [ApkInstaller] 拉起系统安装器。
/// Linux / Windows 的目标是安装包而不是可直接执行的更新，仍走「打开下载页」。
///
/// 状态机是**单例**：设置页手动检查与启动自动检查共用一份进度，不会两个弹窗各下一份。
enum ApkUpdatePhase { idle, downloading, ready, failed }

@immutable
class ApkUpdateState {
  const ApkUpdateState({
    this.phase = ApkUpdatePhase.idle,
    this.version = '',
    this.received = 0,
    this.total = 0,
    this.file,
    this.error,
  });

  final ApkUpdatePhase phase;
  final String version;
  final int received;
  final int total;
  final File? file;
  final String? error;

  double get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : 0;
  bool get isDownloading => phase == ApkUpdatePhase.downloading;

  ApkUpdateState copyWith({
    ApkUpdatePhase? phase,
    String? version,
    int? received,
    int? total,
    File? file,
    String? error,
  }) {
    return ApkUpdateState(
      phase: phase ?? this.phase,
      version: version ?? this.version,
      received: received ?? this.received,
      total: total ?? this.total,
      file: file ?? this.file,
      error: error ?? this.error,
    );
  }
}

class ApkUpdater extends ChangeNotifier {
  ApkUpdater({Dio? dio, ApkInstaller? installer})
    : _dio = dio ?? Dio(),
      installer = installer ?? ApkInstaller();

  final Dio _dio;
  final ApkInstaller installer;

  ApkUpdateState _state = const ApkUpdateState();
  ApkUpdateState get state => _state;

  CancelToken? _cancelToken;
  /// 下载代号：取消/重启后旧任务的回调不能再改状态
  int _generation = 0;

  void _emit(ApkUpdateState next) {
    _state = next;
    notifyListeners();
  }

  Future<Directory> _dir() async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/updates');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 下载 APK。`onProgress` 之外的进度统一从 [state] 读。
  Future<File?> download(AppRelease release, UpdateTarget target) async {
    final url = release.urlFor(target);
    if (url == null || url.isEmpty) {
      _emit(
        ApkUpdateState(
          phase: ApkUpdatePhase.failed,
          version: release.version,
          // 架构不匹配时 urlFor 返回 null，宁可报错也不装错架构的包
          error: '找不到适用于本机架构的安装包（${target.arch ?? 'unknown'}）',
        ),
      );
      return null;
    }
    final gen = ++_generation;
    _cancelToken?.cancel();
    final token = CancelToken();
    _cancelToken = token;

    final name = target.canonicalName(release.version);
    // 先建目录再下载；目录创建失败也要落到失败态，而不是抛给调用方
    final Directory dir;
    try {
      dir = await _dir();
    } catch (error) {
      _emit(
        ApkUpdateState(
          phase: ApkUpdatePhase.failed,
          version: release.version,
          error: '无法创建下载目录：$error',
        ),
      );
      return null;
    }
    final file = File('${dir.path}/$name');
    final part = File('${file.path}.part');
    if (part.existsSync()) part.deleteSync();

    _emit(
      ApkUpdateState(
        phase: ApkUpdatePhase.downloading,
        version: release.version,
      ),
    );

    try {
      await _dio.download(
        url,
        part.path,
        cancelToken: token,
        deleteOnError: true,
        options: Options(
          headers: <String, Object?>{
            'User-Agent': 'hanphone-blog-flutter/${release.version}',
          },
        ),
        onReceiveProgress: (received, total) {
          if (gen != _generation) return;
          _emit(
            _state.copyWith(
              received: received,
              total: total > 0 ? total : _state.total,
            ),
          );
        },
      );
      if (gen != _generation) return null;
      if (file.existsSync()) file.deleteSync();
      part.renameSync(file.path);
      _emit(
        _state.copyWith(
          phase: ApkUpdatePhase.ready,
          file: file,
          received: file.lengthSync(),
          total: file.lengthSync(),
        ),
      );
      return file;
    } on DioException catch (error) {
      if (gen != _generation) return null;
      final cancelled = CancelToken.isCancel(error);
      _emit(
        ApkUpdateState(
          phase: cancelled ? ApkUpdatePhase.idle : ApkUpdatePhase.failed,
          version: release.version,
          error: cancelled ? null : _describe(error),
        ),
      );
      return null;
    } catch (error) {
      if (gen != _generation) return null;
      _emit(
        ApkUpdateState(
          phase: ApkUpdatePhase.failed,
          version: release.version,
          error: '$error',
        ),
      );
      return null;
    }
  }

  String _describe(DioException error) {
    final status = error.response?.statusCode;
    if (status != null) return '下载失败（HTTP $status）';
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout => '下载超时，请检查网络后重试',
      DioExceptionType.connectionError => '连不上下载服务器，请检查网络',
      _ => error.message ?? '下载失败',
    };
  }

  /// 调起系统安装器。没有安装权限时抛 [InstallPermissionDenied]。
  Future<void> install(File file) async {
    if (!await installer.canInstall()) {
      throw const InstallPermissionDenied();
    }
    AppLog.d('update: install ${file.path}');
    await installer.install(file.path);
  }

  void cancel() {
    _generation++;
    _cancelToken?.cancel();
    _cancelToken = null;
    _emit(const ApkUpdateState());
  }

  /// 安装结束后回到 Idle（保留版本号，重试时用得上）
  void reset() => _emit(const ApkUpdateState());

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }
}

class InstallPermissionDenied implements Exception {
  const InstallPermissionDenied();
  @override
  String toString() => '需要允许安装未知应用';
}

/// 全局单例：设置页与启动检查共用（同一份进度、同一次下载）
final ApkUpdater apkUpdater = ApkUpdater();
