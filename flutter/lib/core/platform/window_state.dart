// window_manager 0.7 仍保留 0.5.x 兼容层，官方 example 同样忽略该弃用提示。
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:path_provider/path_provider.dart';
// window_manager 0.7 起旧 API 迁到 legacy.dart（WindowOptions / WindowListener / windowManager）。
import 'package:window_manager/legacy.dart';

import '../config.dart';
import '../utils/log.dart';
import 'platform_capabilities.dart';

/// 桌面窗口初始化：最小尺寸、恢复上次位置与大小。
///
/// 只对 Linux / Windows / macOS 生效，移动端直接返回。
Future<void> initDesktopWindow() async {
  if (!PlatformCapabilities.forCurrent().isDesktop) return;

  await windowManager.ensureInitialized();
  final store = _WindowStateStore();
  final saved = await store.read();

  final options = WindowOptions(
    size: saved?.size ?? const Size(1200, 800),
    minimumSize: const Size(900, 600),
    center: saved == null,
    title: AppConfig.appName,
    // Windows 使用自绘标题栏：标题栏不再显示 16px 头像，避免小尺寸模糊。
    titleBarStyle: Platform.isWindows
        ? TitleBarStyle.hidden
        : TitleBarStyle.normal,
  );

  unawaited(
    windowManager.waitUntilReadyToShow(options, () async {
      if (saved != null) {
        await windowManager.setBounds(saved.rect, animate: false);
        if (saved.maximized) await windowManager.maximize();
      }
      await windowManager.show();
      await windowManager.focus();
      windowManager.addListener(_WindowStateListener(store));
    }),
  );
}

class _WindowState {
  const _WindowState({required this.rect, required this.maximized});

  final Rect rect;
  final bool maximized;

  Size get size => rect.size;
}

class _WindowStateStore {
  Future<File> _file() async {
    final base = await getApplicationSupportDirectory();
    return File('${base.path}/window.json');
  }

  Future<_WindowState?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return null;
      final left = (json['x'] as num?)?.toDouble();
      final top = (json['y'] as num?)?.toDouble();
      final width = (json['width'] as num?)?.toDouble();
      final height = (json['height'] as num?)?.toDouble();
      if (left == null || top == null || width == null || height == null) {
        return null;
      }
      if (width < 600 || height < 400) return null;
      return _WindowState(
        rect: Rect.fromLTWH(left, top, width, height),
        maximized: json['maximized'] == true,
      );
    } catch (error) {
      AppLog.w('read window state failed: $error');
      return null;
    }
  }

  Future<void> write(Rect rect, bool maximized) async {
    try {
      final file = await _file();
      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'x': rect.left,
          'y': rect.top,
          'width': rect.width,
          'height': rect.height,
          'maximized': maximized,
        }),
        flush: true,
      );
    } catch (error) {
      AppLog.w('write window state failed: $error');
    }
  }
}

class _WindowStateListener extends WindowListener {
  _WindowStateListener(this._store);

  final _WindowStateStore _store;
  Timer? _debounce;

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (maximized) {
        // 最大化时保留上次普通尺寸；只记录最大化标记。
        return;
      }
      final bounds = await windowManager.getBounds();
      await _store.write(bounds, false);
    } catch (error) {
      AppLog.w('save window state failed: $error');
    }
  }

  @override
  void onWindowResize() => _schedule();

  @override
  void onWindowMove() => _schedule();

  @override
  void onWindowMaximize() => _schedule();

  @override
  void onWindowUnmaximize() => _schedule();
}
