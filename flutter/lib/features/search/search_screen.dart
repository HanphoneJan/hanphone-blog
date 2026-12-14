import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/search/search_history_store.dart';
import '../../core/search/search_suggest_cache.dart';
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
  void initState() {
    super.initState();
    // 搜索记录只存本机（ApplicationSupport 目录，不在 cache/ 下）
    SearchHistoryStore.instance.load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// 提交搜索（回车 / 点词条）才记历史 + 上报统计；防抖自动搜不算一次「搜索」
  void _remember(String word) {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return;
    SearchHistoryStore.instance.add(trimmed);
    ref.read(searchRepositoryProvider).recordKeyword(trimmed);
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
    if (trimmed.isEmpty) return;
    _remember(trimmed);
    setState(() => _query = trimmed);
  }

  /// 点历史词 / 热词：填入搜索框并立即搜索
  void _pickWord(String word) {
    _debounce?.cancel();
    _controller.text = word;
    _controller.selection = TextSelection.collapsed(offset: word.length);
    _remember(word);
    setState(() => _query = word);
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
          // 48 高、上下各留 8：32dp 的 chip 在 32dp 槽位里按自身高度居中。
          // chip 必须 shrinkWrap + 标准密度 + 只留横向 padding，否则默认点按区域
          // 会把 32dp 内容挤进更矮的槽位，文字出现「上 13 / 下 4」的下沉。
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _types.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final type = _types[index];
                return Center(
                  child: FilterChip(
                    label: Text(context.tr(type.$2)),
                    selected: _type == type.$1,
                    onSelected: (_) => setState(() => _type = type.$1),
                    // 关闭选中勾：勾会把 chip 撑高变宽，5 个类型在 360dp 宽上排不下
                    showCheckmark: false,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(
                        color: _type == type.$1
                            ? Colors.transparent
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.standard,
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: async == null
                ? _SearchDiscovery(onPick: _pickWord)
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

/// 未输入关键词时的发现区：搜索记录（本机）+ 猜你想搜（真热搜）。
///
/// 记录为空整块不显示；热搜取不到（404 / 网络失败 / 空）整块不显示，不弹错。
class _SearchDiscovery extends ConsumerWidget {
  const _SearchDiscovery({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hot = ref.watch(searchHotProvider);
    return ValueListenableBuilder<List<String>>(
      valueListenable: SearchHistoryStore.instance.words,
      builder: (context, history, child) {
        final hotWords = hot.maybeWhen(
          data: (words) => words,
          orElse: () => SearchSuggestCache.isFresh
              ? SearchSuggestCache.words
              : const <String>[],
        );
        final hotLoading = hot.isLoading && hotWords.isEmpty;
        if (history.isEmpty && hotWords.isEmpty && !hotLoading) {
          return Center(
            child: AppEmptyView(message: context.tr('输入关键词，按回车搜索')),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            if (history.isNotEmpty) ...<Widget>[
              // 标题行 28dp：清空改成图标按钮，不再用会撑高的文字按钮
              Row(
                children: <Widget>[
                  Text(
                    context.tr('搜索记录'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      onPressed: () => SearchHistoryStore.instance.clear(),
                      tooltip: context.tr('清空搜索记录'),
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      style: IconButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(28, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: theme.colorScheme.onSurfaceVariant,
                      ),
                      icon: const Icon(Icons.delete_sweep_outlined),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _WordChips(
                words: history,
                onPick: onPick,
                onRemove: (word) => SearchHistoryStore.instance.remove(word),
              ),
              const SizedBox(height: 24),
            ],
            if (hotWords.isNotEmpty) ...<Widget>[
              Text(
                context.tr('猜你想搜'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              _WordChips(words: hotWords, onPick: onPick),
            ] else if (hotLoading) ...<Widget>[
              // 占位胶囊：热搜在路上时先把版式撑住，避免「空白一下再蹦出来」
              Text(
                context.tr('猜你想搜'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  SkeletonBox(width: 52, height: 32, radius: 16),
                  SkeletonBox(width: 64, height: 32, radius: 16),
                  SkeletonBox(width: 78, height: 32, radius: 16),
                  SkeletonBox(width: 56, height: 32, radius: 16),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// 词条 chips：32dp 高、圆角 16、灰底；[onRemove] 非空时带 ✕（搜索记录可单条删）。
class _WordChips extends StatelessWidget {
  const _WordChips({required this.words, required this.onPick, this.onRemove});

  final List<String> words;
  final ValueChanged<String> onPick;
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final word in words)
          Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onPick(word),
              child: SizedBox(
                height: 32,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.only(
                        left: 12,
                        right: onRemove == null ? 12 : 4,
                      ),
                      child: Text(
                        word,
                        maxLines: 1,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (onRemove != null)
                      InkResponse(
                        onTap: () => onRemove!(word),
                        radius: 14,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6, left: 2),
                          child: Icon(
                            Icons.close_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
