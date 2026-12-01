import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/breakpoints.dart';
import '../../core/utils/format.dart';
import '../../data/model/essay.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/section_header.dart';
import 'home_controller.dart';
import 'home_data.dart';
import 'home_filter.dart';
import 'widgets/article_card.dart';
import 'widgets/entry_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 400) {
      ref.read(homeControllerProvider.notifier).loadMore();
    }
  }

  Future<void> _openFilter(HomeData? data) async {
    final current = ref.read(homeFilterProvider);
    final result = await showModalBottomSheet<HomeFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FilterSheet(current: current, data: data),
    );
    if (result != null) {
      ref.read(homeFilterProvider.notifier).update(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(homeFilterProvider);
    final async = ref.watch(homeControllerProvider);
    final data = async.value;
    final breakpoint = breakpointOf(MediaQuery.sizeOf(context).width);
    final maxWidth = breakpoint.contentMaxWidth;

    Future<void> refresh() =>
        ref.read(homeControllerProvider.notifier).refresh();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: maxWidth,
                child: _HomeHeader(
                  onFilter: () => _openFilter(data),
                  filterActive: filter.hasActiveFilter,
                ),
              ),
            ),
            if (filter.hasActiveFilter && data != null)
              SliverToBoxAdapter(
                child: ContentWidth(
                  maxWidth: maxWidth,
                  child: _ActiveFilters(filter: filter, data: data),
                ),
              ),
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: maxWidth,
                child: HomeEntryGrid(columns: breakpoint.isCompact ? 3 : 6),
              ),
            ),
            ...async.when<List<Widget>>(
              loading: () => <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const Padding(
                      padding: EdgeInsets.only(top: 8, bottom: 10),
                      child: SectionHeader(title: '最新文章'),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const ArticleSkeleton(),
                  ),
                ),
              ],
              error: (error, stackTrace) => <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SectionHeader(title: '最新文章'),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: AppErrorView(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(homeControllerProvider),
                    ),
                  ),
                ),
              ],
              data: (data) => _buildContent(data, filter, breakpoint),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildContent(
    HomeData data,
    HomeFilter filter,
    AppBreakpoint breakpoint,
  ) {
    final maxWidth = breakpoint.contentMaxWidth;
    final title = filter.isArchive
        ? '归档${filter.year == null ? '' : ' · ${filter.year}'}'
        : '最新文章';
    return <Widget>[
      if (filter.isDefault && data.recentEssays.isNotEmpty)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SectionHeader(
                    title: '最近随笔',
                    trailing: _SeeAllLink(onTap: () => context.go('/essays')),
                  ),
                ),
                SizedBox(
                  height: 208,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: data.recentEssays.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 12),
                    itemBuilder: (context, index) =>
                        _RecentEssayCard(essay: data.recentEssays[index]),
                  ),
                ),
              ],
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: ContentWidth(
          maxWidth: maxWidth,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SectionHeader(title: title),
          ),
        ),
      ),
      if (data.blogs.isEmpty)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: const AppEmptyView(message: '没有符合条件的文章'),
          ),
        )
      else
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            if (index >= data.blogs.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            return ContentWidth(
              maxWidth: maxWidth,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: ArticleCard(blog: data.blogs[index]),
            );
          }, childCount: data.blogs.length + (data.loadingMore ? 1 : 0)),
        ),
    ];
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onFilter, required this.filterActive});

  final VoidCallback onFilter;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: _SearchEntry(
        onTap: () => context.push('/search'),
        onFilter: onFilter,
        filterActive: filterActive,
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({
    required this.onTap,
    required this.onFilter,
    required this.filterActive,
  });

  final VoidCallback onTap;
  final VoidCallback onFilter;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Row(
            children: <Widget>[
              const SizedBox(width: 14),
              Icon(Icons.search, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '搜索博客、随笔、文档…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      IconButton(
                        onPressed: onFilter,
                        tooltip: '筛选',
                        padding: EdgeInsets.zero,
                        iconSize: 20,
                        splashRadius: 18,
                        icon: Icon(
                          Icons.format_list_bulleted,
                          color: filterActive
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      if (filterActive)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeeAllLink extends StatelessWidget {
  const _SeeAllLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 2, top: 2, bottom: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '全部',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: theme.colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveFilters extends ConsumerWidget {
  const _ActiveFilters({required this.filter, required this.data});

  final HomeFilter filter;
  final HomeData data;

  String _typeName() {
    for (final type in data.types) {
      if (type.id == filter.typeId) return type.name;
    }
    return '分类';
  }

  String _tagName() {
    for (final tag in data.tags) {
      if (tag.id == filter.tagId) return tag.name;
    }
    return '标签';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(homeFilterProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          if (filter.isArchive)
            _FilterChip(
              label: filter.year == null ? '归档' : '归档 ${filter.year}',
              onDeleted: controller.clearMode,
            ),
          if (filter.typeId != null)
            _FilterChip(
              label: '分类: ${_typeName()}',
              onDeleted: controller.clearType,
            ),
          if (filter.tagId != null)
            _FilterChip(
              label: '标签: ${_tagName()}',
              onDeleted: controller.clearTag,
            ),
          if (filter.year != null && filter.isArchive)
            _FilterChip(
              label: '${filter.year} 年',
              onDeleted: controller.clearYear,
            ),
          if (filter.sort != 'newest')
            _FilterChip(
              label: '排序: ${filter.sortLabel}',
              onDeleted: controller.resetSort,
            ),
          ActionChip(label: const Text('清除'), onPressed: controller.clear),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.onDeleted});

  final String label;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      label: Text(label),
      onDeleted: onDeleted,
      deleteIcon: const Icon(Icons.close_rounded, size: 15),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.current, required this.data});

  final HomeFilter current;
  final HomeData? data;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _mode = widget.current.mode;
  late String _sort = widget.current.sort;
  late int? _typeId = widget.current.typeId;
  late int? _tagId = widget.current.tagId;
  late String? _year = widget.current.year;

  List<String> get _years {
    final keys = widget.data?.archive.keys.toList() ?? <String>[];
    keys.sort((a, b) => b.compareTo(a));
    return keys;
  }

  @override
  void initState() {
    super.initState();
    if (_mode == 'archive' && _year == null && _years.isNotEmpty) {
      _year = _years.first;
    }
  }

  void _apply() {
    Navigator.of(context).pop(
      HomeFilter(
        mode: _mode,
        sort: _sort,
        typeId: _typeId,
        tagId: _tagId,
        year: _year,
      ),
    );
  }

  void _reset() {
    setState(() {
      _mode = 'latest';
      _sort = 'newest';
      _typeId = null;
      _tagId = null;
      _year = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final types = widget.data?.types ?? const [];
    final tags = widget.data?.tags ?? const [];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '筛选',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              _section('视图', <Widget>[
                _choice('最新', _mode == 'latest', () {
                  setState(() {
                    _mode = 'latest';
                    _year = null;
                  });
                }),
                _choice('归档', _mode == 'archive', () {
                  setState(() {
                    _mode = 'archive';
                    _year ??= _years.isEmpty ? null : _years.first;
                  });
                }),
              ]),
              _section('排序', <Widget>[
                for (final option in <(String, String)>[
                  ('newest', '最新'),
                  ('oldest', '最早'),
                  ('recommend', '推荐'),
                  ('mostViewed', '最多阅读'),
                  ('leastViewed', '最少阅读'),
                ])
                  _choice(option.$2, _sort == option.$1, () {
                    setState(() => _sort = option.$1);
                  }),
              ]),
              _section('分类', <Widget>[
                _choice('全部', _typeId == null, () {
                  setState(() => _typeId = null);
                }),
                for (final type in types)
                  _choice(type.name, _typeId == type.id, () {
                    setState(() {
                      _typeId = type.id;
                      _tagId = null;
                    });
                  }),
              ]),
              _section('标签', <Widget>[
                _choice('全部', _tagId == null, () {
                  setState(() => _tagId = null);
                }),
                for (final tag in tags)
                  _choice(tag.name, _tagId == tag.id, () {
                    setState(() {
                      _tagId = tag.id;
                      _typeId = null;
                    });
                  }),
              ]),
              if (_mode == 'archive')
                _section('年份', <Widget>[
                  for (final year in _years)
                    _choice(year, _year == year, () {
                      setState(() => _year = year);
                    }),
                ]),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _reset,
                      child: const Text('重置'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _apply,
                      child: const Text('应用'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onSelected) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _RecentEssayCard extends StatelessWidget {
  const _RecentEssayCard({required this.essay});

  final Essay essay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final image = essay.images.isEmpty ? null : essay.images.first.displayUrl;
    final text = essay.content.trim().isEmpty
        ? (essay.title.trim().isEmpty ? '分享了一组图片' : essay.title.trim())
        : essay.content.trim();
    return SizedBox(
      width: 220,
      height: 208,
      child: Card(
        child: InkWell(
          onTap: () => context.push('/essays/${essay.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (image != null && image.isNotEmpty)
                RemoteImage(url: image, height: 92, borderRadius: 0),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          Text(
                            formatDate(essay.createTime),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          Icon(Icons.favorite, size: 12, color: scheme.outline),
                          Text(
                            ' ${essay.likes}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
