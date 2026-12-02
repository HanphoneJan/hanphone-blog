// tray_manager 0.9 的稳定 API 基于 nativeapi；这里使用官方 0.5.x 兼容层（示例也用它）。
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import '../../features/music/music_controller.dart';
import '../i18n/l10n.dart';
import '../utils/log.dart';
import 'platform_capabilities.dart';

final Provider<TrayService> trayServiceProvider = Provider<TrayService>((ref) {
  final service = TrayService(ref);
  unawaited(service.init());
  ref.onDispose(service.dispose);
  return service;
});

/// 桌面托盘：显示窗口、播放控制、退出。
///
/// GNOME 需要 AppIndicator 扩展才会显示；初始化失败只记日志，不影响应用。
class TrayService {
  TrayService(this._ref);

  final Ref _ref;
  bool _initialized = false;
  _TrayListener? _listener;

  Future<void> init() async {
    if (_initialized || !PlatformCapabilities.forCurrent().isDesktop) return;
    _initialized = true;
    try {
      final dir = await getApplicationSupportDirectory();
      final icon = File('${dir.path}/tray_icon.png');
      if (!await icon.exists()) {
        final data = await rootBundle.load('assets/tray_icon.png');
        await icon.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }
      await trayManager.setIcon(icon.path);
      await refreshMenu();
      _listener = _TrayListener(_ref);
      trayManager.addListener(_listener!);
    } catch (error, stackTrace) {
      AppLog.w('tray init failed', error, stackTrace);
    }
  }

  /// 语言切换后重建托盘菜单。
  Future<void> refreshMenu() async {
    if (!_initialized) return;
    try {
      await trayManager.setToolTip(L10n.tr('云林有风'));
      await trayManager.setContextMenu(
        Menu(
          items: <MenuItem>[
            MenuItem(key: 'show', label: L10n.tr('显示主窗口')),
            MenuItem.separator(),
            MenuItem(key: 'toggle', label: L10n.tr('播放 / 暂停')),
            MenuItem(key: 'prev', label: L10n.tr('上一首')),
            MenuItem(key: 'next', label: L10n.tr('下一首')),
            MenuItem.separator(),
            MenuItem(key: 'exit', label: L10n.tr('退出')),
          ],
        ),
      );
    } catch (error, stackTrace) {
      AppLog.w('tray menu refresh failed', error, stackTrace);
    }
  }

  void dispose() {
    if (_listener != null) {
      trayManager.removeListener(_listener!);
      _listener = null;
    }
  }
}

class _TrayListener extends TrayListener {
  _TrayListener(this._ref);

  final Ref _ref;

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        unawaited(windowManager.show());
        unawaited(windowManager.focus());
      case 'toggle':
        unawaited(_ref.read(musicControllerProvider.notifier).toggle());
      case 'prev':
        unawaited(_ref.read(musicControllerProvider.notifier).previous());
      case 'next':
        unawaited(_ref.read(musicControllerProvider.notifier).next());
      case 'exit':
        unawaited(trayManager.destroy());
        unawaited(windowManager.destroy());
    }
  }
}
