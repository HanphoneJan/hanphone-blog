import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import '../../data/model/search_result.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';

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

final searchProvider =
    FutureProvider.autoDispose.family<List<SearchResultItem>, SearchQuery>(
  (ref, query) async {
    if (query.query.trim().isEmpty) return const <SearchResultItem>[];
    return ref.watch(searchRepositoryProvider).search(
          query.query.trim(),
          type: query.type.isEmpty ? null : query.type,
        );
  },
);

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
    if (trimmed.isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = trimmed);
    });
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
      ref.read(linkOpenerProvider).open(Uri.parse(url));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('暂不支持打开该结果')),
    );
  }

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
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          decoration: const InputDecoration(
            hintText: '搜索文章、随笔、项目、文库',
            border: InputBorder.none,
            isDense: true,
          ),
        ),
        actions: <Widget>[
          if (_controller.text.isNotEmpty)
            IconButton(
              onPressed: () {
                _controller.clear();
                _debounce?.cancel();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close_rounded),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Row(
              children: <Widget>[
                for (final type in _types)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(type.$2),
                      selected: _type == type.$1,
                      onSelected: (_) {
                        setState(() => _type = type.$1);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: async == null
                ? Center(
                    child: Text(
                      '输入关键词开始搜索',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : async.when(
                    loading: () => const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    error: (error, stackTrace) => AppErrorView(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(
                        searchProvider(
                          SearchQuery(query: _query, type: _type),
                        ),
                      ),
                    ),
                    data: (items) {
                      if (items.isEmpty) {
                        return const Center(
                          child: AppEmptyView(message: '没有找到相关内容'),
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: items.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1, indent: 16, endIndent: 16),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return ContentWidth(
                            maxWidth: 860,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: _SearchResultTile(
                              item: item,
                              keyword: _query,
                              onTap: () => _openResult(item),
                            ),
                          );
                        },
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
  const _SearchResultTile({
    required this.item,
    required this.keyword,
    required this.onTap,
  });

  final SearchResultItem item;
  final String keyword;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final snippet = item.snippet ?? item.description ?? '';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                TypeBadgeCompact(label: item.typeLabel),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title.isEmpty ? '无标题' : item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (snippet.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              HighlightedText(
                text: snippet,
                keyword: keyword,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.55,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class HighlightedText extends StatelessWidget {
  const HighlightedText({
    super.key,
    required this.text,
    required this.keyword,
    this.style,
  });

  final String text;
  final String keyword;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyMedium;
    final query = keyword.trim();
    if (query.isEmpty) {
      return Text(text, style: baseStyle, maxLines: 3, overflow: TextOverflow.ellipsis);
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: text.substring(start, index)));
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + query.length),
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      start = index + query.length;
    }
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class TypeBadgeCompact extends StatelessWidget {
  const TypeBadgeCompact({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.primary,
            ),
      ),
    );
  }
}
