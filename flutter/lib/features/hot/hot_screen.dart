import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/format.dart';
import '../../data/model/hot.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/search_field.dart';
import '../../ui/components/user_widgets.dart';
import 'hot_providers.dart';

/// 对比表 / 趋势图配色（与原生 CHART_PALETTE 一致）。
const List<Color> _chartPalette = <Color>[
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFF06B6D4),
];

class HotScreen extends ConsumerStatefulWidget {
  const HotScreen({super.key});

  @override
  ConsumerState<HotScreen> createState() => _HotScreenState();
}

class _HotScreenState extends ConsumerState<HotScreen> {
  int _view = 0;
  final Set<int> _visited = <int>{0};

  void _selectView(int index) {
    setState(() {
      _view = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final normalized = ref.watch(normalizedProvider);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('热点'))),
      body: Column(
        children: <Widget>[
          _Width(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: <Widget>[
                  _ViewChip(
                    label: context.tr('热点'),
                    icon: Icons.local_fire_department_outlined,
                    selected: _view == 0,
                    onTap: () => _selectView(0),
                  ),
                  _ViewChip(
                    label: context.tr('榜单'),
                    icon: Icons.emoji_events_outlined,
                    selected: _view == 1,
                    onTap: () => _selectView(1),
                  ),
                  _ViewChip(
                    label: context.tr('对比'),
                    icon: Icons.layers_outlined,
                    selected: _view == 2,
                    onTap: () => _selectView(2),
                  ),
                  FilterChip(
                    avatar: Icon(
                      normalized ? Icons.check_outlined : Icons.close_outlined,
                      size: 16,
                    ),
                    label: Text(context.tr('名称归一')),
                    selected: normalized,
                    onSelected: (selected) =>
                        ref.read(normalizedProvider.notifier).set(selected),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _view,
              children: <Widget>[
                _visited.contains(0)
                    ? const _HotFeedTab()
                    : const SizedBox.shrink(),
                _visited.contains(1)
                    ? const _LeaderboardTab()
                    : const SizedBox.shrink(),
                _visited.contains(2)
                    ? const _CompareTab()
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewChip extends StatelessWidget {
  const _ViewChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ==================== 热点流 ====================

class _HotFeedTab extends ConsumerStatefulWidget {
  const _HotFeedTab();

  @override
  ConsumerState<_HotFeedTab> createState() => _HotFeedTabState();
}

class _HotFeedTabState extends ConsumerState<_HotFeedTab> {
  String _category = '';

  Future<void> _refresh() async {
    ref.read(hotRefreshTickProvider.notifier).bump();
    try {
      await Future.wait<Object?>(<Future<Object?>>[
        ref.read(hotOverviewProvider.future),
        ref.read(hotFeedsProvider.future),
      ]);
    } catch (_) {
      // 错误交给 AsyncValue 渲染。
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(hotOverviewProvider);
    final feeds = ref.watch(hotFeedsProvider);
    final data = feeds.value ?? const <String, List<HotFeedItem>>{};
    final totalItems = hotFeedCategories.fold<int>(
      0,
      (sum, category) => sum + (data[category]?.length ?? 0),
    );

    return Column(
      children: <Widget>[
        if (overview.value != null)
          _Width(child: _OverviewLine(overview: overview.value!)),
        _Width(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: <Widget>[
                _FeedChip(
                  label: context.tr('全部({count})', {'count': totalItems}),
                  icon: Icons.layers_outlined,
                  selected: _category.isEmpty,
                  onTap: () => setState(() => _category = ''),
                ),
                for (final category in hotFeedCategories)
                  _FeedChip(
                    label: context.tr('{label}({count})', {
                      'label': _feedLabel(category, overview.value),
                      'count': data[category]?.length ?? 0,
                    }),
                    icon: _categoryIcon(category),
                    selected: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: _buildSlivers(feeds, data, totalItems, overview.value),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSlivers(
    AsyncValue<Map<String, List<HotFeedItem>>> feeds,
    Map<String, List<HotFeedItem>> data,
    int totalItems,
    HotOverview? overview,
  ) {
    if (feeds.isLoading && data.isEmpty) {
      return const <Widget>[
        SliverToBoxAdapter(child: _Width(child: _FeedSkeleton())),
      ];
    }
    if (feeds.hasError && data.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: _Width(
            child: AppErrorView(
              message: feeds.error.toString(),
              onRetry: _refresh,
            ),
          ),
        ),
      ];
    }
    if (totalItems == 0) {
      return <Widget>[
        SliverToBoxAdapter(
          child: AppEmptyView(message: context.tr('暂时没有采集到数据')),
        ),
      ];
    }

    final visible = _category.isEmpty ? hotFeedCategories : <String>[_category];
    final entries = <Object>[];
    for (final category in visible) {
      final items = data[category] ?? const <HotFeedItem>[];
      if (items.isEmpty) continue;
      entries.add(category);
      entries.addAll(items);
    }

    return <Widget>[
      SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          if (entry is String) {
            final items = data[entry] ?? const <HotFeedItem>[];
            return _Width(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                child: _FeedGroupHeader(
                  category: entry,
                  label: _feedLabel(entry, overview),
                  count: items.length,
                ),
              ),
            );
          }
          final item = entry as HotFeedItem;
          return _Width(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _HotItemCard(item: item),
            ),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
    ];
  }
}

class _FeedChip extends StatelessWidget {
  const _FeedChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        avatar: icon == null ? null : Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _OverviewLine extends StatelessWidget {
  const _OverviewLine({required this.overview});

  final HotOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final updated = _relativeTime(overview.updatedAt);
    final unhealthy =
        overview.sourceTotal > 0 &&
        overview.sourceHealthy < overview.sourceTotal;
    final text = context.tr(
      unhealthy
          ? '最后更新：{time} · 收录 {count} · 信源 {healthy}/{total} · 部分信源暂不可用'
          : '最后更新：{time} · 收录 {count} · 信源 {healthy}/{total}',
      {
        'time': updated.isEmpty ? context.tr('暂无数据') : updated,
        'count': overview.itemTotal,
        'healthy': overview.sourceHealthy,
        'total': overview.sourceTotal,
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          height: 14 / 11,
          color: unhealthy ? scheme.error : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _FeedGroupHeader extends StatelessWidget {
  const _FeedGroupHeader({
    required this.category,
    required this.label,
    required this.count,
  });

  final String category;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(
          _categoryIcon(category),
          size: 18,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          context.tr('({count})', {'count': count}),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _HotItemCard extends ConsumerWidget {
  const _HotItemCard({required this.item});

  final HotFeedItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = item.summaryZh;
    final author = item.author;
    final tags = item.tags;
    final score = _formatScore(item.score);
    final time = _relativeTime(item.publishedAt ?? item.lastSeenAt);

    return Card(
      child: InkWell(
        onTap: () {
          if (item.url.isEmpty) return;
          ref.read(linkOpenerProvider).open(Uri.parse(item.url));
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (item.rank != null) ...<Widget>[
                    _RankBadge(rank: item.rank!),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.open_in_new, size: 14, color: scheme.outline),
                ],
              ),
              if (summary != null && summary.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  if (author != null && author.isNotEmpty)
                    Flexible(
                      child: Text(
                        author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (tags != null && tags.isNotEmpty) ...<Widget>[
                    if (author != null && author.isNotEmpty)
                      const SizedBox(width: 8),
                    Flexible(child: _TagPill(text: tags)),
                  ],
                  const Spacer(),
                  if (score != null) ...<Widget>[
                    Icon(
                      Icons.local_fire_department_outlined,
                      size: 13,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      score,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                  if (score != null && time.isNotEmpty)
                    const SizedBox(width: 8),
                  if (time.isNotEmpty) ...<Widget>[
                    Icon(Icons.schedule, size: 12, color: scheme.outline),
                    const SizedBox(width: 2),
                    Text(
                      time,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$rank',
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
      ),
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: 4),
          const SkeletonBox(height: 18, width: 120, radius: 4),
          const SizedBox(height: 12),
          for (var index = 0; index < 4; index++) ...<Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    FractionallySizedBox(
                      widthFactor: 0.9,
                      child: const SkeletonBox(height: 15, radius: 4),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.6,
                      child: const SkeletonBox(height: 15, radius: 4),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.8,
                      child: const SkeletonBox(height: 11, radius: 4),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

// ==================== 榜单 ====================

class _LeaderboardTab extends ConsumerStatefulWidget {
  const _LeaderboardTab();

  @override
  ConsumerState<_LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends ConsumerState<_LeaderboardTab> {
  String _modality = 'text';

  Future<void> _refresh() async {
    ref.read(hotRefreshTickProvider.notifier).bump();
    try {
      await Future.wait<Object?>(<Future<Object?>>[
        ref.read(hotLeaderboardsProvider.future),
        ref.read(hotBenchmarksProvider.future),
        ref.read(hotTrendProvider(_modality).future),
      ]);
    } catch (_) {
      // 错误交给 AsyncValue 渲染。
    }
  }

  @override
  Widget build(BuildContext context) {
    final boards = ref.watch(hotLeaderboardsProvider);
    final benchmarks = ref.watch(hotBenchmarksProvider);
    final trend = ref.watch(hotTrendProvider(_modality));
    final board = boards.value?[_modality];

    return Column(
      children: <Widget>[
        _Width(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: <Widget>[
                for (final modality in hotModalities)
                  _FeedChip(
                    label: _modalityLabel(modality, boards.value?[modality]),
                    selected: _modality == modality,
                    onTap: () => setState(() => _modality = modality),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: _buildSlivers(board, boards, benchmarks, trend),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSlivers(
    ModelLeaderboard? board,
    AsyncValue<Map<String, ModelLeaderboard>> boards,
    AsyncValue<List<BenchmarkMeta>> benchmarks,
    AsyncValue<LeaderboardTrend> trend,
  ) {
    if (boards.isLoading && board == null) {
      return const <Widget>[
        SliverToBoxAdapter(child: _Width(child: _LeaderboardSkeleton())),
      ];
    }
    if (boards.hasError && board == null) {
      return <Widget>[
        SliverToBoxAdapter(
          child: _Width(
            child: AppErrorView(
              message: boards.error.toString(),
              onRetry: _refresh,
            ),
          ),
        ),
      ];
    }
    if (board == null || board.rows.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(child: AppEmptyView(message: context.tr('暂无榜单数据'))),
      ];
    }

    final theme = Theme.of(context);
    final benchmarkCount = benchmarks.value?.length ?? board.benchmarks.length;
    final trendByKey = <String, TrendSeries>{
      for (final series in trend.value?.series ?? const <TrendSeries>[])
        series.key: series,
    };

    return <Widget>[
      SliverList.builder(
        itemCount: board.rows.length,
        itemBuilder: (context, index) {
          final row = board.rows[index];
          return _Width(
            child: Column(
              children: <Widget>[
                _LeaderboardRow(
                  model: row,
                  fallbackRank: index + 1,
                  benchmarks: board.benchmarks,
                  series: trendByKey[row.modelKey],
                ),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 14,
                  endIndent: 14,
                  color: theme.colorScheme.outline.withValues(alpha: 0.12),
                ),
              ],
            ),
          );
        },
      ),
      SliverToBoxAdapter(
        child: _Width(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Text(
              context.tr(
                '榜单口径不同（Elo / 百分比 / 归一化指数）不可直接横向比较，'
                '同名榜单内排名才有意义。共 {count} 个榜单口径。',
                {'count': benchmarkCount},
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _Width(child: _TrendSection(trend: trend)),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ];
  }
}

class _LeaderboardRow extends ConsumerWidget {
  const _LeaderboardRow({
    required this.model,
    required this.fallbackRank,
    required this.benchmarks,
    this.series,
  });

  final ModelBenchmarkRow model;
  final int fallbackRank;
  final List<BenchmarkMeta> benchmarks;
  final TrendSeries? series;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final link = model.link;
    final hasLink = link != null && link.isNotEmpty;
    final change = model.rankChange;
    final present = benchmarks
        .where((benchmark) => model.scores[benchmark.key] != null)
        .toList(growable: false);
    final meta = <String>[
      if (model.vendor != null && model.vendor!.isNotEmpty) model.vendor!,
      context.tr('价 {input}/{output}', {
        'input': _formatPrice(model.inputPrice),
        'output': _formatPrice(model.outputPrice),
      }),
      context.tr('上下文 {value}', {'value': _formatContext(model.contextWindow)}),
    ].join(' · ');

    void openLink() {
      if (!hasLink) return;
      ref.read(linkOpenerProvider).open(Uri.parse(link));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      '${model.rank ?? fallbackRank}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (change != null && change != 0) ...<Widget>[
                      const SizedBox(width: 4),
                      Text(
                        change > 0 ? '↑$change' : '↓${-change}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: change > 0
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: hasLink ? openLink : null,
                        child: Text(
                          model.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: hasLink ? scheme.primary : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    if (model.openWeights == true) ...<Widget>[
                      const SizedBox(width: 6),
                      TypeBadge(label: context.tr('开源')),
                    ],
                    if (hasLink) ...<Widget>[
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: openLink,
                        child: Icon(
                          Icons.open_in_new_outlined,
                          size: 14,
                          color: scheme.outline,
                        ),
                      ),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (present.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      present
                          .map(
                            (benchmark) =>
                                '${benchmark.name} '
                                '${_formatBenchmarkValue(model.scores[benchmark.key], benchmark.unit)}',
                          )
                          .join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_seriesPoints(series).length > 1) ...<Widget>[
            const SizedBox(width: 10),
            SizedBox(
              width: 72,
              height: 28,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: _seriesPoints(series),
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TrendSection extends StatelessWidget {
  const _TrendSection({required this.trend});

  final AsyncValue<LeaderboardTrend> trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.trending_up_outlined,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('近 30 天分数趋势（主榜前 5）'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          trend.when(
            loading: () => const SkeletonBox(height: 160, radius: 8),
            error: (error, stackTrace) => _trendEmpty(theme),
            data: (data) {
              final dates =
                  data.series
                      .expand(
                        (series) => series.points.map((point) => point.date),
                      )
                      .toSet()
                      .toList()
                    ..sort();
              final hasScore = data.series.any(
                (series) => series.points.any((point) => point.score != null),
              );
              if (data.series.isEmpty || dates.length < 2 || !hasScore) {
                return _trendEmpty(theme);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: <Widget>[
                      for (var index = 0; index < data.series.length; index++)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color:
                                    _chartPalette[index % _chartPalette.length],
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              data.series[index].label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 180,
                    child: CustomPaint(
                      painter: _TrendChartPainter(
                        trend: data,
                        palette: _chartPalette,
                        gridColor: theme.colorScheme.outline.withValues(
                          alpha: 0.3,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _trendEmpty(ThemeData theme) {
    return Text(
      L10n.tr('暂无历史趋势数据（榜单快照需连续采集后逐步积累）'),
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.outline,
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  const _TrendChartPainter({
    required this.trend,
    required this.palette,
    required this.gridColor,
  });

  final LeaderboardTrend trend;
  final List<Color> palette;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final dates =
        trend.series
            .expand((series) => series.points.map((point) => point.date))
            .toSet()
            .toList()
          ..sort();
    final scores = trend.series
        .expand((series) => series.points.map((point) => point.score))
        .whereType<double>()
        .toList(growable: false);
    if (dates.length < 2 || scores.isEmpty) return;

    final minValue = scores.reduce(math.min);
    final maxValue = scores.reduce(math.max);
    final span = (maxValue - minValue).abs() < 0.0001
        ? 1.0
        : maxValue - minValue;
    const padding = 10.0;
    final width = size.width - padding * 2;
    final height = size.height - padding * 2;
    if (width <= 0 || height <= 0) return;

    final axisPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    canvas.drawLine(
      const Offset(padding, padding),
      Offset(padding, padding + height),
      axisPaint,
    );
    canvas.drawLine(
      Offset(padding, padding + height),
      Offset(padding + width, padding + height),
      axisPaint,
    );

    for (var index = 0; index < trend.series.length; index++) {
      final series = trend.series[index];
      final color = palette[index % palette.length];
      final linePaint = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final dotPaint = Paint()..color = color;
      Offset? previous;
      for (final point in series.points) {
        final score = point.score;
        if (score == null) continue;
        final dayIndex = dates.indexOf(point.date);
        if (dayIndex < 0) continue;
        final x = padding + width * dayIndex / (dates.length - 1);
        final y = padding + height * (1 - (score - minValue) / span);
        final current = Offset(x, y);
        if (previous != null) {
          canvas.drawLine(previous, current, linePaint);
        }
        canvas.drawCircle(current, 2.5, dotPaint);
        previous = current;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.trend != trend ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.palette != palette;
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final range = (maxValue - minValue).abs() < 0.0001
        ? 1.0
        : maxValue - minValue;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final y =
          size.height - ((values[index] - minValue) / range) * size.height;
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.color != color;
  }
}

class _LeaderboardSkeleton extends StatelessWidget {
  const _LeaderboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        children: <Widget>[
          for (var index = 0; index < 5; index++) ...<Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    FractionallySizedBox(
                      widthFactor: 0.5,
                      child: const SkeletonBox(height: 16, radius: 4),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.75,
                      child: const SkeletonBox(height: 11, radius: 4),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.9,
                      child: const SkeletonBox(height: 11, radius: 4),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

// ==================== 对比 ====================

class _CompareTab extends ConsumerStatefulWidget {
  const _CompareTab();

  @override
  ConsumerState<_CompareTab> createState() => _CompareTabState();
}

class _CompareTabState extends ConsumerState<_CompareTab> {
  bool _seeded = false;

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(compareSelectionProvider);
    final boards = ref.watch(hotLeaderboardsProvider);
    final keysCsv = selection.map((model) => model.modelKey).join(',');
    final compare = keysCsv.isEmpty
        ? null
        : ref.watch(hotCompareProvider(keysCsv));

    // 首次进入时，用文本榜各代表厂商的最强模型预选（最多 6 个）。
    if (!_seeded && selection.isEmpty && boards.value != null) {
      _seeded = true;
      final textRows =
          boards.value!['text']?.rows ?? const <ModelBenchmarkRow>[];
      final rows = textRows.isNotEmpty
          ? textRows
          : boards.value!.values
                .expand((board) => board.rows)
                .toList(growable: false);
      final picks = representativeModels(rows);
      if (picks.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final notifier = ref.read(compareSelectionProvider.notifier);
          for (final model in picks) {
            notifier.toggle(model);
          }
        });
      }
    }

    return Column(
      children: <Widget>[
        _Width(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _pickModels,
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(context.tr('添加模型')),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                if (compare != null && compare.isLoading)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                const Spacer(),
                if (compare?.value?.models.isNotEmpty ?? false)
                  TextButton.icon(
                    onPressed: () => _shareCompare(selection),
                    icon: const Icon(Icons.share, size: 16),
                    label: Text(context.tr('分享')),
                  ),
              ],
            ),
          ),
        ),
        if (selection.isNotEmpty)
          _Width(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _SelectedChips(selection: selection),
            ),
          ),
        Expanded(
          child: selection.isEmpty
              ? _CompareEmpty(onAdd: _pickModels)
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: _Width(
                    maxWidth: 1100,
                    child: _CompareResult(keysCsv: keysCsv),
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _pickModels() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _ModelPickerSheet(),
    );
  }

  Future<void> _shareCompare(List<ModelBenchmarkRow> selection) async {
    final encoded = selection
        .map((model) => Uri.encodeComponent(model.modelKey))
        .join(',');
    final url = '${AppConfig.siteBase}/insight/?view=compare&models=$encoded';
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('对比链接已复制'))));
  }
}

class _SelectedChips extends ConsumerWidget {
  const _SelectedChips({required this.selection});

  final List<ModelBenchmarkRow> selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (var index = 0; index < selection.length; index++)
          Builder(
            builder: (context) {
              final model = selection[index];
              final color = _chartPalette[index % _chartPalette.length];
              return Container(
                padding: const EdgeInsets.fromLTRB(9, 3, 3, 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        model.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: color,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => ref
                          .read(compareSelectionProvider.notifier)
                          .remove(model.modelKey),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(Icons.close, size: 14, color: color),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _CompareEmpty extends StatelessWidget {
  const _CompareEmpty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.layers_outlined, size: 40, color: theme.colorScheme.outline),
            const SizedBox(height: 10),
            Text(
              context.tr('选择 2–{max} 个模型开始对比', {
                'max': CompareSelection.maxCount,
              }),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.tr('可按榜单、按公司或搜索添加'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 16),
              label: Text(context.tr('添加模型')),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompareResult extends ConsumerWidget {
  const _CompareResult({required this.keysCsv});

  final String keysCsv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hotCompareProvider(keysCsv));
    final sources = ref.watch(hotSourcesProvider);
    final theme = Theme.of(context);

    return async.when(
      loading: () => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SkeletonBox(height: 260, radius: 12),
          SizedBox(height: 12),
          SkeletonBox(height: 12, radius: 4),
        ],
      ),
      error: (error, stackTrace) => AppErrorView(
        message: error.toString(),
        onRetry: () => ref.invalidate(hotCompareProvider(keysCsv)),
      ),
      data: (data) {
        if (data.models.isEmpty) {
          return AppEmptyView(message: context.tr('暂时没有对比数据'));
        }
        final sourceNames = (sources.value ?? const <HotSourceStatus>[])
            .map((source) => source.displayName.ifEmpty(source.sourceKey))
            .where((name) => name.isNotEmpty)
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _CompareTable(data: data),
            const SizedBox(height: 10),
            Text(
              context.tr(
                '提示：不同榜单口径（Elo / 百分比 / 归一化指数）不可直接比较；'
                '表中高亮为该指标下的最优值。',
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            if (sourceNames.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                context.tr('数据来源：{sources}', {
                  'sources': sourceNames.join(' · '),
                }),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.data});

  final ModelCompare data;

  static const double _labelWidth = 84;
  static const double _colWidth = 118;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final models = data.models;
    final totalWidth = _labelWidth + _colWidth * models.length;
    final benchmarks = data.benchmarks
        .where(
          (benchmark) =>
              models.any((model) => model.scores[benchmark.key] != null),
        )
        .toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _TableCell(
                  text: context.tr('指标'),
                  width: _labelWidth,
                  header: true,
                ),
                for (var index = 0; index < models.length; index++)
                  _TableCell(
                    text: models[index].displayName,
                    width: _colWidth,
                    header: true,
                    color: _chartPalette[index % _chartPalette.length],
                  ),
              ],
            ),
            _divider(totalWidth, scheme),
            for (final benchmark in benchmarks) ...<Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _TableCell(
                    text: benchmark.unit.isEmpty
                        ? benchmark.name
                        : '${benchmark.name}(${benchmark.unit})',
                    width: _labelWidth,
                    muted: true,
                  ),
                  for (final model in models)
                    _TableCell(
                      text: _formatBenchmarkValue(
                        model.scores[benchmark.key],
                        benchmark.unit,
                      ),
                      width: _colWidth,
                      best: _isBest(
                        benchmark,
                        model.scores[benchmark.key],
                        models.map((m) => m.scores[benchmark.key]).toList(),
                      ),
                    ),
                ],
              ),
              _divider(totalWidth, scheme),
            ],
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _TableCell(
                  text: context.tr('输入价/输出价'),
                  width: _labelWidth,
                  muted: true,
                ),
                for (final model in models)
                  _TableCell(
                    text: model.inputPrice == null && model.outputPrice == null
                        ? '—'
                        : '${_formatPrice(model.inputPrice)}/${_formatPrice(model.outputPrice)}',
                    width: _colWidth,
                  ),
              ],
            ),
            _divider(totalWidth, scheme),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _TableCell(
                  text: context.tr('上下文窗口'),
                  width: _labelWidth,
                  muted: true,
                ),
                for (final model in models)
                  _TableCell(
                    text: _formatContext(model.contextWindow),
                    width: _colWidth,
                  ),
              ],
            ),
            _divider(totalWidth, scheme),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _TableCell(
                  text: context.tr('权重开放'),
                  width: _labelWidth,
                  muted: true,
                ),
                for (final model in models)
                  _TableCell(
                    text: model.openWeights == null
                        ? '—'
                        : (model.openWeights!
                              ? context.tr('开源')
                              : context.tr('闭源')),
                    width: _colWidth,
                  ),
              ],
            ),
            _divider(totalWidth, scheme),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _TableCell(
                  text: context.tr('发布时间'),
                  width: _labelWidth,
                  muted: true,
                ),
                for (final model in models)
                  _TableCell(
                    text: formatDate(model.releaseDate).ifEmpty('—'),
                    width: _colWidth,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider(double width, ColorScheme scheme) {
    return SizedBox(
      width: width,
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: scheme.outline.withValues(alpha: 0.15),
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({
    required this.text,
    required this.width,
    this.header = false,
    this.muted = false,
    this.best = false,
    this.color,
  });

  final String text;
  final double width;
  final bool header;
  final bool muted;
  final bool best;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Color resolved;
    if (color != null) {
      resolved = color!;
    } else if (muted) {
      resolved = scheme.onSurfaceVariant;
    } else {
      resolved = scheme.onSurface;
    }
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              (header ? theme.textTheme.labelMedium : theme.textTheme.bodySmall)
                  ?.copyWith(
                    fontWeight: header || best ? FontWeight.w600 : null,
                    color: best ? scheme.primary : resolved,
                  ),
        ),
      ),
    );
  }
}

// ==================== 模型选择器 ====================

class _ModelPickerSheet extends ConsumerStatefulWidget {
  const _ModelPickerSheet();

  @override
  ConsumerState<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends ConsumerState<_ModelPickerSheet> {
  int _tab = 0;
  final Set<int> _visited = <int>{0};
  String _sort = 'newest';

  void _selectTab(int index) {
    setState(() {
      _tab = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(compareSelectionProvider);
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.85;

    return DefaultTabController(
      length: 3,
      child: SizedBox(
        height: height,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      context.tr('添加模型'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    context.tr('已选 {selected}/{max}', {
                      'selected': selection.length,
                      'max': CompareSelection.maxCount,
                    }),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              onTap: _selectTab,
              tabs: <Widget>[
                Tab(text: context.tr('按榜单')),
                Tab(text: context.tr('按公司')),
                Tab(text: context.tr('搜索')),
              ],
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: <Widget>[
                  _visited.contains(0)
                      ? const _LeaderboardPicker()
                      : const SizedBox.shrink(),
                  _visited.contains(1)
                      ? _VendorPicker(
                          sort: _sort,
                          onSort: (sort) => setState(() => _sort = sort),
                        )
                      : const SizedBox.shrink(),
                  _visited.contains(2)
                      ? _SearchPicker(
                          sort: _sort,
                          onSort: (sort) => setState(() => _sort = sort),
                        )
                      : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaderboardPicker extends ConsumerStatefulWidget {
  const _LeaderboardPicker();

  @override
  ConsumerState<_LeaderboardPicker> createState() => _LeaderboardPickerState();
}

class _LeaderboardPickerState extends ConsumerState<_LeaderboardPicker> {
  String _modality = 'text';

  @override
  Widget build(BuildContext context) {
    final boards = ref.watch(hotLeaderboardsProvider);
    final rows = boards.value?[_modality]?.rows ?? const <ModelBenchmarkRow>[];

    return Column(
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: <Widget>[
              for (final modality in hotModalities)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(
                      context.tr(hotModalityLabels[modality] ?? modality),
                    ),
                    selected: _modality == modality,
                    onSelected: (_) => setState(() => _modality = modality),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: rows.isNotEmpty
              ? ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) =>
                      _PickerModelRow(model: rows[index]),
                )
              : boards.isLoading
              ? const _PickerSkeleton()
              : _PickerHint(message: context.tr('暂无该榜单模型')),
        ),
      ],
    );
  }
}

class _VendorPicker extends ConsumerStatefulWidget {
  const _VendorPicker({required this.sort, required this.onSort});

  final String sort;
  final ValueChanged<String> onSort;

  @override
  ConsumerState<_VendorPicker> createState() => _VendorPickerState();
}

class _VendorPickerState extends ConsumerState<_VendorPicker> {
  final TextEditingController _filter = TextEditingController();
  String _filterText = '';
  String? _vendor;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vendorsAsync = ref.watch(hotVendorsProvider);
    final allVendors = vendorsAsync.value ?? const <Vendor>[];
    final query = _filterText.trim().toLowerCase();
    final vendors = query.isEmpty
        ? allVendors
        : allVendors
              .where((vendor) => vendor.label.toLowerCase().contains(query))
              .toList(growable: false);

    // 首次进入自动选第一个（后端已把重点厂商排在前）。
    final effectiveVendor =
        _vendor ?? (allVendors.isEmpty ? null : allVendors.first.key);
    AsyncValue<List<ModelBenchmarkRow>>? models;
    if (effectiveVendor != null) {
      models = ref.watch(
        hotVendorModelsProvider((vendor: effectiveVendor, sort: widget.sort)),
      );
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: SearchField(
            controller: _filter,
            onChanged: (value) => setState(() => _filterText = value),
            placeholder: context.tr('筛选公司…'),
          ),
        ),
        _SortChips(sort: widget.sort, onSort: widget.onSort),
        if (vendorsAsync.isLoading && allVendors.isEmpty)
          const Expanded(child: _PickerSkeleton())
        else if (vendors.isEmpty)
          Expanded(child: _PickerHint(message: context.tr('未找到相关公司')))
        else ...<Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Row(
              children: <Widget>[
                for (final vendor in vendors)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(
                        '${vendor.focused ? '★ ' : ''}${vendor.label}(${vendor.modelCount})',
                        maxLines: 1,
                      ),
                      selected: effectiveVendor == vendor.key,
                      onSelected: (_) => setState(() => _vendor = vendor.key),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: models == null
                ? _PickerHint(message: context.tr('选择公司后查看模型'))
                : models.when(
                    loading: () => const _PickerSkeleton(),
                    error: (error, stackTrace) =>
                        _PickerHint(message: error.toString()),
                    data: (list) => list.isEmpty
                        ? _PickerHint(message: context.tr('该公司暂无模型'))
                        : ListView.builder(
                            itemCount: list.length,
                            itemBuilder: (context, index) =>
                                _PickerModelRow(model: list[index]),
                          ),
                  ),
          ),
        ],
      ],
    );
  }
}

class _SearchPicker extends ConsumerStatefulWidget {
  const _SearchPicker({required this.sort, required this.onSort});

  final String sort;
  final ValueChanged<String> onSort;

  @override
  ConsumerState<_SearchPicker> createState() => _SearchPickerState();
}

class _SearchPickerState extends ConsumerState<_SearchPicker> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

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
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = trimmed);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = _query.isEmpty
        ? null
        : ref.watch(hotModelSearchProvider((query: _query, sort: widget.sort)));

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SearchField(
                  controller: _controller,
                  onChanged: _onChanged,
                  placeholder: context.tr('搜索模型名称或厂商…'),
                ),
              ),
              if (async != null && async.isLoading)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
        _SortChips(sort: widget.sort, onSort: widget.onSort),
        Expanded(
          child: async == null
              ? _PickerHint(message: context.tr('输入名称或厂商搜索任意模型'))
              : async.when(
                  loading: () => const _PickerSkeleton(),
                  error: (error, stackTrace) =>
                      _PickerHint(message: error.toString()),
                  data: (models) => models.isEmpty
                      ? _PickerHint(message: context.tr('未找到相关模型'))
                      : ListView.builder(
                          itemCount: models.length,
                          itemBuilder: (context, index) =>
                              _PickerModelRow(model: models[index]),
                        ),
                ),
        ),
      ],
    );
  }
}

class _SortChips extends StatelessWidget {
  const _SortChips({required this.sort, required this.onSort});

  final String sort;
  final ValueChanged<String> onSort;

  static const List<(String, String)> _options = <(String, String)>[
    ('newest', '最新'),
    ('name', '名称'),
    ('price', '价格'),
    ('context', '上下文'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          Text(
            context.tr('排序'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          for (final option in _options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(context.tr(option.$2)),
                selected: sort == option.$1,
                onSelected: (_) => onSort(option.$1),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
        ],
      ),
    );
  }
}

class _PickerModelRow extends ConsumerWidget {
  const _PickerModelRow({required this.model});

  final ModelBenchmarkRow model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(compareSelectionProvider);
    final selected = selection.any((item) => item.modelKey == model.modelKey);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        InkWell(
          onTap: () =>
              ref.read(compareSelectionProvider.notifier).toggle(model),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        model.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                      if (model.vendor != null && model.vendor!.isNotEmpty)
                        Text(
                          model.vendor!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_outlined : Icons.add_outlined,
                  size: 20,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  semanticLabel: selected ? context.tr('已选') : context.tr('添加'),
                ),
              ],
            ),
          ),
        ),
        Divider(
          height: 0.5,
          thickness: 0.5,
          color: scheme.outline.withValues(alpha: 0.10),
        ),
      ],
    );
  }
}

class _PickerHint extends StatelessWidget {
  const _PickerHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}

class _PickerSkeleton extends StatelessWidget {
  const _PickerSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: <Widget>[
          for (var index = 0; index < 6; index++) ...<Widget>[
            const SkeletonBox(height: 16, radius: 4),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

// ==================== 通用 ====================

/// 手机端全宽，宽屏（桌面 / 平板）才限宽居中。
class _Width extends StatelessWidget {
  const _Width({required this.child, this.maxWidth = 1000});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

String _feedLabel(String category, HotOverview? overview) {
  if (overview != null) {
    for (final item in overview.categories) {
      if (item.key == category && item.label.isNotEmpty) {
        return L10n.tr(item.label);
      }
    }
  }
  return L10n.tr(hotFeedLabels[category] ?? category);
}

String _modalityLabel(String modality, ModelLeaderboard? board) {
  final label = L10n.tr(hotModalityLabels[modality] ?? modality);
  final count = board?.rows.length ?? 0;
  return count > 0
      ? L10n.tr('{label}({count})', {'label': label, 'count': count})
      : label;
}

IconData _categoryIcon(String category) => switch (category) {
  'github' => Icons.code_outlined,
  'hf' => Icons.auto_awesome_outlined,
  'ai-news' => Icons.article_outlined,
  _ => Icons.layers_outlined,
};

/// 相对时间：刚刚 / N 分钟前 / N 小时前 / N 天前 / 具体日期。
String _relativeTime(DateTime? date) {
  if (date == null) return '';
  final diff = DateTime.now().difference(date);
  if (diff.isNegative) return formatDate(date);
  if (diff.inSeconds < 60) return L10n.tr('刚刚');
  if (diff.inMinutes < 60) {
    return L10n.tr('{n} 分钟前', {'n': diff.inMinutes});
  }
  if (diff.inHours < 24) return L10n.tr('{n} 小时前', {'n': diff.inHours});
  if (diff.inDays < 30) return L10n.tr('{n} 天前', {'n': diff.inDays});
  return formatDate(date);
}

/// 热度分数：>=1000 用 k 简写。
String? _formatScore(double? score) {
  if (score == null) return null;
  if (score >= 1000) return '${(score / 1000).toStringAsFixed(1)}k';
  return score.round().toString();
}

/// 榜单分数按 unit 格式化（对齐原生 formatBenchmarkValue）。
String _formatBenchmarkValue(double? value, String unit) {
  if (value == null) return '—';
  return switch (unit) {
    'elo' => value.round().toString(),
    '%' => '${value.toStringAsFixed(1)}%',
    'score' => value <= 1 ? value.toStringAsFixed(3) : value.toStringAsFixed(1),
    _ => value.toStringAsFixed(1),
  };
}

String _formatPrice(double? value) {
  if (value == null) return '—';
  if (value == 0) return L10n.tr('免费');
  if (value < 0.1) return '\$${value.toStringAsFixed(3)}';
  return '\$${value.toStringAsFixed(2)}';
}

String _formatContext(int? value) {
  if (value == null) return '—';
  if (value >= 1000) return '${value ~/ 1000}k';
  return '$value';
}

List<double> _seriesPoints(TrendSeries? series) {
  if (series == null) return const <double>[];
  return series.points
      .map((point) => point.score)
      .whereType<double>()
      .toList(growable: false);
}

bool _isBest(BenchmarkMeta meta, double? value, List<double?> all) {
  if (value == null) return false;
  final numeric = all.whereType<double>().toList(growable: false);
  if (numeric.length < 2) return false;
  final target = meta.higherIsBetter
      ? numeric.reduce(math.max)
      : numeric.reduce(math.min);
  return value == target;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
