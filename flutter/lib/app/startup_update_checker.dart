import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/i18n/l10n.dart';
import '../core/platform/link_opener.dart';
import '../core/platform/platform_capabilities.dart';
import '../core/settings/app_settings.dart';
import '../core/update/update_service.dart';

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

    final platform = PlatformCapabilities.forCurrent().platform;
    final suffix = switch (platform) {
      HostPlatform.android => '.apk',
      HostPlatform.linux => '.deb',
      HostPlatform.windows => '.zip',
      HostPlatform.macOS => '.dmg',
      _ => null,
    };
    final url = suffix == null
        ? release.htmlUrl
        : (release.assetUrlFor(suffix: suffix, arch: currentAbiName()) ??
              release.htmlUrl);
    final body = (release.body ?? '').trim();
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(L10n.tr('发现新版本 v{version}', {'version': release!.version})),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: Text(
              body.isEmpty ? L10n.tr('暂无更新说明') : body,
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(L10n.tr('稍后')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(L10n.tr('前往下载')),
          ),
        ],
      ),
    );
    if (open == true && url != null && url.isNotEmpty) {
      await ref.read(linkOpenerProvider).open(Uri.parse(url));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
