import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/format.dart';
import '../../data/model/hot.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';
import 'hot_providers.dart';

class HotScreen extends StatelessWidget {
  const HotScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('热点'),
          actions: const <Widget>[_NormalizedToggle()],
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '热点'),
              Tab(text: '榜单'),
              Tab(text: '对比'),
            ],
          ),
        ),
        body: const TabBarView(
          children: <Widget>[
            _HotFeedTab(),
            _LeaderboardTab(),
            _CompareTab(),
          ],
        ),
      ),
    );
  }
}

class _NormalizedToggle extends ConsumerWidget {
  const _NormalizedToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalized = ref.watch(normalizedProvider);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '名称归一',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          Switch(
            value: normalized,
            onChanged: (value) =>
                ref.read(normalizedProvider.notifier).set(value),
          ),
        ],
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

class _HotFeedTabState extends ConsumerState<_HotFeedTab>
    with AutomaticKeepAliveClientMixin {
  String _category = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final overview = ref.watch(hotOverviewProvider);
    final feed = ref.watch(hotFeedProvider(_category));
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(hotOverviewProvider);
        ref.invalidate(hotFeedProvider(_category));
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: ContentWidth(
              maxWidth: 900,
              child: overview.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
                error: (error, stackTrace) => const SizedBox.shrink(),
                data: (data) => Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${data.sourceHealthy}/${data.sourceTotal} 个信源正常 · '
                        '${data.itemTotal} 条热点'
                        '${data.updatedAt == null ? '' : ' · 更新于 ${formatDateTime(data.updatedAt)}'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            _CategoryChip(
                              label: '全部',
                              selected: _category.isEmpty,
                              onTap: () => setState(() => _category = ''),
                            ),
                            for (final category in data.categories)
                              _CategoryChip(
                                label: '${category.label} ${category.count}',
                                selected: _category == category.key,
                                onTap: () => setState(
                                  () => _category = category.key,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...feed.when<List<Widget>>(
            loading: () => <Widget>[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            ],
            error: (error, stackTrace) => <Widget>[
              SliverToBoxAdapter(
                child: AppErrorView(
                  message: error.toString(),
                  onRetry: () => ref.invalidate(hotFeedProvider(_category)),
                ),
              ),
            ],
            data: (items) {
              if (items.isEmpty) {
                return const <Widget>[
                  SliverToBoxAdapter(
                    child: AppEmptyView(message: '暂时没有热点'),
                  ),
                ];
              }
              return <Widget>[
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => ContentWidth(
                      maxWidth: 900,
                      child: _HotItemTile(item: items[index]),
                    ),
                    childCount: items.length,
                  ),
                ),
              ];
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _HotItemTile extends ConsumerWidget {
  const _HotItemTile({required this.item});

  final HotFeedItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = item.summaryZh;
    final meta = <String>[
      item.sourceKey,
      if (item.category.isNotEmpty) item.category,
      if (item.score != null) 'score ${_number(item.score!)}',
      if (item.rank != null) '#${item.rank}',
      if (item.publishedAt != null) formatDate(item.publishedAt),
    ];
    return InkWell(
      onTap: () {
        if (item.url.isEmpty) return;
        ref.read(linkOpenerProvider).open(Uri.parse(item.url));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              item.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
            if (summary != null && summary.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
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
            const SizedBox(height: 5),
            Text(
              meta.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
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

class _LeaderboardTabState extends ConsumerState<_LeaderboardTab>
    with AutomaticKeepAliveClientMixin {
  static const List<(String, String)> _modalities = <(String, String)>[
    ('text', '文本'),
    ('coding', '代码'),
    ('agent', 'Agent'),
    ('embedding', 'Embedding'),
    ('image', '生图'),
    ('video', '生视频'),
    ('speech', '语音'),
  ];

  String _modality = 'text';

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final leaderboard = ref.watch(hotLeaderboardProvider(_modality));
    final trend = ref.watch(hotTrendProvider(_modality));
    final trendByKey = <String, TrendSeries>{
      for (final series in trend.value?.series ?? const <TrendSeries>[])
        series.key: series,
    };
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(hotLeaderboardProvider(_modality));
        ref.invalidate(hotTrendProvider(_modality));
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: ContentWidth(
              maxWidth: 1000,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final modality in _modalities)
                        _CategoryChip(
                          label: modality.$2,
                          selected: _modality == modality.$1,
                          onTap: () => setState(() => _modality = modality.$1),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...leaderboard.when<List<Widget>>(
            loading: () => <Widget>[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            ],
            error: (error, stackTrace) => <Widget>[
              SliverToBoxAdapter(
                child: AppErrorView(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(hotLeaderboardProvider(_modality)),
                ),
              ),
            ],
            data: (data) {
              if (data.rows.isEmpty) {
                return const <Widget>[
                  SliverToBoxAdapter(
                    child: AppEmptyView(message: '暂无榜单数据'),
                  ),
                ];
              }
              final benchmarks = data.benchmarks.take(3).toList();
              return <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: 1000,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '${data.label} · ${data.rows.length} 个模型',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => ContentWidth(
                      maxWidth: 1000,
                      child: _LeaderboardRow(
                        model: data.rows[index],
                        benchmarks: benchmarks,
                        trend: trendByKey[data.rows[index].modelKey],
                      ),
                    ),
                    childCount: data.rows.length,
                  ),
                ),
              ];
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _LeaderboardRow extends ConsumerWidget {
  const _LeaderboardRow({
    required this.model,
    required this.benchmarks,
    this.trend,
  });

  final ModelBenchmarkRow model;
  final List<BenchmarkMeta> benchmarks;
  final TrendSeries? trend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rank = model.rank;
    final change = model.rankChange;
    final scores = <String>[
      for (final benchmark in benchmarks)
        if (model.scores[benchmark.key] != null)
          '${_shortName(benchmark.name)} ${_number(model.scores[benchmark.key]!)}',
    ];
    final price = _price(model);
    final contextWindow = model.contextWindow;

    return InkWell(
      onTap: () {
        final link = model.link;
        if (link != null && link.isNotEmpty) {
          ref.read(linkOpenerProvider).open(Uri.parse(link));
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 38,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    rank == null ? '—' : '#$rank',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (change != null && change != 0)
                    Text(
                      change > 0 ? '▲$change' : '▼${change.abs()}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: change > 0
                            ? const Color(0xFF2E9E5B)
                            : scheme.error,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          model.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (model.openWeights == true) ...<Widget>[
                        const SizedBox(width: 6),
                        const TypeBadge(label: '开源'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    <String>[
                      model.vendorLabel,
                      if (price.isNotEmpty) price,
                      if (contextWindow != null) '${_context(contextWindow)} 上下文',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (scores.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      scores.join('  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trend != null && trend!.points.length > 1) ...<Widget>[
              const SizedBox(width: 10),
              SizedBox(
                width: 84,
                height: 28,
                child: CustomPaint(
                  painter: _SparklinePainter(
                    values: trend!.points
                        .map((point) => point.score)
                        .whereType<double>()
                        .toList(growable: false),
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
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
        : (maxValue - minValue);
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
    final theme = Theme.of(context);
    final keysCsv = selection.map((model) => model.modelKey).join(',');

    // 首次进入时，用文本榜各代表厂商的最强模型预选（最多 6 个）。
    final textBoard = ref.watch(hotLeaderboardProvider('text'));
    if (!_seeded && selection.isEmpty && textBoard.value != null) {
      _seeded = true;
      final picks = representativeModels(textBoard.value!.rows);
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

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: 1100,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      selection.isEmpty
                          ? '最多选择 6 个模型'
                          : '已选 ${selection.length}/${CompareSelection.maxCount}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _pickModels(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('选择模型'),
                  ),
                  if (selection.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _shareCompare(context, ref, selection),
                      icon: const Icon(Icons.ios_share_rounded, size: 16),
                      label: const Text('分享'),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (selection.isNotEmpty)
          SliverToBoxAdapter(
            child: ContentWidth(
              maxWidth: 1100,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final model in selection)
                    InputChip(
                      label: Text(model.displayName),
                      onDeleted: () => ref
                          .read(compareSelectionProvider.notifier)
                          .remove(model.modelKey),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          ),
        if (selection.isEmpty)
          const SliverToBoxAdapter(
            child: AppEmptyView(
              message: '选择模型后查看能力、价格与上下文对比',
            ),
          )
        else
          _CompareTable(keysCsv: keysCsv),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Future<void> _pickModels(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _ModelPickerSheet(),
    );
  }

  Future<void> _shareCompare(
    BuildContext context,
    WidgetRef ref,
    List<ModelBenchmarkRow> selection,
  ) async {
    final keys = selection.map((model) => model.modelKey).join(',');
    final url =
        '${AppConfig.siteBase}/insight/?view=compare&models=${Uri.encodeComponent(keys)}';
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('对比链接已复制')),
    );
  }
}

class _CompareTable extends ConsumerWidget {
  const _CompareTable({required this.keysCsv});

  final String keysCsv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hotCompareProvider(keysCsv));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return async.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ),
      error: (error, stackTrace) => SliverToBoxAdapter(
        child: AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(hotCompareProvider(keysCsv)),
        ),
      ),
      data: (data) {
        final benchmarks = data.benchmarks.where((benchmark) {
          return data.models.any(
            (model) => model.scores[benchmark.key] != null,
          );
        }).toList(growable: false);
        if (data.models.isEmpty) {
          return const SliverToBoxAdapter(
            child: AppEmptyView(message: '暂时没有对比数据'),
          );
        }
        return SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: 1100,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingTextStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                dataTextStyle: theme.textTheme.bodySmall,
                columnSpacing: 22,
                columns: <DataColumn>[
                  const DataColumn(label: Text('指标')),
                  for (final model in data.models)
                    DataColumn(
                      label: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            model.displayName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            model.vendorLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                rows: <DataRow>[
                  for (final benchmark in benchmarks)
                    _benchmarkRow(data, benchmark, theme, scheme),
                  _priceRow(
                    data,
                    '输入价格',
                    (model) => model.inputPrice,
                    theme: theme,
                  ),
                  _priceRow(
                    data,
                    '输出价格',
                    (model) => model.outputPrice,
                    theme: theme,
                  ),
                  _contextRow(data, theme, scheme),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  DataRow _benchmarkRow(
    ModelCompare data,
    BenchmarkMeta benchmark,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final values = <double?>[
      for (final model in data.models) model.scores[benchmark.key],
    ];
    final present = values.whereType<double>().toList(growable: false);
    final best = present.isEmpty
        ? null
        : (benchmark.higherIsBetter
            ? present.reduce(math.max)
            : present.reduce(math.min));
    return DataRow(
      cells: <DataCell>[
        DataCell(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(benchmark.name),
              if (benchmark.unit.isNotEmpty)
                Text(
                  benchmark.unit,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        for (final value in values)
          DataCell(
            Text(
              value == null ? '—' : _number(value),
              style: value != null && value == best
                  ? TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  DataRow _priceRow(
    ModelCompare data,
    String label,
    double? Function(ModelBenchmarkRow model) pick, {
    required ThemeData theme,
  }) {
    final values = <double?>[for (final model in data.models) pick(model)];
    final present = values.whereType<double>().toList(growable: false);
    final best = present.isEmpty ? null : present.reduce(math.min);
    return DataRow(
      cells: <DataCell>[
        DataCell(Text(label)),
        for (final value in values)
          DataCell(
            Text(
              value == null ? '—' : '\$${value.toStringAsFixed(2)}',
              style: value != null && value == best
                  ? TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  DataRow _contextRow(
    ModelCompare data,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final values = <int?>[
      for (final model in data.models) model.contextWindow,
    ];
    final present = values.whereType<int>().toList(growable: false);
    final best = present.isEmpty ? null : present.reduce(math.max);
    return DataRow(
      cells: <DataCell>[
        const DataCell(Text('上下文')),
        for (final value in values)
          DataCell(
            Text(
              value == null ? '—' : _context(value),
              style: value != null && value == best
                  ? TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class _ModelPickerSheet extends ConsumerStatefulWidget {
  const _ModelPickerSheet();

  @override
  ConsumerState<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends ConsumerState<_ModelPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(compareSelectionProvider);
    final async = ref.watch(hotModelSearchProvider(_query));
    final theme = Theme.of(context);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: const InputDecoration(
                        hintText: '搜索模型或厂商',
                        prefixIcon: Icon(Icons.search_rounded, size: 19),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('完成'),
                  ),
                ],
              ),
            ),
            Text(
              '已选 ${selection.length}/${CompareSelection.maxCount}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: async.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (error, stackTrace) => AppErrorView(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(hotModelSearchProvider(_query)),
                ),
                data: (models) {
                  if (models.isEmpty) {
                    return const AppEmptyView(message: '没有匹配的模型');
                  }
                  return ListView.builder(
                    itemCount: models.length,
                    itemBuilder: (context, index) {
                      final model = models[index];
                      final checked =
                          selection.any((item) => item.modelKey == model.modelKey);
                      final disabled =
                          !checked && selection.length >= CompareSelection.maxCount;
                      return CheckboxListTile(
                        value: checked,
                        onChanged: disabled
                            ? null
                            : (_) => ref
                                .read(compareSelectionProvider.notifier)
                                .toggle(model),
                        title: Text(model.displayName),
                        subtitle: Text(
                          model.vendorLabel,
                          style: theme.textTheme.labelSmall,
                        ),
                        dense: true,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _shortName(String name) {
  if (name.length <= 10) return name;
  return '${name.substring(0, 9)}…';
}

String _number(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(1);
}

String _price(ModelBenchmarkRow model) {
  final input = model.inputPrice;
  final output = model.outputPrice;
  if (input == null && output == null) return '';
  String format(double? value) =>
      value == null ? '—' : '\$${value.toStringAsFixed(2)}';
  return '${format(input)} / ${format(output)}';
}

String _context(int value) {
  if (value >= 1000) {
    final k = value / 1000;
    return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
  }
  return '$value';
}
