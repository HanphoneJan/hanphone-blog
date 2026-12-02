import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../data/repo/blog_repository.dart';
import '../../ui/components/content_width.dart';

/// 数据管理：显示内存 / 磁盘 / 图片缓存占用并清理。
///
/// 对齐原生 `DataManagementScreen.kt` 的行样式（名称 + 占用 + 清除 TextButton），
/// 并提供「全部清除」（仅影响本机，不删除服务器数据）。
class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key});

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen> {
  int _diskBytes = 0;
  int _imageBytes = 0;
  int _memoryCount = 0;
  bool _loading = true;

  ImageCache get _imageCache => PaintingBinding.instance.imageCache;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final disk = await ref.read(diskCacheProvider).sizeBytes();
    if (!mounted) return;
    setState(() {
      _diskBytes = disk;
      _imageBytes = _imageCache.currentSizeBytes;
      _memoryCount = ref.read(memoryCacheProvider).length;
      _loading = false;
    });
  }

  Future<void> _clearImageCache() async {
    _imageCache.clear();
    _imageCache.clearLiveImages();
    await _refresh();
    if (mounted) _toast(context.tr('图片缓存已清除'));
  }

  Future<void> _clearMemoryCache() async {
    ref.read(memoryCacheProvider).clear();
    await _refresh();
    if (mounted) _toast(context.tr('内存缓存已清除'));
  }

  Future<void> _clearDiskCache() async {
    await ref.read(diskCacheProvider).clear();
    await _refresh();
    if (mounted) _toast(context.tr('磁盘缓存已清除'));
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('清除全部数据')),
        content: Text(dialogContext.tr('确定清除本机全部缓存数据吗？仅影响本机，不会删除服务器上的数据。')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('取消')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('清除')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(diskCacheProvider).clear();
    ref.read(memoryCacheProvider).clear();
    _imageCache.clear();
    _imageCache.clearLiveImages();
    await _refresh();
    if (mounted) _toast(context.tr('已清除全部缓存'));
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('数据管理'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: <Widget>[
          ContentWidth(
            maxWidth: 760,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: <Widget>[
                    _CacheRow(
                      label: context.tr('图片缓存（内存）'),
                      sizeLabel: _loading
                          ? context.tr('统计中…')
                          : _formatBytes(_imageBytes),
                      onClear: _clearImageCache,
                    ),
                    _CardDivider(),
                    _CacheRow(
                      label: context.tr('内存缓存（页面数据）'),
                      sizeLabel: context.tr('{count} 项', {
                        'count': _memoryCount,
                      }),
                      onClear: _clearMemoryCache,
                    ),
                    _CardDivider(),
                    _CacheRow(
                      label: context.tr('磁盘缓存'),
                      sizeLabel: _loading
                          ? context.tr('统计中…')
                          : _formatBytes(_diskBytes),
                      onClear: _clearDiskCache,
                    ),
                    _CardDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  context.tr('清除全部'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  context.tr('清空本机全部缓存数据'),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _confirmClearAll,
                            child: Text(context.tr('全部清除')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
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

class _CacheRow extends StatelessWidget {
  const _CacheRow({
    required this.label,
    required this.sizeLabel,
    required this.onClear,
  });

  final String label;
  final String sizeLabel;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          Text(
            sizeLabel,
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
          ),
          TextButton(onPressed: onClear, child: Text(context.tr('清除'))),
        ],
      ),
    );
  }
}

/// 与原生一致的占用文案：未缓存 / KB / MB。
String _formatBytes(int bytes) {
  if (bytes <= 0) return L10n.tr('未缓存');
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}
