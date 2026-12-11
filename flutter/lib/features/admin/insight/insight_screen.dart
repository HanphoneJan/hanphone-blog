import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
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
      title: context.tr('聚合数据'),
      actions: <Widget>[
        IconButton(
          tooltip: context.tr('刷新'),
          onPressed: state.loading ? null : controller.loadAll,
          icon: const Icon(Icons.refresh_outlined),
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
                  Text(
                    context.tr('采集状态：'),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  AdminBadge(
                    state.running || state.collecting
                        ? context.tr('进行中')
                        : context.tr('空闲'),
                    color: state.running || state.collecting
                        ? Theme.of(context).colorScheme.secondary
                        : Theme.of(context).colorScheme.primary,
                  ),
                  if (state.sources.isNotEmpty)
                    Text(
                      ' · ${context.tr('{ok}/{total} 信源正常', {'ok': state.healthyCount, 'total': state.sources.length})}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  '触发后服务端后台采集 GitHub / Hugging Face / AI 要闻与模型榜单，完成后给订阅设备推送热点更新；定时任务每日 03:30 自动执行。',
                ),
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
                    child: Text(
                      state.collecting
                          ? context.tr('采集中…')
                          : context.tr('手动采集'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    state.collecting
                        ? context.tr('后台执行，完成后自动刷新')
                        : context.tr('异步执行，可离开本页'),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ],
              ),
              AdminSectionTitle(
                context.tr('信源状态'),
                trailing: context.tr('共 {count} 个', {
                  'count': state.sources.length,
                }),
              ),
              if (state.loading && state.sources.isEmpty)
                const AdminLoading()
              else if (state.sources.isEmpty)
                AdminEmpty(context.tr('暂无信源，先触发一次采集'))
              else
                for (final source in state.sources) _SourceRow(source: source),
              AdminSectionTitle(
                context.tr('AI 摘要配置'),
                trailing: context.tr('OpenAI 兼容接口'),
              ),
              Row(
                children: <Widget>[
                  AdminBadge(
                    summary == null
                        ? context.tr('读取中')
                        : !summary.toggleEnabled
                        ? context.tr('已暂停')
                        : summary.configured
                        ? context.tr('已启用')
                        : context.tr('未配置'),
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
                          ? context.tr('采集时为英文热点生成中文摘要')
                          : context.tr('暂停期间采集不调用 AI'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: summary == null || state.togglingSummary
                        ? null
                        : controller.toggleSummary,
                    child: Text(
                      summary?.toggleEnabled != false
                          ? context.tr('暂停')
                          : context.tr('启用'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              AdminField(
                controller: _baseUrl,
                label: context.tr('接口地址（Base URL）'),
                hint: 'https://api.deepseek.com/v1',
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _model,
                label: context.tr('模型'),
                hint: 'deepseek-chat',
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _apiKey,
                label: 'API Key',
                hint: summary?.hasApiKey == true
                    ? context.tr('已配置，留空则不修改')
                    : 'sk-...',
                obscure: true,
              ),
              const SizedBox(height: 8),
              AdminField(
                controller: _headers,
                label: context.tr('自定义请求头（每行 Key: Value，可留空）'),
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
                    child: Text(
                      state.savingSummary
                          ? context.tr('保存中…')
                          : context.tr('保存'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: state.testingSummary
                        ? null
                        : controller.testSummary,
                    child: Text(
                      state.testingSummary
                          ? context.tr('测试中…')
                          : context.tr('测试'),
                    ),
                  ),
                ],
              ),
              if (state.testResult != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    state.testResult!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: state.testResult!.startsWith(context.tr('失败'))
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              AdminSectionTitle(
                context.tr('采集记录'),
                trailing: context.tr('共 {count} 条', {'count': state.runTotal}),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  AdminChip(
                    context.tr('全部方式'),
                    selected: state.filterTrigger.isEmpty,
                    onTap: () => controller.setTrigger(''),
                  ),
                  AdminChip(
                    context.tr('手动'),
                    selected: state.filterTrigger == 'MANUAL',
                    onTap: () => controller.setTrigger('MANUAL'),
                  ),
                  AdminChip(
                    context.tr('定时'),
                    selected: state.filterTrigger == 'SCHEDULED',
                    onTap: () => controller.setTrigger('SCHEDULED'),
                  ),
                  AdminChip(
                    context.tr('全部结果'),
                    selected: state.filterResult.isEmpty,
                    onTap: () => controller.setResult(''),
                  ),
                  AdminChip(
                    context.tr('成功'),
                    selected: state.filterResult == 'success',
                    onTap: () => controller.setResult('success'),
                  ),
                  AdminChip(
                    context.tr('部分失败'),
                    selected: state.filterResult == 'partial',
                    onTap: () => controller.setResult('partial'),
                  ),
                  AdminChip(
                    context.tr('失败'),
                    selected: state.filterResult == 'failed',
                    onTap: () => controller.setResult('failed'),
                  ),
                  AdminChip(
                    context.tr('近 7 天'),
                    selected: state.filterRange == '7',
                    onTap: () => controller.setRange('7'),
                  ),
                  AdminChip(
                    context.tr('近 30 天'),
                    selected: state.filterRange == '30',
                    onTap: () => controller.setRange('30'),
                  ),
                  AdminChip(
                    state.order == 'newest'
                        ? context.tr('时间倒序 ↓')
                        : context.tr('时间正序 ↑'),
                    selected: true,
                    onTap: () => controller.updateOrder(
                      state.order == 'newest' ? 'oldest' : 'newest',
                    ),
                  ),
                  TextButton(
                    onPressed: controller.resetRunFilters,
                    child: Text(context.tr('重置')),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SearchField(
                controller: _runSearch,
                onChanged: controller.searchRuns,
                placeholder: context.tr('搜索采集明细…'),
              ),
              const SizedBox(height: 6),
              if (state.runsLoading && state.runs.isEmpty)
                const AdminLoading()
              else if (state.runs.isEmpty)
                AdminEmpty(context.tr('没有匹配的采集记录'))
              else ...<Widget>[
                for (final run in state.runs) _RunRow(run: run),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    TextButton(
                      onPressed: state.runPage > 0
                          ? () => controller.goRunPage(state.runPage - 1)
                          : null,
                      child: Text(context.tr('上一页')),
                    ),
                    Text(
                      context.tr('第 {page} / {total} 页', {
                        'page': state.runPage + 1,
                        'total': state.runPages,
                      }),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: state.runPage < state.runPages - 1
                          ? () => controller.goRunPage(state.runPage + 1)
                          : null,
                      child: Text(context.tr('下一页')),
                    ),
                  ],
                ),
              ],
              AdminSectionTitle(context.tr('模型归一重建')),
              Text(
                context.tr(
                  '按当前归一规则重算 canonical_key，合并历史重复模型实体。建议先预演查看影响；执行会重指榜单 / 别名 / 价格并删除多余实体。',
                ),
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
                    child: Text(
                      state.rebuildBusy ? context.tr('处理中…') : context.tr('预演'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: state.rebuildBusy
                        ? null
                        : () async {
                            final ok = await confirmAdmin(
                              context,
                              title: context.tr('执行模型归一重建'),
                              message: context.tr(
                                '将按当前归一规则合并重复模型实体，并重指榜单 / 别名 / 价格数据。该操作会修改数据库，建议先用「预演」确认影响。',
                              ),
                              confirmText: context.tr('执行'),
                              destructive: true,
                            );
                            if (ok) await controller.rebuild(false);
                          },
                    child: Text(context.tr('执行重建')),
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
                          context.tr('{count} 条', {
                            'count': source.itemCount ?? 0,
                          }),
                          if (source.lastSuccessAt != null)
                            context.tr('最后成功 {time}', {
                              'time': formatDateTime(source.lastSuccessAt),
                            }),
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
                    'SUCCESS' => context.tr('正常'),
                    'FAILED' => context.tr('失败'),
                    _ => context.tr('未运行'),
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
                run.triggerType == 'MANUAL'
                    ? context.tr('手动')
                    : context.tr('定时'),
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
                    context.tr('失败 {count}', {'count': run.failedCount}),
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
            context.tr(
              '{status} · 实体 {entities} · 合并组 {groups} · 删除实体 {removed} · 变更 key {keys}',
              {
                'status': summary.dryRun
                    ? context.tr('预演结果')
                    : context.tr('已执行'),
                'entities': summary.totalEntities,
                'groups': summary.groupsMerged,
                'removed': summary.entitiesRemoved,
                'keys': summary.keysChanged,
              },
            ),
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
                      context.tr('并入：{list}', {
                        'list': change.removed.join('、'),
                      }),
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          if (summary.changes.length > 10)
            Text(
              context.tr('还有 {count} 组变更未显示', {
                'count': summary.changes.length - 10,
              }),
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.outline),
            ),
        ],
      ),
    );
  }
}
