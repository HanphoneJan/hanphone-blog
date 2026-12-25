import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/breakpoints.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/blog.dart';
import '../../data/model/essay.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/list_footer.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/search_field.dart';
import '../../core/search/search_suggest_cache.dart';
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
  bool _showFilter = false;

  @override
  void initState() {
    super.initState();
    // 预取「猜你想搜」：接口经 CDN 单程 1.5–2s，首页先拿一次，进搜索页时直接命中缓存
    unawaited(ref.read(searchHotProvider.future));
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
      child: Stack(
        children: <Widget>[
          RefreshIndicator(
            onRefresh: refresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: _HomeHeader(
                      onFilter: () =>
                          setState(() => _showFilter = !_showFilter),
                      filterActive: filter.hasContentFilter,
                    ),
                  ),
                ),
                if (filter.hasContentFilter && data != null)
                  SliverToBoxAdapter(
                    child: ContentWidth(
                      maxWidth: maxWidth,
                      child: _ActiveFilters(filter: filter, data: data),
                    ),
                  ),
                if (filter.mode == 'latest' && !filter.hasContentFilter)
                  SliverToBoxAdapter(
                    child: ContentWidth(
                      maxWidth: maxWidth,
                      child: HomeEntryGrid(
                        columns: breakpoint.isCompact ? 3 : 6,
                      ),
                    ),
                  ),
                ...async.when<List<Widget>>(
                  loading: () => <Widget>[
                    SliverToBoxAdapter(
                      child: ContentWidth(
                        maxWidth: maxWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: SectionHeader(title: context.tr('最近随笔')),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: _recentEssayHeight(context),
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: 4,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (context, index) => SkeletonBox(
                                  width: 220,
                                  height: _recentEssayHeight(context),
                                  radius: 12,
                                ),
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
                          padding: const EdgeInsets.only(top: 8, bottom: 10),
                          child: SectionHeader(title: context.tr('最新文章')),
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
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SectionHeader(title: context.tr('最新文章')),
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
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: Builder(
                      builder: (context) {
                        final data = async.value;
                        if (data == null) {
                          return const SizedBox(height: 28);
                        }
                        return ListFooter(
                          loadingMore: data.loadingMore,
                          hasMore: data.hasMore,
                          showText: data.blogs.isNotEmpty,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 遮罩淡入淡出；收起时 IgnorePointer 掉，不挡内容
          Positioned(
            top: 60,
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_showFilter,
              child: AnimatedOpacity(
                opacity: _showFilter ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _showFilter = false),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
          // 筛选面板：高度展开/收起 + 淡入淡出，对齐原生 AnimatedVisibility(expandVertically)
          Positioned(
            top: 60,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_showFilter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                reverseDuration: const Duration(milliseconds: 150),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: _showFilter
                    ? _FilterPanel(
                        key: const ValueKey<String>('filter-open'),
                        filter: filter,
                        data: data,
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('filter-closed'),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildContent(
    HomeData data,
    HomeFilter filter,
    AppBreakpoint breakpoint,
  ) {
    final maxWidth = breakpoint.contentMaxWidth;
    if (filter.isArchive) {
      return _buildArchive(data, filter, maxWidth);
    }
    return <Widget>[
      if (!filter.hasContentFilter && data.recentEssays.isNotEmpty)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SectionHeader(
                    title: context.tr('最近随笔'),
                    trailing: _SeeAllLink(onTap: () => context.go('/essays')),
                  ),
                ),
                SizedBox(
                  height: _recentEssayHeight(context),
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
      if (!filter.hasContentFilter)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SectionHeader(title: context.tr('最新文章')),
            ),
          ),
        ),
      if (data.blogs.isEmpty)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: AppEmptyView(message: context.tr('暂无文章')),
          ),
        )
      else
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            return ContentWidth(
              maxWidth: maxWidth,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: ArticleCard(blog: data.blogs[index]),
            );
          }, childCount: data.blogs.length),
        ),
    ];
  }

  List<Widget> _buildArchive(
    HomeData data,
    HomeFilter filter,
    double maxWidth,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final years = filter.year != null
        ? <String>[filter.year!]
        : (data.archive.keys.toList()..sort((a, b) => b.compareTo(a)));
    final yearBlogs = <String, List<Blog>>{
      for (final year in years)
        year: sortBlogs(data.archive[year] ?? const <Blog>[], filter.sort),
    };
    if (years.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: AppEmptyView(message: context.tr('还没有内容')),
          ),
        ),
      ];
    }
    return <Widget>[
      for (final year in years) ...<Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: <Widget>[
                  Text(
                    year,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    context.tr('（{count} 篇）', {
                      'count': yearBlogs[year]?.length ?? 0,
                    }),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final blogs = sortBlogs(
              data.archive[year] ?? const <Blog>[],
              filter.sort,
            );
            final blog = blogs[index];
            return ContentWidth(
              maxWidth: maxWidth,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: <Widget>[
                  InkWell(
                    onTap: () => context.push('/blog/${blog.id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              blog.title.isEmpty
                                  ? context.tr('无标题')
                                  : blog.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            formatDate(blog.createTime),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(color: scheme.outline.withValues(alpha: 0.15)),
                ],
              ),
            );
          }, childCount: data.archive[year]?.length ?? 0),
        ),
      ],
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
    return SearchField(
      placeholder: context.tr('搜索博客、随笔、文档…'),
      readOnly: true,
      onTap: onTap,
      trailing: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          IconButton(
            onPressed: onFilter,
            tooltip: context.tr('筛选'),
            padding: EdgeInsets.zero,
            iconSize: 20,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            style: IconButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(40, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Icon(
              Icons.format_list_bulleted_outlined,
              color: filterActive ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          if (filterActive)
            Positioned(
              right: 7,
              top: 7,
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
              context.tr('全部'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Icon(
              Icons.chevron_right_outlined,
              size: 16,
              color: theme.colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPanel extends ConsumerWidget {
  const _FilterPanel({super.key, required this.filter, required this.data});

  final HomeFilter filter;
  final HomeData? data;

  void _update(WidgetRef ref, HomeFilter next) {
    ref.read(homeFilterProvider.notifier).update(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final types = data?.types ?? const <BlogType>[];
    final tags = data?.tags ?? const <Tag>[];
    final archive = data?.archive ?? const <String, List<Blog>>{};
    final years = archive.keys.toList()..sort((a, b) => b.compareTo(a));

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
          fontWeight: FontWeight.w500,
        ),
      ),
    );

    Widget horizontalChips(List<Widget> chips) => SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) => chips[index],
      ),
    );

    return Container(
      color: scheme.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          label(context.tr('视图')),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: <Widget>[
              FilterChip(
                label: Text(context.tr('最新')),
                selected: filter.mode == 'latest',
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: 'latest',
                    sort: filter.sort,
                    typeId: filter.typeId,
                    tagId: filter.tagId,
                  ),
                ),
              ),
              FilterChip(
                label: Text(context.tr('归档')),
                selected: filter.mode == 'archive',
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: 'archive',
                    sort: filter.sort,
                    typeId: filter.typeId,
                    tagId: filter.tagId,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          label(context.tr('排序')),
          const SizedBox(height: 6),
          horizontalChips(<Widget>[
            for (final option in <(String, String)>[
              ('newest', '最新发布'),
              ('oldest', '最早发布'),
              ('recommend', '推荐优先'),
              ('mostViewed', '最多阅读'),
              ('leastViewed', '最少阅读'),
            ])
              FilterChip(
                label: Text(context.tr(option.$2)),
                selected: filter.sort == option.$1,
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: filter.mode,
                    sort: option.$1,
                    typeId: filter.typeId,
                    tagId: filter.tagId,
                    year: filter.year,
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          label(context.tr('分类')),
          const SizedBox(height: 6),
          horizontalChips(<Widget>[
            FilterChip(
              label: Text(context.tr('全部')),
              selected: filter.typeId == null,
              onSelected: (_) => _update(
                ref,
                HomeFilter(
                  mode: filter.mode,
                  sort: filter.sort,
                  tagId: filter.tagId,
                  year: filter.year,
                ),
              ),
            ),
            for (final type in types)
              FilterChip(
                selected: filter.typeId == type.id,
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: filter.mode,
                    sort: filter.sort,
                    typeId: type.id,
                    year: filter.year,
                  ),
                ),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_parseHexColor(type.color) != null) ...<Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _parseHexColor(type.color),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(type.name),
                  ],
                ),
              ),
          ]),
          const SizedBox(height: 8),
          label(context.tr('标签')),
          const SizedBox(height: 6),
          horizontalChips(<Widget>[
            FilterChip(
              label: Text(context.tr('全部标签')),
              selected: filter.tagId == null,
              onSelected: (_) => _update(
                ref,
                HomeFilter(
                  mode: filter.mode,
                  sort: filter.sort,
                  typeId: filter.typeId,
                  year: filter.year,
                ),
              ),
            ),
            for (final tag in tags)
              FilterChip(
                label: Text(tag.name),
                selected: filter.tagId == tag.id,
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: filter.mode,
                    sort: filter.sort,
                    tagId: tag.id,
                    year: filter.year,
                  ),
                ),
              ),
          ]),
          if (filter.isArchive && years.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            label(context.tr('年份')),
            const SizedBox(height: 6),
            horizontalChips(<Widget>[
              FilterChip(
                label: Text(context.tr('全部年份')),
                selected: filter.year == null,
                onSelected: (_) => _update(
                  ref,
                  HomeFilter(
                    mode: filter.mode,
                    sort: filter.sort,
                    typeId: filter.typeId,
                    tagId: filter.tagId,
                  ),
                ),
              ),
              for (final year in years)
                FilterChip(
                  label: Text('$year · ${archive[year]?.length ?? 0}'),
                  selected: filter.year == year,
                  onSelected: (_) => _update(
                    ref,
                    HomeFilter(
                      mode: filter.mode,
                      sort: filter.sort,
                      typeId: filter.typeId,
                      tagId: filter.tagId,
                      year: year,
                    ),
                  ),
                ),
            ]),
          ],
          if (filter.hasActiveFilter) ...<Widget>[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => ref.read(homeFilterProvider.notifier).clear(),
                icon: const Icon(Icons.close, size: 16),
                label: Text(context.tr('重置筛选')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Color? _parseHexColor(String? value) {
  final raw = value?.trim().replaceFirst('#', '');
  if (raw == null || raw.isEmpty) return null;
  final hex = raw.length == 6 ? 'FF$raw' : raw;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? null : Color(parsed);
}

class _ActiveFilters extends ConsumerWidget {
  const _ActiveFilters({required this.filter, required this.data});

  final HomeFilter filter;
  final HomeData data;

  String _typeName() {
    for (final type in data.types) {
      if (type.id == filter.typeId) return type.name;
    }
    return L10n.tr('分类');
  }

  String _tagName() {
    for (final tag in data.tags) {
      if (tag.id == filter.tagId) return tag.name;
    }
    return L10n.tr('标签');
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
          if (filter.typeId != null)
            _FilterChip(
              label: context.tr('分类：{name}', {'name': _typeName()}),
              onDeleted: controller.clearType,
            ),
          if (filter.tagId != null)
            _FilterChip(
              label: context.tr('标签：{name}', {'name': _tagName()}),
              onDeleted: controller.clearTag,
            ),
          if (filter.year != null && filter.isArchive)
            _FilterChip(
              label: context.tr('{year} 年', {'year': filter.year}),
              onDeleted: controller.clearYear,
            ),
          ActionChip(
            label: Text(context.tr('清除')),
            onPressed: controller.clear,
          ),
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

/// 最近随笔卡片高度随系统/自定义文本缩放增长，避免 140% 时正文被卡片裁掉。
double _recentEssayHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return 208 + (scale - 1).clamp(0.0, 1.2) * 80;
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
        ? (essay.title.trim().isEmpty
              ? context.tr('分享了一组图片')
              : essay.title.trim())
        : essay.content.trim();
    return SizedBox(
      width: 220,
      height: _recentEssayHeight(context),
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
