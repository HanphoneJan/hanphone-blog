import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/url.dart';
import '../../data/model/search_result.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/search_field.dart';

class SearchQuery {
  const SearchQuery({required this.query, this.type = ''});

  final String query;
  final String type;

  @override
  bool operator ==(Object other) =>
      other is SearchQuery && other.query == query && other.type == type;

  @override
  int get hashCode => Object.hash(query, type);
}

final searchProvider = FutureProvider.autoDispose
    .family<List<SearchResultItem>, SearchQuery>((ref, query) async {
      if (query.query.trim().isEmpty) return const <SearchResultItem>[];
      return ref
          .watch(searchRepositoryProvider)
          .search(
            query.query.trim(),
            type: query.type.isEmpty ? null : query.type,
          );
    });

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String _type = '';

  static const List<(String, String)> _types = <(String, String)>[
    ('', '全部'),
    ('BLOG', '博客'),
    ('ESSAY', '随笔'),
    ('PROJECT', '项目'),
    ('DOC', '文档'),
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    // 立即重建以更新清除按钮，防抖只控制请求。
    setState(() {
      if (trimmed.isEmpty) _query = '';
    });
    if (trimmed.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = trimmed);
    });
  }

  void _submit() {
    _debounce?.cancel();
    final trimmed = _controller.text.trim();
    setState(() => _query = trimmed);
  }

  void _openResult(SearchResultItem item) {
    final type = item.contentType.toUpperCase();
    if (type == 'BLOG' && item.id > 0) {
      context.push('/blog/${item.id}');
      return;
    }
    if (type == 'ESSAY' && item.id > 0) {
      context.push('/essays/${item.id}');
      return;
    }
    final url = item.url;
    if (url != null && url.isNotEmpty) {
      final normalized = normalizeHttpUrl(url);
      unawaited(
        ref.read(linkOpenerProvider).open(Uri.parse(normalized)).then((ok) {
          if (!ok && mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(context.tr('无法打开该链接'))));
          }
        }),
      );
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('暂不支持打开该结果'))));
  }

  String _emptyLabel(BuildContext context, String type) => switch (type) {
    'BLOG' => context.tr('没有找到相关博客'),
    'ESSAY' => context.tr('没有找到相关随笔'),
    'PROJECT' => context.tr('没有找到相关项目'),
    'DOC' => context.tr('没有找到相关文档'),
    _ => context.tr('没有找到相关内容'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasQuery = _query.isNotEmpty;
    final async = hasQuery
        ? ref.watch(searchProvider(SearchQuery(query: _query, type: _type)))
        : null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SearchField(
                controller: _controller,
                onChanged: _onChanged,
                onSubmitted: (_) => _submit(),
                placeholder: context.tr('搜索博客 / 随笔 / 文档…'),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              itemCount: _types.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final type = _types[index];
                return FilterChip(
                  label: Text(context.tr(type.$2)),
                  selected: _type == type.$1,
                  onSelected: (_) => setState(() => _type = type.$1),
                );
              },
            ),
          ),
          Expanded(
            child: async == null
                ? Center(
                    child: AppEmptyView(message: context.tr('输入关键词，按回车搜索')),
                  )
                : async.when(
                    loading: () => const _SearchSkeleton(),
                    error: (error, stackTrace) => RefreshIndicator(
                      onRefresh: () async => ref.invalidate(
                        searchProvider(SearchQuery(query: _query, type: _type)),
                      ),
                      child: ListView(
                        children: <Widget>[
                          AppErrorView(
                            message: error.toString(),
                            onRetry: () => ref.invalidate(
                              searchProvider(
                                SearchQuery(query: _query, type: _type),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    data: (items) {
                      if (items.isEmpty) {
                        return RefreshIndicator(
                          onRefresh: () async => ref.invalidate(
                            searchProvider(
                              SearchQuery(query: _query, type: _type),
                            ),
                          ),
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: <Widget>[
                              AppEmptyView(
                                message: _emptyLabel(context, _type),
                              ),
                            ],
                          ),
                        );
                      }
                      return RefreshIndicator(
                        onRefresh: () async => ref.invalidate(
                          searchProvider(
                            SearchQuery(query: _query, type: _type),
                          ),
                        ),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: items.length,
                          separatorBuilder: (context, index) => Divider(
                            height: 0.5,
                            thickness: 0.5,
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.15,
                            ),
                          ),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return ContentWidth(
                              maxWidth: 860,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: _SearchResultTile(
                                key: ValueKey<String>(
                                  '${item.contentType}-${item.id}',
                                ),
                                item: item,
                                onTap: () => _openResult(item),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({super.key, required this.item, required this.onTap});

  final SearchResultItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = (item.snippet?.trim().isNotEmpty ?? false)
        ? item.snippet!.trim()
        : (item.description ?? '');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                item.typeLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.title.isEmpty ? context.tr('无标题') : item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (summary.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchSkeleton extends StatelessWidget {
  const _SearchSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: <Widget>[
        ContentWidth(
          maxWidth: 860,
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (var index = 0; index < 8; index++) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SkeletonBox(width: 40, height: 18, radius: 6),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SkeletonBox(height: 14, radius: 4),
                            SizedBox(height: 6),
                            FractionallySizedBox(
                              widthFactor: 0.7,
                              child: SkeletonBox(height: 12, radius: 4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: scheme.outline.withValues(alpha: 0.15),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
