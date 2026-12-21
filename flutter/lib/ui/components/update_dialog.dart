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
/// - Android 走**应用内下载 + 系统安装器**，不跳浏览器
/// - 下载中可以「后台下载」：弹窗关掉、下载继续，进度在通知栏，App 正常用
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
    // 强制更新：点遮罩/返回键都关不掉，必须走「立即更新」
    barrierDismissible: !release.force,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        release.force
            ? L10n.tr('需要更新到 v{version}', <String, String>{
                'version': release.version,
              })
            : L10n.tr('发现新版本 v{version}', <String, String>{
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
                release.force
                    ? L10n.tr(
                        '当前版本 v{current} 已停止支持，请更新到 v{version} 后继续使用',
                        <String, String>{
                          'current': AppConfig.version,
                          'version': release.version,
                        },
                      )
                    : L10n.tr(
                        '当前版本 v{current}，可升级到 v{version}',
                        <String, String>{
                          'current': AppConfig.version,
                          'version': release.version,
                        },
                      ),
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              if (release.force) ...<Widget>[
                const SizedBox(height: 8),
                // 签名迁移版：覆盖安装会报「签名冲突」，必须卸载后重装
                Text(
                  L10n.tr('若安装时提示「签名冲突 / 应用未安装」，请先卸载旧版本再重新安装'),
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
                ),
              ],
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
        // 应用内安装可能因签名冲突失败，留一条浏览器下载的路
        TextButton(
          onPressed: () {
            final page = release.htmlUrl;
            if (page != null && page.isNotEmpty) {
              ref.read(linkOpenerProvider).open(Uri.parse(page));
            }
          },
          child: Text(L10n.tr('下载页')),
        ),
        if (!release.force)
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_OfferAction.later),
            child: Text(L10n.tr('稍后')),
          ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(_OfferAction.go),
          child: Text(L10n.tr(isAndroid ? '立即更新' : '前往下载')),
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
  // 后台下载的进度与「点此安装」都在通知栏，先把通知权限要下来
  unawaited(apkUpdater.installer.ensureNotifications());
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ApkDownloadDialog(release: release, target: target!),
  );
}

enum _OfferAction { later, go }

/// 后台下载中从设置页把进度弹窗叫回来（不重新发起下载）。
Future<void> showUpdateDownloadingDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ApkDownloadDialog(),
  );
}

/// 下载 → 安装。下载跑在 Kotlin 前台服务里（见 [ApkUpdater] 的注释），
/// 所以「后台下载」只是把弹窗让位，任务本身不受影响。
///
/// [release]/[target] 为空时只做「显示已有进度」（从设置页叫回来）。
class _ApkDownloadDialog extends ConsumerStatefulWidget {
  const _ApkDownloadDialog({this.release, this.target});

  final AppRelease? release;
  final UpdateTarget? target;

  @override
  ConsumerState<_ApkDownloadDialog> createState() => _ApkDownloadDialogState();
}

class _ApkDownloadDialogState extends ConsumerState<_ApkDownloadDialog>
    with WidgetsBindingObserver {
  bool _needPermission = false;
  bool _started = false;
  bool _installing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    apkUpdater.addListener(_onUpdater);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    apkUpdater.removeListener(_onUpdater);
    // 注意：这里**不能** cancel —— 关掉弹窗（后台下载）后任务要继续。
    // 取消只在用户点「取消」或通知栏的「取消」时发生。
    super.dispose();
  }

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    final release = widget.release;
    final target = widget.target;
    if (release == null || target == null) return; // 只显示进度
    if (apkUpdater.state.isDownloading) return; // 已经在下了（重开弹窗的情况）
    await apkUpdater.download(release, target);
  }

  void _onUpdater() {
    if (!mounted) return;
    final state = apkUpdater.state;
    if (state.phase == ApkUpdatePhase.ready &&
        !_installing &&
        !_needPermission) {
      final file = state.file;
      if (file != null) unawaited(_install(file));
    } else {
      setState(() {});
    }
  }

  Future<void> _install(dynamic file) async {
    if (!mounted) return;
    try {
      await apkUpdater.install(file as dynamic);
      if (!mounted) return;
      _installing = true;
      apkUpdater.reset();
      Navigator.of(context).pop();
    } on InstallPermissionDenied {
      if (!mounted) return;
      setState(() => _needPermission = true);
    } on MissingPluginException {
      if (!mounted) return;
      _installing = true;
      apkUpdater.reset();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.tr('无法启动系统安装器'))));
    } catch (error) {
      if (!mounted) return;
      _installing = true;
      apkUpdater.reset();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            L10n.tr('无法启动系统安装器：{error}', {
              'error': describePlatformError(error),
            }),
          ),
        ),
      );
    }
  }

  Future<void> _openReleasePage() async {
    final page = widget.release?.htmlUrl;
    if (page == null || page.isEmpty) return;
    final opened = await ref.read(linkOpenerProvider).open(Uri.parse(page));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.tr('无法打开链接：{url}', {'url': page}))),
      );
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
    final st = apkUpdater.state;

    if (_needPermission) {
      return AlertDialog(
        title: Text(L10n.tr('需要安装权限')),
        content: Text(L10n.tr('首次应用内更新需要在系统设置里允许「云林有风」安装应用，授权返回后会自动继续安装。')),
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
      final title = switch (st.failureKind) {
        ApkUpdateFailureKind.checksum => L10n.tr('更新校验失败'),
        ApkUpdateFailureKind.setup => L10n.tr('无法开始更新'),
        _ => L10n.tr('下载失败'),
      };
      final hasReleasePage = widget.release?.htmlUrl?.isNotEmpty == true;
      return AlertDialog(
        title: Text(title),
        content: Text(st.error ?? title),
        actions: <Widget>[
          if (hasReleasePage)
            TextButton(
              onPressed: _openReleasePage,
              child: Text(L10n.tr('下载页')),
            ),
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

    return AlertDialog(
      title: Text(
        L10n.tr('正在下载 v{version}', <String, String>{
          'version': apkUpdater.state.version.isEmpty
              ? (widget.release?.version ?? '')
              : apkUpdater.state.version,
        }),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: st.total > 0 ? st.progress : null,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _progressText(st),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            L10n.tr('后台下载时进度会显示在通知栏，可以继续使用 App。'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            unawaited(apkUpdater.cancel());
            Navigator.of(context).pop();
          },
          child: Text(L10n.tr('取消')),
        ),
        TextButton(
          onPressed: () {
            unawaited(apkUpdater.sendToBackground());
            Navigator.of(context).pop();
          },
          child: Text(L10n.tr('后台下载')),
        ),
      ],
    );
  }

  String _progressText(ApkUpdateState st) {
    if (st.total <= 0) {
      return '${_size(st.received)} · ${L10n.tr('下载中…')}';
    }
    return '${st.percent}% · ${_size(st.received)} / ${_size(st.total)}';
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }
}
