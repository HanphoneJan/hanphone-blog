import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_guard.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../data/model/doc.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/search_field.dart';
import '../../ui/components/user_widgets.dart';
import '../bookmark/bookmark_store.dart';

final FutureProvider<List<Doc>> docsProvider =
    FutureProvider.autoDispose<List<Doc>>(
      (ref) => ref.watch(docRepositoryProvider).list(),
    );

/// 文库：文件夹浏览 + 名称搜索 + 类型筛选（对齐原生 `DocsScreen`）。
class DocsScreen extends ConsumerStatefulWidget {
  const DocsScreen({super.key});

  @override
  ConsumerState<DocsScreen> createState() => _DocsScreenState();
}

class _DocsScreenState extends ConsumerState<DocsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _ext = '';
  List<String> _path = const <String>[];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isSearching => _query.trim().isNotEmpty || _ext.isNotEmpty;

  bool _matchesExt(Doc doc, String ext) {
    if (ext == '.html') return doc.ext == '.html' || doc.ext == '.htm';
    if (ext == '.docx') return doc.ext == '.docx' || doc.ext == '.doc';
    return doc.ext == ext;
  }

  List<Doc> _applyFilters(List<Doc> all) {
    final query = _query.trim().toLowerCase();
    return all
        .where((doc) {
          if (_ext.isNotEmpty && !_matchesExt(doc, _ext)) return false;
          if (query.isEmpty) return true;
          final base = doc.filename.split('/').last;
          final dot = base.lastIndexOf('.');
          final name = (dot > 0 ? base.substring(0, dot) : base).toLowerCase();
          final relativePath = doc.folderSegments.join('/').toLowerCase();
          return name.contains(query) || relativePath.contains(query);
        })
        .toList(growable: false);
  }

  bool _underPath(Doc doc) {
    final segments = doc.folderSegments;
    if (segments.length < _path.length) return false;
    for (var index = 0; index < _path.length; index++) {
      if (segments[index] != _path[index]) return false;
    }
    return true;
  }

  int _compareDocs(Doc a, Doc b) =>
      _displayTitle(a).toLowerCase().compareTo(_displayTitle(b).toLowerCase());

  String _displayTitle(Doc doc) {
    final base = doc.filename.split('/').last;
    final index = base.lastIndexOf('.');
    final name = index > 0 ? base.substring(0, index) : base;
    return name.trim().isEmpty ? doc.displayName : name;
  }

  List<_DocEntry> _entries(List<Doc> all) {
    if (_isSearching) {
      final files = _applyFilters(all).toList()..sort(_compareDocs);
      return <_DocEntry>[for (final doc in files) _FileEntry(doc)];
    }

    final folders = <String>{};
    final files = <Doc>[];
    for (final doc in all.where(_underPath)) {
      final segments = doc.folderSegments;
      if (segments.length > _path.length) {
        folders.add(segments[_path.length]);
      } else {
        files.add(doc);
      }
    }
    final folderNames = folders.toList()..sort();
    files.sort(_compareDocs);
    return <_DocEntry>[
      for (final name in folderNames)
        _FolderEntry(name: name, count: _folderCount(all, name)),
      for (final doc in files) _FileEntry(doc),
    ];
  }

  int _folderCount(List<Doc> all, String name) => all
      .where(
        (doc) =>
            doc.folderSegments.length > _path.length &&
            doc.folderSegments[_path.length] == name,
      )
      .length;

  List<(String, String, int)> _extOptions(List<Doc> docs) {
    int count(String ext) => ext.isEmpty
        ? docs.length
        : docs.where((d) => _matchesExt(d, ext)).length;
    return <(String, String, int)>[
      ('', '全部', count('')),
      ('.docx', 'Word', count('.docx')),
      ('.pdf', 'PDF', count('.pdf')),
      ('.md', 'MD', count('.md')),
      ('.html', 'HTML', count('.html')),
    ];
  }

  Future<void> _refresh() async {
    ref.invalidate(docsProvider);
    try {
      await ref.read(docsProvider.future);
    } catch (_) {
      // 错误态由 provider 负责展示。
    }
  }

  Future<void> _open(Doc doc) async {
    // 列表只上报一次浏览量（预览页不再重复上报）。
    ref.read(docRepositoryProvider).reportView(doc.docId);
    if (doc.isMarkdown) {
      context.push(
        '/docs/preview'
        '?url=${Uri.encodeComponent(doc.fileUrl)}'
        '&title=${Uri.encodeComponent(doc.displayName)}'
        '&docId=${Uri.encodeComponent(doc.docId)}',
      );
      return;
    }
    // HTML / PDF / DOCX 一律交给系统浏览器（不使用 WebView）。
    final uri = Uri.tryParse(doc.fileUrl);
    if (uri == null) {
      _toast(context.tr('文件链接无效'));
      return;
    }
    final openFailed = context.tr('无法打开文件');
    final opened = await ref.read(linkOpenerProvider).open(uri);
    if (!opened && mounted) _toast(openFailed);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _enterFolder(String name) {
    setState(() {
      _path = <String>[..._path, name];
      _query = '';
      _ext = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(docsProvider);
    final docs = async.value ?? const <Doc>[];
    final entries = _entries(docs);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('文库'))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(child: _buildHeader(docs)),
            if (async.isLoading && docs.isEmpty)
              _buildSkeleton()
            else if (async.hasError && docs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: AppErrorView(
                    message: async.error.toString(),
                    onRetry: () => ref.invalidate(docsProvider),
                  ),
                ),
              )
            else if (docs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: AppEmptyView(message: context.tr('暂无文件'))),
              )
            else if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: AppEmptyView(
                    message: _isSearching
                        ? context.tr('未找到匹配的文件')
                        : context.tr('暂无文件'),
                  ),
                ),
              )
            else
              _buildList(entries),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(List<Doc> docs) {
    final options = _extOptions(docs);
    return ContentWidth(
      maxWidth: 900,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SearchField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            placeholder: context.tr('搜索文件…'),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (final option in options)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text('${context.tr(option.$2)} ${option.$3}'),
                      selected: _ext == option.$1,
                      onSelected: (_) => setState(() => _ext = option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (!_isSearching && _path.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: _Breadcrumb(
                path: _path,
                onRoot: () => setState(() => _path = const <String>[]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkeleton() {
    return SliverList.builder(
      itemCount: 8,
      itemBuilder: (context, index) => ContentWidth(
        maxWidth: 900,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              const SkeletonBox(width: 34, height: 34, radius: 6),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SkeletonBox(height: 14, radius: 4),
                    const SizedBox(height: 6),
                    const FractionallySizedBox(
                      widthFactor: 0.4,
                      child: SkeletonBox(height: 10, radius: 4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<_DocEntry> entries) {
    final scheme = Theme.of(context).colorScheme;
    return SliverList.builder(
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final row = switch (entry) {
          _FolderEntry(:final name, :final count) => _FolderRow(
            name: name,
            count: count,
            onTap: () => _enterFolder(name),
          ),
          _FileEntry(:final doc) => _FileRow(
            doc: doc,
            title: _displayTitle(doc),
            onTap: () => _open(doc),
          ),
        };
        return ContentWidth(
          maxWidth: 900,
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              row,
              Divider(
                height: 1,
                thickness: 1,
                color: scheme.outline.withValues(alpha: 0.1),
              ),
            ],
          ),
        );
      },
    );
  }
}

sealed class _DocEntry {
  const _DocEntry();
}

class _FolderEntry extends _DocEntry {
  const _FolderEntry({required this.name, required this.count});

  final String name;
  final int count;
}

class _FileEntry extends _DocEntry {
  const _FileEntry(this.doc);

  final Doc doc;
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onRoot});

  final List<String> path;
  final VoidCallback onRoot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          InkWell(
            onTap: onRoot,
            child: Text(
              context.tr('全部文档'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
              ),
            ),
          ),
          for (var index = 0; index < path.length; index++) ...<Widget>[
            Icon(
              Icons.chevron_right_outlined,
              size: 16,
              color: scheme.outline.withValues(alpha: 0.4),
            ),
            Text(
              path[index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: index == path.length - 1
                    ? scheme.onSurface
                    : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 文件夹行：34×34 primaryContainer 方块 + 📁 + 名称 + “N 篇”。
class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.name,
    required this.count,
    required this.onTap,
  });

  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: const Text('📁', style: TextStyle(fontSize: 17)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              context.tr('{count} 篇', {'count': count}),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
            Icon(
              Icons.chevron_right_outlined,
              size: 24,
              color: scheme.outline.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// 文件行：34×34 彩色类型徽标 + 标题 + 日期 + 收藏按钮。
class _FileRow extends ConsumerWidget {
  const _FileRow({required this.doc, required this.title, required this.onTap});

  final Doc doc;
  final String title;
  final VoidCallback onTap;

  (Color, String) _typeStyle(ColorScheme scheme) {
    return switch (doc.ext) {
      '.docx' || '.doc' => (const Color(0xFF2196F3), 'DOC'),
      '.pdf' => (const Color(0xFFF44336), 'PDF'),
      '.md' => (const Color(0xFF4CAF50), 'MD'),
      '.html' || '.htm' => (const Color(0xFFFF9800), 'HTML'),
      _ => (scheme.outline, doc.typeLabel.toUpperCase()),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (color, label) = _typeStyle(scheme);
    final bookmarked =
        ref.watch(bookmarkStoreProvider).value?.contains('DOC:${doc.docId}') ??
        false;
    final date = doc.createTime.length >= 10
        ? doc.createTime.substring(0, 10)
        : doc.createTime;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 4, top: 10, bottom: 10),
        child: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      if (doc.recommend) ...<Widget>[
                        const SizedBox(width: 4),
                        const RecommendStar(size: 14),
                      ],
                    ],
                  ),
                  if (date.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      date,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: bookmarked ? context.tr('取消收藏') : context.tr('收藏'),
              style: IconButton.styleFrom(
                minimumSize: const Size(40, 40),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () async {
                if (!ensureSignedIn(
                  context,
                  ref,
                  message: context.tr('登录后才能收藏'),
                )) {
                  return;
                }
                try {
                  await ref
                      .read(bookmarkStoreProvider.notifier)
                      .toggle('DOC', doc.docId);
                } catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error.toString())));
                }
              },
              icon: Icon(
                bookmarked ? Icons.bookmark : Icons.bookmark_border,
                size: 24,
                color: bookmarked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
