import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/cache/cache_group.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/i18n/l10n.dart';
import '../../core/settings/app_settings.dart';
import '../../core/utils/log.dart';
import '../../data/repo/blog_repository.dart';
import '../../ui/components/content_width.dart';

/// 数据管理：按功能统计磁盘 / 内存 / 图片缓存，并提供分项与全部清理。
///
/// 只处理本机缓存与自定义背景，不动设置、登录状态、收藏/评论等服务器数据。
class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key});

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen> {
  DiskCacheStats _disk = DiskCacheStats.empty;
  Map<CacheGroup, int> _memoryByGroup = const <CacheGroup, int>{};
  int _memoryCount = 0;
  int _imageBytes = 0;
  int _imageCount = 0;
  int _backgroundBytes = 0;
  bool _hasBackground = false;
  int _settingsBytes = 0;
  bool _loaded = false;
  bool _refreshing = false;

  ImageCache get _imageCache => PaintingBinding.instance.imageCache;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    try {
      final stats = await ref.read(diskCacheProvider).stats();
      final memory = ref.read(memoryCacheProvider);
      final memoryByGroup = <CacheGroup, int>{};
      for (final key in memory.keys) {
        memoryByGroup.update(
          CacheGroups.of(key),
          (value) => value + 1,
          ifAbsent: () => 1,
        );
      }

      final settings = ref.read(appSettingsProvider);
      final backgroundPath = settings.backgroundPath;
      final background = backgroundPath == null || backgroundPath.isEmpty
          ? null
          : File(backgroundPath);
      var backgroundBytes = 0;
      if (background != null) {
        try {
          if (await background.exists()) {
            backgroundBytes = await background.length();
          }
        } catch (error, stackTrace) {
          AppLog.w('read background size failed', error, stackTrace);
        }
      }

      final base = await getApplicationSupportDirectory();
      final settingsBytes =
          await _fileSize(File('${base.path}/settings/settings.json')) +
          await _fileSize(File('${base.path}/window.json'));

      if (!mounted) return;
      setState(() {
        _disk = stats;
        _memoryByGroup = memoryByGroup;
        _memoryCount = memory.length;
        _imageBytes = _imageCache.currentSizeBytes;
        _imageCount = _imageCache.currentSize;
        _backgroundBytes = backgroundBytes;
        _hasBackground = background != null;
        _settingsBytes = settingsBytes;
        _loaded = true;
      });
    } catch (error, stackTrace) {
      AppLog.w('refresh data usage failed', error, stackTrace);
      if (mounted) setState(() => _loaded = true);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<int> _fileSize(File file) async {
    try {
      return await file.exists() ? await file.length() : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    String? confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.tr('取消')),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: destructive
                  ? TextButton.styleFrom(foregroundColor: scheme.error)
                  : null,
              child: Text(dialogContext.tr(confirmLabel ?? '清除')),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<void> _clearGroup(CacheGroup group) async {
    final label = _groupLabel(context, group);
    if (_disk.bytesOf(group) == 0 && (_memoryByGroup[group] ?? 0) == 0) {
      return;
    }
    final confirmed = await _confirm(
      title: context.tr('清除「{label}」缓存？', {'label': label}),
      message: context.tr('仅影响本机，不会删除服务器上的数据。'),
    );
    if (!confirmed || !mounted) return;
    await ref.read(diskCacheProvider).clearGroup(group);
    ref
        .read(memoryCacheProvider)
        .removeWhere((key) => CacheGroups.of(key) == group);
    await _refresh();
    if (mounted) {
      _toast(context.tr('已清除「{label}」缓存', {'label': label}));
    }
  }

  Future<void> _clearMemory() async {
    ref.read(memoryCacheProvider).clear();
    await _refresh();
    if (mounted) _toast(context.tr('内存缓存已清除'));
  }

  Future<void> _clearImages() async {
    _imageCache.clear();
    _imageCache.clearLiveImages();
    await _refresh();
    if (mounted) _toast(context.tr('图片缓存已清除'));
  }

  Future<void> _clearAll() async {
    final confirmed = await _confirm(
      title: context.tr('清除全部缓存？'),
      message: context.tr('将清除磁盘、内存与图片缓存；登录状态、收藏、评论等服务器数据不受影响。'),
    );
    if (!confirmed || !mounted) return;
    await ref.read(diskCacheProvider).clear();
    ref.read(memoryCacheProvider).clear();
    _imageCache.clear();
    _imageCache.clearLiveImages();
    await _refresh();
    if (mounted) _toast(context.tr('全部缓存已清除'));
  }

  Future<void> _removeBackground() async {
    if (!_hasBackground) return;
    final confirmed = await _confirm(
      title: context.tr('移除自定义背景？'),
      message: context.tr('背景图会从本机删除，服务器数据不受影响。'),
      confirmLabel: '移除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final path = ref.read(appSettingsProvider).backgroundPath;
    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (error, stackTrace) {
        AppLog.w('remove background failed', error, stackTrace);
      }
    }
    await ref.read(appSettingsProvider.notifier).setBackgroundPath(null);
    await _refresh();
    if (mounted) _toast(context.tr('已移除自定义背景'));
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _groupLabel(BuildContext context, CacheGroup group) {
    return switch (group) {
      CacheGroup.home => context.tr('首页与站点'),
      CacheGroup.blog => context.tr('博客正文'),
      CacheGroup.essay => context.tr('随笔'),
      CacheGroup.doc => context.tr('文库原文'),
      CacheGroup.chat => context.tr('聊天记录'),
      CacheGroup.project => context.tr('项目'),
      CacheGroup.hot => context.tr('热点聚合'),
      CacheGroup.other => context.tr('其他缓存'),
    };
  }

  String _groupDetail(BuildContext context, CacheGroup group) {
    final disk = _disk.bytesOf(group);
    final memory = _memoryByGroup[group] ?? 0;
    if (disk == 0 && memory == 0) return context.tr('未缓存');
    final parts = <String>[
      if (disk > 0) context.tr('磁盘 {size}', {'size': _formatBytes(disk)}),
      if (memory > 0) context.tr('内存 {count} 项', {'count': memory}),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalCacheBytes = _disk.totalBytes + _imageBytes;
    final empty = totalCacheBytes == 0 && _memoryCount == 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('数据管理')),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('刷新'),
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_outlined),
          ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 16),
                children: <Widget>[
                  ContentWidth(
                    maxWidth: 760,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: <Widget>[
                        _OverviewCard(
                          totalBytes: totalCacheBytes,
                          fileCount: _disk.fileCount,
                          memoryCount: _memoryCount,
                          imageCount: _imageCount,
                          empty: empty,
                        ),
                        _SectionLabel(context.tr('缓存明细')),
                        Card(
                          child: Column(
                            children: <Widget>[
                              for (
                                var index = 0;
                                index < CacheGroups.ordered.length;
                                index++
                              ) ...<Widget>[
                                if (index > 0) const _CardDivider(),
                                _DataRow(
                                  label: _groupLabel(
                                    context,
                                    CacheGroups.ordered[index],
                                  ),
                                  detail: _groupDetail(
                                    context,
                                    CacheGroups.ordered[index],
                                  ),
                                  actionLabel: context.tr('清除'),
                                  onAction:
                                      _disk.bytesOf(
                                                CacheGroups.ordered[index],
                                              ) ==
                                              0 &&
                                          (_memoryByGroup[CacheGroups
                                                      .ordered[index]] ??
                                                  0) ==
                                              0
                                      ? null
                                      : () => _clearGroup(
                                          CacheGroups.ordered[index],
                                        ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _SectionLabel(context.tr('内存缓存')),
                        Card(
                          child: Column(
                            children: <Widget>[
                              _DataRow(
                                label: context.tr('页面数据'),
                                detail: context.tr('{count} 项', {
                                  'count': _memoryCount,
                                }),
                                actionLabel: context.tr('清除'),
                                onAction: _memoryCount == 0
                                    ? null
                                    : _clearMemory,
                              ),
                              const _CardDivider(),
                              _DataRow(
                                label: context.tr('图片缓存'),
                                detail:
                                    '${_formatBytes(_imageBytes)} · '
                                    '${context.tr('{count} 张', {'count': _imageCount})}',
                                actionLabel: context.tr('清除'),
                                onAction: _imageBytes == 0
                                    ? null
                                    : _clearImages,
                              ),
                            ],
                          ),
                        ),
                        _SectionLabel(context.tr('其他本机数据')),
                        Card(
                          child: Column(
                            children: <Widget>[
                              _DataRow(
                                label: context.tr('自定义背景'),
                                detail: !_hasBackground
                                    ? context.tr('未设置')
                                    : _backgroundBytes > 0
                                    ? _formatSize(_backgroundBytes)
                                    : context.tr('文件不存在'),
                                actionLabel: _hasBackground
                                    ? context.tr('移除')
                                    : null,
                                onAction: _hasBackground
                                    ? _removeBackground
                                    : null,
                                destructive: true,
                              ),
                              const _CardDivider(),
                              _DataRow(
                                label: context.tr('设置与窗口状态'),
                                detail: _formatSize(_settingsBytes),
                              ),
                            ],
                          ),
                        ),
                        Card(
                          color: scheme.errorContainer.withValues(alpha: 0.35),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 2,
                                    children: <Widget>[
                                      Text(
                                        context.tr('清除全部缓存'),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        context.tr(
                                          '清空磁盘、内存与图片缓存；登录状态与服务器数据不受影响。',
                                        ),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: empty ? null : _clearAll,
                                  style: TextButton.styleFrom(
                                    foregroundColor: scheme.error,
                                  ),
                                  child: Text(context.tr('全部清除')),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: <Widget>[
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: scheme.outline,
                            ),
                            Expanded(
                              child: Text(
                                context.tr('清除缓存不会退出登录，也不会删除收藏、评论等服务器数据。'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.outline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.totalBytes,
    required this.fileCount,
    required this.memoryCount,
    required this.imageCount,
    required this.empty,
  });

  final int totalBytes;
  final int fileCount;
  final int memoryCount;
  final int imageCount;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.cleaning_services_outlined,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: <Widget>[
                  Text(
                    context.tr('本机缓存'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    _formatSize(totalBytes),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    context.tr(
                      '磁盘 {files} 项 · 内存 {memory} 项 · 图片 {images} 张',
                      <String, Object>{
                        'files': fileCount,
                        'memory': memoryCount,
                        'images': imageCount,
                      },
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.outline,
                    ),
                  ),
                  if (empty)
                    Text(
                      context.tr('当前没有可清理的缓存'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.label,
    required this.detail,
    this.actionLabel,
    this.onAction,
    this.destructive = false,
  });

  final String label;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: <Widget>[
                Text(label, style: theme.textTheme.bodyLarge),
                Text(
                  detail,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: destructive && onAction != null
                  ? TextButton.styleFrom(foregroundColor: scheme.error)
                  : null,
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 16,
      endIndent: 16,
      color: scheme.outline.withValues(alpha: 0.12),
    );
  }
}

/// 缓存占用：0 显示「未缓存」，其余按 KB / MB。
String _formatBytes(int bytes) {
  if (bytes <= 0) return L10n.tr('未缓存');
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}

/// 本机数据占用（设置文件可能很小，按 B 显示）。
String _formatSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '$bytes B';
}
