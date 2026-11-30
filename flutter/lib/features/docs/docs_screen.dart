import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_guard.dart';
import '../../core/platform/link_opener.dart';
import '../../data/model/doc.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';
import '../bookmark/bookmark_store.dart';

final FutureProvider<List<Doc>> docsProvider =
    FutureProvider.autoDispose<List<Doc>>(
  (ref) => ref.watch(docRepositoryProvider).list(),
);

class DocsScreen extends ConsumerStatefulWidget {
  const DocsScreen({super.key});

  @override
  ConsumerState<DocsScreen> createState() => _DocsScreenState();
}

class _DocsScreenState extends ConsumerState<DocsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _ext = '';
  List<String> _path = <String>[];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _browsing =>
      _query.isEmpty && _ext.isEmpty;

  List<Doc> _applyFilters(List<Doc> all) {
    final query = _query.trim().toLowerCase();
    return all.where((doc) {
      if (_ext.isNotEmpty && doc.ext != _ext) return false;
      if (query.isEmpty) return true;
      return doc.title.toLowerCase().contains(query) ||
          doc.filename.toLowerCase().contains(query) ||
          doc.docNamespace.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  bool _underPath(Doc doc) {
    final segments = doc.folderSegments;
    if (segments.length < _path.length) return false;
    for (var index = 0; index < _path.length; index++) {
      if (segments[index] != _path[index]) return false;
    }
    return true;
  }

  void _open(Doc doc) {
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
    ref.read(linkOpenerProvider).open(Uri.parse(doc.fileUrl));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(docsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('文库')),
      body: async.when(
        loading: () => const ContentWidth(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: <Widget>[
                SkeletonBox(height: 40, radius: 20),
                SizedBox(height: 16),
                SkeletonBox(height: 56, radius: 10),
                SizedBox(height: 8),
                SkeletonBox(height: 56, radius: 10),
                SizedBox(height: 8),
                SkeletonBox(height: 56, radius: 10),
              ],
            ),
          ),
        ),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(docsProvider),
        ),
        data: (allDocs) {
          final filtered = _applyFilters(allDocs);
          final visible = _browsing
              ? filtered.where(_underPath).toList(growable: false)
              : filtered;

          final folders = <String>{};
          final files = <Doc>[];
          for (final doc in visible) {
            final segments = doc.folderSegments;
            if (_browsing && segments.length > _path.length) {
              folders.add(segments[_path.length]);
            } else if (!_browsing || segments.length == _path.length) {
              files.add(doc);
            }
          }

          return CustomScrollView(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: ContentWidth(
                  maxWidth: 900,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: '搜索文件名或目录',
                          prefixIcon: const Icon(Icons.search_rounded, size: 19),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            for (final option in _extOptions(allDocs))
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(option.$2),
                                  selected: _ext == option.$1,
                                  onSelected: (_) =>
                                      setState(() => _ext = option.$1),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_browsing) ...<Widget>[
                        const SizedBox(height: 8),
                        _Breadcrumb(
                          path: _path,
                          onTap: (index) => setState(
                            () => _path = _path.take(index).toList(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: ContentWidth(
                  maxWidth: 900,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final folder in folders)
                        _FolderRow(
                          name: folder,
                          count: visible
                              .where((doc) =>
                                  doc.folderSegments.length > _path.length &&
                                  doc.folderSegments[_path.length] == folder)
                              .length,
                          onTap: () => setState(() => _path = [..._path, folder]),
                        ),
                      if (files.isEmpty && folders.isEmpty)
                        const AppEmptyView(message: '没有找到文件')
                      else
                        for (final doc in files) _DocRow(doc: doc, onTap: () => _open(doc)),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<(String, String)> _extOptions(List<Doc> docs) {
    int count(String ext) =>
        docs.where((doc) => ext.isEmpty || doc.ext == ext).length;
    return <(String, String)>[
      ('', '全部 ${count('')}'),
      ('.md', 'MD ${count('.md')}'),
      ('.html', 'HTML ${count('.html')}'),
      ('.pdf', 'PDF ${count('.pdf')}'),
      ('.docx', 'Word ${count('.docx')}'),
    ];
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onTap});

  final List<String> path;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        InkWell(
          onTap: () => onTap(0),
          child: Text(
            '全部',
            style: theme.textTheme.bodySmall?.copyWith(
              color: path.isEmpty ? scheme.onSurfaceVariant : scheme.primary,
            ),
          ),
        ),
        for (var index = 0; index < path.length; index++) ...<Widget>[
          Icon(
            Icons.chevron_right_rounded,
            size: 15,
            color: scheme.onSurfaceVariant,
          ),
          InkWell(
            onTap: () => onTap(index + 1),
            child: Text(
              path[index],
              style: theme.textTheme.bodySmall?.copyWith(
                color: index == path.length - 1
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.folder_rounded,
              size: 26,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _DocRow extends ConsumerWidget {
  const _DocRow({required this.doc, required this.onTap});

  final Doc doc;
  final VoidCallback onTap;

  Color _badgeColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (doc.ext) {
      '.md' => scheme.primary,
      '.html' => const Color(0xFFE07A3F),
      '.pdf' => const Color(0xFFD64545),
      '.docx' || '.doc' => const Color(0xFF2F6FD0),
      _ => scheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bookmarked = ref
            .watch(bookmarkStoreProvider)
            .value
            ?.contains('DOC:${doc.docId}') ??
        false;
    final folder = doc.folderSegments.isEmpty
        ? ''
        : '${doc.folderSegments.join(' / ')} · ';
    final date = doc.createTime.length >= 10
        ? doc.createTime.substring(0, 10)
        : doc.createTime;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _badgeColor(context).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                doc.typeLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: _badgeColor(context),
                  fontWeight: FontWeight.w700,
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
                          doc.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (doc.recommend) ...<Widget>[
                        const SizedBox(width: 4),
                        const RecommendStar(size: 14),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$folder$date',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (doc.viewCount > 0)
              Text(
                '${doc.viewCount}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            IconButton(
              tooltip: bookmarked ? '取消收藏' : '收藏',
              onPressed: () async {
                if (!ensureSignedIn(context, ref, message: '登录后才能收藏')) {
                  return;
                }
                try {
                  await ref
                      .read(bookmarkStoreProvider.notifier)
                      .toggle('DOC', doc.docId);
                } catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(error.toString())),
                  );
                }
              },
              icon: Icon(
                bookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                size: 18,
                color: bookmarked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
