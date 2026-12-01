import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/link_opener.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/admin_insight.dart';
import '../../../data/model/hot.dart';
import '../../../ui/components/search_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'insight_controller.dart';

class AdminInsightScreen extends ConsumerStatefulWidget {
  const AdminInsightScreen({super.key});

  @override
  ConsumerState<AdminInsightScreen> createState() => _AdminInsightScreenState();
}

class _AdminInsightScreenState extends ConsumerState<AdminInsightScreen> {
  final TextEditingController _baseUrl = TextEditingController();
  final TextEditingController _model = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _headers = TextEditingController();
  final TextEditingController _runSearch = TextEditingController();
  bool _synced = false;

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    _headers.dispose();
    _runSearch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminInsightProvider);
    final controller = ref.read(adminInsightProvider.notifier);
    ref.listen<String?>(adminInsightProvider.select((value) => value.message), (
      previous,
      next,
    ) {
      if (next == null || next.isEmpty) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(next)));
    });
    if (!_synced && state.summary != null) {
      _synced = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _baseUrl.text = state.summaryBaseUrl;
        _model.text = state.summaryModel;
        _headers.text = state.summaryHeaders;
      });
    }
    final summary = state.summary;

    return AdminScaffold(
      title: '聚合数据',
      actions: <Widget>[
        IconButton(
          tooltip: '刷新',
          onPressed: state.loading ? null : controller.loadAll,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: RefreshIndicator(
        onRefresh: controller.loadAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Text('采集状态：', style: Theme.of(context).textTheme.bodyLarge),
                  AdminBadge(
                    state.running || state.collecting ? '进行中' : '空闲',
                    color: state.running || state.collecting
                        ? Theme.of(context).colorScheme.secondary
                        : Theme.of(context).colorScheme.primary,
                  ),
                  if (state.sources.isNotEmpty)
                    Text(
                      ' · ${state.healthyCount}/${state.sources.length} 信源正常',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '触发后服务端后台采集 GitHub / Hugging Face / AI 要闻与模型榜单，完成后给订阅设备推送热点更新；定时任务每日 03:30 自动执行。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  FilledButton(
                    onPressed: state.collecting || state.running
                        ? null
                        : controller.collect,
                    child: Text(state.collecting ? '采集中…' : '手动采集'),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    state.collecting ? '后台执行，完成后自动刷新' : '异步执行，可离开本页',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ],
              ),
              AdminSectionTitle(
                '信源状态',
                trailing: '共 ${state.sources.length} 个',
              ),
              if (state.loading && state.sources.isEmpty)
                const AdminLoading()
              else if (state.sources.isEmpty)
                const AdminEmpty('暂无信源，先触发一次采集')
              else
                for (final source in state.sources) _SourceRow(source: source),
              AdminSectionTitle('AI 摘要配置', trailing: 'OpenAI 兼容接口'),
              Row(
                children: <Widget>[
                  AdminBadge(
                    summary == null
                        ? '读取中'
                        : !summary.toggleEnabled
                        ? '已暂停'
                        : summary.configured
                        ? '已启用'
                        : '未配置',
                    color: summary == null
                        ? Theme.of(context).colorScheme.outline
                        : !summary.toggleEnabled
                        ? Theme.of(context).colorScheme.tertiary
                        : summary.configured
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      summary?.toggleEnabled != false
                          ? '采集时为英文热点生成中文摘要'
                          : '暂停期间采集不调用 AI',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: summary == null || state.togglingSummary
                        ? null
                        : controller.toggleSummary,
                    child: Text(summary?.toggleEnabled != false ? '暂停' : '启用'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              AdminField(
                controller: _baseUrl,
                label: '接口地址（Base URL）',
                hint: 'https://api.deepseek.com/v1',
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _model,
                label: '模型',
                hint: 'deepseek-chat',
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _apiKey,
                label: 'API Key',
                hint: summary?.hasApiKey == true ? '已配置，留空则不修改' : 'sk-...',
                obscure: true,
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _headers,
                label: '自定义请求头（每行 Key: Value，可留空）',
                hint: 'x-opencode-session: your-session-token',
                maxLines: 3,
                minLines: 3,
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  FilledButton(
                    onPressed: state.savingSummary
                        ? null
                        : () {
                            controller
                              ..updateSummaryBaseUrl(_baseUrl.text)
                              ..updateSummaryModel(_model.text)
                              ..updateSummaryHeaders(_headers.text);
                            controller.saveSummary(_apiKey.text).then((_) {
                              _apiKey.clear();
                            });
                          },
                    child: Text(state.savingSummary ? '保存中…' : '保存'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: state.testingSummary
                        ? null
                        : controller.testSummary,
                    child: Text(state.testingSummary ? '测试中…' : '测试'),
                  ),
                ],
              ),
              if (state.testResult != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    state.testResult!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: state.testResult!.startsWith('成功')
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              AdminSectionTitle('采集记录', trailing: '共 ${state.runTotal} 条'),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  AdminChip(
                    '全部方式',
                    selected: state.filterTrigger.isEmpty,
                    onTap: () => controller.setTrigger(''),
                  ),
                  AdminChip(
                    '手动',
                    selected: state.filterTrigger == 'MANUAL',
                    onTap: () => controller.setTrigger('MANUAL'),
                  ),
                  AdminChip(
                    '定时',
                    selected: state.filterTrigger == 'SCHEDULED',
                    onTap: () => controller.setTrigger('SCHEDULED'),
                  ),
                  AdminChip(
                    '全部结果',
                    selected: state.filterResult.isEmpty,
                    onTap: () => controller.setResult(''),
                  ),
                  AdminChip(
                    '成功',
                    selected: state.filterResult == 'success',
                    onTap: () => controller.setResult('success'),
                  ),
                  AdminChip(
                    '部分失败',
                    selected: state.filterResult == 'partial',
                    onTap: () => controller.setResult('partial'),
                  ),
                  AdminChip(
                    '失败',
                    selected: state.filterResult == 'failed',
                    onTap: () => controller.setResult('failed'),
                  ),
                  AdminChip(
                    '近 7 天',
                    selected: state.filterRange == '7',
                    onTap: () => controller.setRange('7'),
                  ),
                  AdminChip(
                    '近 30 天',
                    selected: state.filterRange == '30',
                    onTap: () => controller.setRange('30'),
                  ),
                  AdminChip(
                    state.order == 'newest' ? '时间倒序 ↓' : '时间正序 ↑',
                    selected: true,
                    onTap: () => controller.updateOrder(
                      state.order == 'newest' ? 'oldest' : 'newest',
                    ),
                  ),
                  TextButton(
                    onPressed: controller.resetRunFilters,
                    child: const Text('重置'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SearchField(
                controller: _runSearch,
                onChanged: controller.searchRuns,
                placeholder: '搜索采集明细…',
              ),
              const SizedBox(height: 6),
              if (state.runsLoading && state.runs.isEmpty)
                const AdminLoading()
              else if (state.runs.isEmpty)
                const AdminEmpty('没有匹配的采集记录')
              else ...<Widget>[
                for (final run in state.runs) _RunRow(run: run),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    TextButton(
                      onPressed: state.runPage > 0
                          ? () => controller.goRunPage(state.runPage - 1)
                          : null,
                      child: const Text('上一页'),
                    ),
                    Text(
                      '第 ${state.runPage + 1} / ${state.runPages} 页',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: state.runPage < state.runPages - 1
                          ? () => controller.goRunPage(state.runPage + 1)
                          : null,
                      child: const Text('下一页'),
                    ),
                  ],
                ),
              ],
              AdminSectionTitle('模型归一重建'),
              Text(
                '按当前归一规则重算 canonical_key，合并历史重复模型实体。建议先预演查看影响；执行会重指榜单 / 别名 / 价格并删除多余实体。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  OutlinedButton(
                    onPressed: state.rebuildBusy
                        ? null
                        : () => controller.rebuild(true),
                    child: Text(state.rebuildBusy ? '处理中…' : '预演'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: state.rebuildBusy
                        ? null
                        : () async {
                            final ok = await confirmAdmin(
                              context,
                              title: '执行模型归一重建',
                              message: '将按当前归一规则合并重复模型实体，并重指榜单 / 别名 / 价格数据。该操作会修改数据库，建议先用「预演」确认影响。',
                              confirmText: '执行',
                              destructive: true,
                            );
                            if (ok) await controller.rebuild(false);
                          },
                    child: const Text('执行重建'),
                  ),
                ],
              ),
              if (state.rebuildSummary != null)
                _RebuildSummaryBlock(summary: state.rebuildSummary!),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceRow extends ConsumerWidget {
  const _SourceRow({required this.source});

  final HotSourceStatus source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        InkWell(
          onTap: source.sourceUrl.isEmpty
              ? null
              : () => ref
                    .read(linkOpenerProvider)
                    .open(Uri.parse(source.sourceUrl)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        source.displayName.isEmpty
                            ? source.sourceKey
                            : source.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        <String>[
                          source.sourceKey,
                          '${source.itemCount ?? 0} 条',
                          if (source.lastSuccessAt != null)
                            '最后成功 ${formatDateTime(source.lastSuccessAt)}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                AdminBadge(
                  switch (source.lastStatus) {
                    'SUCCESS' => '正常',
                    'FAILED' => '失败',
                    _ => '未运行',
                  },
                  color: switch (source.lastStatus) {
                    'SUCCESS' => scheme.primary,
                    'FAILED' => scheme.error,
                    _ => scheme.outline,
                  },
                ),
              ],
            ),
          ),
        ),
        if ((source.lastError ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              source.lastError!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.error),
            ),
          ),
        const AdminDivider(),
      ],
    );
  }
}

class _RunRow extends StatelessWidget {
  const _RunRow({required this.run});

  final AdminCollectRun run;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: <Widget>[
              Text(
                formatDateTime(run.startedAt).isEmpty
                    ? '—'
                    : formatDateTime(run.startedAt),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 6),
              AdminBadge(
                run.triggerType == 'MANUAL' ? '手动' : '定时',
                color: scheme.secondary,
              ),
              const SizedBox(width: 8),
              Text(
                '${run.successCount}/${run.totalSources}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: run.failedCount > 0 ? scheme.error : scheme.primary,
                ),
              ),
              if (run.failedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    '失败 ${run.failedCount}',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.error),
                  ),
                ),
            ],
          ),
        ),
        if ((run.detail ?? '').isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              run.detail!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        const AdminDivider(),
      ],
    );
  }
}

class _RebuildSummaryBlock extends StatelessWidget {
  const _RebuildSummaryBlock({required this.summary});

  final AdminRebuildSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${summary.dryRun ? '预演结果' : '已执行'} · 实体 ${summary.totalEntities} · 合并组 ${summary.groupsMerged} · 删除实体 ${summary.entitiesRemoved} · 变更 key ${summary.keysChanged}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: summary.dryRun ? scheme.tertiary : scheme.primary,
            ),
          ),
          for (final change in summary.changes.take(10))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${change.keptFrom} → ${change.newKey}',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(fontFamily: 'monospace'),
                  ),
                  if (change.removed.isNotEmpty)
                    Text(
                      '并入：${change.removed.join('、')}',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          if (summary.changes.length > 10)
            Text(
              '还有 ${summary.changes.length - 10} 组变更未显示',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.outline),
            ),
        ],
      ),
    );
  }
}
