import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/settings/app_settings.dart';
import '../core/update/apk_updater.dart';
import '../core/update/update_service.dart';
import '../ui/components/update_dialog.dart';

/// 启动时检查更新（对齐原生 `AppUpdateManager.checkOnStartup`）。
///
/// 只执行一次；失败静默。设置里关闭「启动时检查更新」后不再执行。
class StartupUpdateChecker extends ConsumerStatefulWidget {
  const StartupUpdateChecker({
    super.key,
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<StartupUpdateChecker> createState() =>
      _StartupUpdateCheckerState();
}

class _StartupUpdateCheckerState extends ConsumerState<StartupUpdateChecker> {
  @override
  void initState() {
    super.initState();
    // 先挂上下载状态流：上次没下完 / 正在后台下，进 App 就能在设置页看到进度
    apkUpdater.ensureListening();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_check());
    });
  }

  Future<void> _check() async {
    // 等设置从磁盘读完，避免用户在设置里关掉后仍然检查。
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted || !ref.read(appSettingsProvider).autoCheckUpdate) return;
    AppRelease? release;
    try {
      release = await ref.read(updateServiceProvider).check(AppConfig.version);
    } catch (_) {
      return;
    }
    if (!mounted || release == null) return;
    final context = widget.router.routerDelegate.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    await showUpdateOffer(context, ref, release);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
