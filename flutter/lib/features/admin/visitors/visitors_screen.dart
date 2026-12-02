import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/country_zh.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/admin_visitor.dart';
import '../../../ui/components/search_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'visitors_controller.dart';

class AdminVisitorsScreen extends ConsumerStatefulWidget {
  const AdminVisitorsScreen({super.key});

  @override
  ConsumerState<AdminVisitorsScreen> createState() =>
      _AdminVisitorsScreenState();
}

class _AdminVisitorsScreenState extends ConsumerState<AdminVisitorsScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminVisitorsProvider);
    final controller = ref.read(adminVisitorsProvider.notifier);
    ref.listen<String?>(
      adminVisitorsProvider.select((value) => value.message),
      (previous, next) {
        if (next == null || next.isEmpty) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next)));
        controller.consumeMessage();
      },
    );

    return AdminScaffold(
      title: context.tr('访客明细'),
      actions: <Widget>[
        TextButton(
          onPressed: () async {
            final ok = await confirmAdmin(
              context,
              title: context.tr('清理访客数据'),
              message: context.tr('将删除全部访客 IP 记录（UV/PV 与区域分布都会归零），此操作不可撤销。'),
              confirmText: context.tr('确认清理'),
              destructive: true,
            );
            if (ok) await controller.clearAll();
          },
          child: Text(context.tr('清理')),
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
              AdminSectionTitle(context.tr('访客概览')),
              Row(
                children: <Widget>[
                  _VisitorStat(
                    label: context.tr('访客 IP（UV）'),
                    value: state.overview.uv,
                  ),
                  const SizedBox(width: 10),
                  _VisitorStat(
                    label: context.tr('访问次数（PV）'),
                    value: state.overview.pv,
                  ),
                  const SizedBox(width: 10),
                  _VisitorStat(
                    label: context.tr('未知区域'),
                    value: state.overview.unknownRegion,
                    trailing: '${state.overview.unknownRegionPercent}%',
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  context.tr('按 IP 归并统计；区域来自 IP 归属地库，内网/保留地址会归为未知区域。'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              AdminSectionTitle(
                context.tr('IP 明细'),
                trailing: context.tr('共 {count} 条', {'count': state.total}),
              ),
              SearchField(
                controller: _search,
                onChanged: controller.search,
                placeholder: context.tr('搜索 IP / 国家 / 省份 / 城市'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  AdminChip(
                    context.tr('最近访问'),
                    selected: state.sortBy == 'lastVisitTime',
                    onTap: () => controller.setSort('lastVisitTime'),
                  ),
                  AdminChip(
                    context.tr('访问次数'),
                    selected: state.sortBy == 'visitCount',
                    onTap: () => controller.setSort('visitCount'),
                  ),
                  TextButton(
                    onPressed: controller.toggleOrder,
                    child: Text(
                      state.order == 'desc'
                          ? context.tr('降序 ↓')
                          : context.tr('升序 ↑'),
                    ),
                  ),
                ],
              ),
              if (state.loading && state.items.isEmpty)
                const AdminLoading()
              else if (state.items.isEmpty)
                AdminEmpty(context.tr('暂无访客 IP 数据'))
              else ...<Widget>[
                for (final item in state.items) _VisitorRow(item: item),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    TextButton(
                      onPressed: state.page > 1
                          ? () => controller.goPage(state.page - 1)
                          : null,
                      child: Text(context.tr('上一页')),
                    ),
                    Text(
                      context.tr('第 {page} / {total} 页', {
                        'page': state.page,
                        'total': state.totalPages,
                      }),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: state.page < state.totalPages
                          ? () => controller.goPage(state.page + 1)
                          : null,
                      child: Text(context.tr('下一页')),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _VisitorStat extends StatelessWidget {
  const _VisitorStat({required this.label, required this.value, this.trailing});

  final String label;
  final int value;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '$value',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 3, bottom: 2),
                    child: Text(
                      trailing!,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitorRow extends StatelessWidget {
  const _VisitorRow({required this.item});

  final AdminVisitorIp item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final location =
        <String>[
              countryZh(item.country) ?? '',
              item.province ?? '',
              item.city ?? '',
            ]
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty && part != '未知')
            .join(' · ');
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.ip,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontFamily: 'monospace'),
                    ),
                    Text(
                      location.isEmpty ? context.tr('未知区域') : location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    context.tr('{count} 次', {'count': item.visitCount}),
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: scheme.primary),
                  ),
                  Text(
                    formatDateTime(item.lastVisitTime).isEmpty
                        ? '—'
                        : formatDateTime(item.lastVisitTime),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ],
          ),
        ),
        const AdminDivider(),
      ],
    );
  }
}
