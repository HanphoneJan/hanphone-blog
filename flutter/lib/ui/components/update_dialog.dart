import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../core/update/apk_updater.dart';
import '../../core/update/update_service.dart';
import 'markdown_view.dart';

/// 「发现新版本」弹窗（启动自动检查与设置页手动检查共用）。
///
/// 与原生 `UpdateDialogs` 对齐：
/// - 更新说明用 Markdown 渲染（Release 正文里的 changelog 标记块）
/// - Android 走**应用内下载 + 系统安装器**，不跳浏览器；下载有进度、失败可重试
/// - 其他平台（Linux/Windows）的资产是安装包，仍然打开下载页
Future<void> showUpdateOffer(
  BuildContext context,
  WidgetRef ref,
  AppRelease release,
) async {
  final target = updateTargetFor(
    PlatformCapabilities.forCurrent().platform,
    currentAbiName(),
  );
  final isAndroid = target?.os == 'android';
  final body = releaseChangelog(release.body ?? '');

  final action = await showDialog<_OfferAction>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        L10n.tr('发现新版本 v{version}', <String, String>{
          'version': release.version,
        }),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                L10n.tr('当前版本 v{current}，可升级到 v{version}', <String, String>{
                  'current': AppConfig.version,
                  'version': release.version,
                }),
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              if (body.isEmpty)
                Text(
                  L10n.tr('暂无更新说明'),
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
                )
              else
                MarkdownView(data: body, compact: true),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(_OfferAction.later),
          child: Text(L10n.tr('稍后')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(_OfferAction.go),
          child: Text(
            L10n.tr(isAndroid ? '立即更新' : '前往下载'),
          ),
        ),
      ],
    ),
  );
  if (action != _OfferAction.go) return;

  if (!isAndroid) {
    final url = release.urlFor(target!) ?? release.htmlUrl;
    if (url != null && url.isNotEmpty) {
      await ref.read(linkOpenerProvider).open(Uri.parse(url));
    }
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ApkDownloadDialog(release: release, target: target!),
  );
}

enum _OfferAction { later, go }

/// 下载 → 安装。安装确认仍由系统负责；首次需要「安装未知应用」授权，
/// 从系统设置返回后自动继续安装（与原生一致）。
class _ApkDownloadDialog extends StatefulWidget {
  const _ApkDownloadDialog({required this.release, required this.target});

  final AppRelease release;
  final UpdateTarget target;

  @override
  State<_ApkDownloadDialog> createState() => _ApkDownloadDialogState();
}

class _ApkDownloadDialogState extends State<_ApkDownloadDialog>
    with WidgetsBindingObserver {
  bool _started = false;
  bool _needPermission = false;
  bool _installing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!_installing) apkUpdater.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    final file = await apkUpdater.download(widget.release, widget.target);
    if (!mounted || file == null) return;
    await _install(file);
  }

  Future<void> _install(dynamic file) async {
    if (!mounted) return;
    try {
      await apkUpdater.install(file as dynamic);
      if (!mounted) return;
      _installing = true;
      Navigator.of(context).pop();
    } on InstallPermissionDenied {
      if (!mounted) return;
      setState(() => _needPermission = true);
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _needPermission = false;
        _started = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.tr('无法启动系统安装器'))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.tr('无法启动系统安装器：{error}', {'error': '$error'}))),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从「安装未知应用」授权页回来：还有已下载的包就直接装
    if (state != AppLifecycleState.resumed || !_needPermission) return;
    unawaited(_retryAfterPermission());
  }

  Future<void> _retryAfterPermission() async {
    final file = apkUpdater.state.file;
    if (file == null || !mounted) return;
    if (!await apkUpdater.installer.canInstall()) return;
    if (!mounted) return;
    setState(() => _needPermission = false);
    await _install(file);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: apkUpdater,
      builder: (context, _) {
        final st = apkUpdater.state;
        if (_needPermission) {
          return AlertDialog(
            title: Text(L10n.tr('需要安装权限')),
            content: Text(
              L10n.tr('首次应用内更新需要在系统设置里允许「云林有风」安装应用，授权返回后会自动继续安装。'),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(L10n.tr('取消')),
              ),
              FilledButton(
                onPressed: () => apkUpdater.installer.openInstallSettings(),
                child: Text(L10n.tr('去设置')),
              ),
            ],
          );
        }
        if (st.phase == ApkUpdatePhase.failed) {
          return AlertDialog(
            title: Text(L10n.tr('下载失败')),
            content: Text(st.error ?? L10n.tr('下载失败')),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  apkUpdater.reset();
                  Navigator.of(context).pop();
                },
                child: Text(L10n.tr('取消')),
              ),
              FilledButton(
                onPressed: () {
                  apkUpdater.reset();
                  _started = false;
                  unawaited(_start());
                },
                child: Text(L10n.tr('重试')),
              ),
            ],
          );
        }
        final percent = (st.progress * 100).round();
        return AlertDialog(
          title: Text(
            L10n.tr('正在下载 v{version}', <String, String>{
              'version': widget.release.version,
            }),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: st.total > 0 ? st.progress : null),
              ),
              const SizedBox(height: 10),
              Text(
                _progressText(st, percent),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                L10n.tr('下载完成后会直接调起系统安装器，无需跳转浏览器。'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(L10n.tr('取消')),
            ),
          ],
        );
      },
    );
  }

  String _progressText(ApkUpdateState st, int percent) {
    if (st.total <= 0) {
      return '${_size(st.received)} · ${L10n.tr('下载中…')}';
    }
    return '$percent% · ${_size(st.received)} / ${_size(st.total)}';
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }
}
