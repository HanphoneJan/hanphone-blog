import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/country_zh.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/admin_stats.dart';
import '../../../data/model/admin_visitor.dart';
import '../admin_scaffold.dart';
import '../trend_chart.dart';
import '../widgets.dart';
import 'dashboard_controller.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminDashboardProvider);
    final controller = ref.read(adminDashboardProvider.notifier);
    final trend = state.monthly.length > 7
        ? state.monthly.sublist(state.monthly.length - 7)
        : state.monthly;

    return AdminScaffold(
      title: context.tr('站点概览'),
      actions: <Widget>[
        IconButton(
          tooltip: context.tr('刷新'),
          onPressed: state.loading ? null : controller.refresh,
          icon: const Icon(Icons.refresh_outlined),
        ),
      ],
      child: RefreshIndicator(
        onRefresh: controller.refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (state.loading && state.monthly.isEmpty)
                const AdminLoading()
              else ...<Widget>[
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    _StatCard(
                      label: context.tr('文章'),
                      value: state.stats.blogCount,
                      selected: state.metric == 'blogs',
                      onTap: () => controller.selectMetric('blogs'),
                    ),
                    const SizedBox(width: 10),
                    _StatCard(
                      label: context.tr('阅读'),
                      value: state.stats.viewCount,
                      selected: state.metric == 'views',
                      onTap: () => controller.selectMetric('views'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    _StatCard(
                      label: context.tr('评论'),
                      value: state.stats.commentCount,
                      selected: state.metric == 'comments',
                      onTap: () => controller.selectMetric('comments'),
                    ),
                    const SizedBox(width: 10),
                    _StatCard(
                      label: context.tr('点赞'),
                      value: state.stats.likeCount,
                      selected: state.metric == 'likes',
                      onTap: () => controller.selectMetric('likes'),
                    ),
                  ],
                ),
                AdminSectionTitle(
                  context.tr('月度趋势'),
                  trailing: trend.isEmpty
                      ? null
                      : '${trend.first.label} ~ ${trend.last.label}',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final entry
                        in AdminDashboardController.metrics.entries)
                      AdminChip(
                        context.tr(entry.value),
                        selected: state.metric == entry.key,
                        onTap: () => controller.selectMetric(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (trend.isEmpty)
                  AdminEmpty(context.tr('暂无月度数据'))
                else ...<Widget>[
                  AdminTrendChart(points: trend),
                  if (state.monthly.length > 7)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.tr('默认显示近 7 个月；图表数据已补齐缺失月份。'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                ],
                AdminSectionTitle(
                  context.tr('标签分布'),
                  trailing: context.tr('共 {count} 个', {
                    'count': state.tags.length,
                  }),
                ),
                if (state.tags.isEmpty)
                  AdminEmpty(context.tr('暂无标签数据'))
                else
                  ..._topTags(context, state.tags),
                AdminSectionTitle(
                  context.tr('分类分布'),
                  trailing: context.tr('共 {count} 个', {
                    'count': state.types.length,
                  }),
                ),
                if (state.types.isEmpty)
                  AdminEmpty(context.tr('暂无分类数据'))
                else
                  ..._distribution(
                    context,
                    state.types
                        .take(8)
                        .map((type) => (type.name, type.blogCount))
                        .toList(growable: false),
                    suffix: context.tr('篇'),
                  ),
                AdminSectionTitle(
                  context.tr('访客区域'),
                  trailing: context.tr('按访客 IP 归属地'),
                ),
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    AdminChip(
                      context.tr('国家'),
                      selected: state.areaLevel == 'country',
                      onTap: () => controller.selectAreaLevel('country'),
                    ),
                    AdminChip(
                      context.tr('省份'),
                      selected: state.areaLevel == 'province',
                      onTap: () => controller.selectAreaLevel('province'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._topAreas(context, state.areas, state.areaLevel),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => context.push('/admin/visitors'),
                    child: Text(context.tr('查看访客明细（IP / 清理）›')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _topTags(BuildContext context, List<TagBlogCount> tags) {
    final sorted = <TagBlogCount>[...tags]
      ..sort((a, b) => b.blogsNumber.compareTo(a.blogsNumber));
    return _distribution(
      context,
      sorted
          .take(8)
          .map((tag) => (tag.name, tag.blogsNumber))
          .toList(growable: false),
      suffix: context.tr('篇'),
    );
  }

  List<Widget> _topAreas(
    BuildContext context,
    List<AdminVisitorArea> areas,
    String level,
  ) {
    final filtered = areas.where((area) => area.level == level).toList()
      ..sort((a, b) => b.visitorCount.compareTo(a.visitorCount));
    if (filtered.isEmpty) return <Widget>[AdminEmpty(context.tr('暂无访客区域数据'))];
    return _distribution(
      context,
      filtered
          .take(8)
          .map((area) {
            final name = level == 'country'
                ? (countryZh(area.name) ??
                      (area.name.isEmpty ? context.tr('未知') : area.name))
                : (area.name.isEmpty ? context.tr('未知') : area.name);
            return (name, area.visitorCount);
          })
          .toList(growable: false),
      suffix: context.tr('位访客'),
    );
  }

  List<Widget> _distribution(
    BuildContext context,
    List<(String, int)> items, {
    required String suffix,
  }) {
    if (items.isEmpty) return <Widget>[AdminEmpty(context.tr('暂无数据'))];
    final max = items
        .map((item) => item.$2)
        .fold<int>(1, (a, b) => a > b ? a : b);
    const colors = <Color>[
      Color(0xFF2563EB),
      Color(0xFF7A6FF0),
      Color(0xFF1FA8A0),
      Color(0xFFE0A02C),
      Color(0xFFE06C9F),
      Color(0xFF6B8E4E),
      Color(0xFF3B82F6),
      Color(0xFF9CA3AF),
    ];
    return <Widget>[
      for (var index = 0; index < items.length; index++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 96,
                child: Text(
                  items[index].$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: items[index].$2 <= 0
                        ? 0
                        : (items[index].$2 / max).clamp(0.02, 1.0),
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      colors[index % colors.length],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${items[index].$2}$suffix',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.08)
                : scheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: scheme.primary, width: 1.5)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              Text(
                formatCount(value),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
