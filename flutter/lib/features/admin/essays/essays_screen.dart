import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/format.dart';
import '../../../data/model/essay.dart';
import '../../../ui/components/list_footer.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'essays_controller.dart';

class AdminEssaysScreen extends ConsumerWidget {
  const AdminEssaysScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminEssaysProvider);
    final controller = ref.read(adminEssaysProvider.notifier);
    return AdminScaffold(
      title: '随笔管理',
      fab: FloatingActionButton.extended(
        onPressed: () async {
          final changed = await context.push<bool>('/admin/essays/new');
          if (changed == true) await controller.refresh();
        },
        icon: const Icon(Icons.add),
        label: const Text('新建'),
      ),
      child: RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: state.items.length + 1,
          itemBuilder: (context, index) {
            if (index >= state.items.length) {
              if (state.loading && state.items.isEmpty) {
                return const AdminLoading();
              }
              if (state.error != null && state.items.isEmpty) {
                return AdminEmpty(state.error!);
              }
              if (state.items.isEmpty) {
                return const AdminEmpty('还没有随笔，点右下角新建');
              }
              if (state.hasMore) {
                return Center(
                  child: TextButton(
                    onPressed: state.loadingMore ? null : controller.loadMore,
                    child: Text(state.loadingMore ? '加载中…' : '加载更多'),
                  ),
                );
              }
              return const ListFooter(loadingMore: false, hasMore: false);
            }
            final essay = state.items[index];
            return Column(
              children: <Widget>[
                _EssayRow(
                  essay: essay,
                  onEdit: () async {
                    final changed = await context.push<bool>(
                      '/admin/essays/${essay.id}/edit',
                      extra: essay,
                    );
                    if (changed == true) await controller.refresh();
                  },
                  onPublish: () => controller.togglePublished(essay),
                  onRecommend: () => controller.toggleRecommend(essay),
                  onDelete: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: '删除随笔',
                      message: '「${essay.title}」的附件会一并从服务器删除，确定继续？',
                      confirmText: '删除',
                      destructive: true,
                    );
                    if (ok) await controller.delete(essay);
                  },
                ),
                const AdminDivider(),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EssayRow extends StatelessWidget {
  const _EssayRow({
    required this.essay,
    required this.onEdit,
    required this.onPublish,
    required this.onRecommend,
    required this.onDelete,
  });

  final Essay essay;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onRecommend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          essay.title.isEmpty ? '（无标题）' : essay.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (essay.recommend) ...<Widget>[
                        const SizedBox(width: 6),
                        const AdminStarMark(),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      AdminBadge(
                        essay.published == true ? '已发布' : '草稿',
                        color: essay.published == true
                            ? scheme.primary
                            : scheme.outline,
                      ),
                      Text(
                        '${formatDate(essay.createTime)} · ${essay.files.length} 个附件',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AdminRowMenu(<AdminMenuAction>[
              AdminMenuAction('编辑', onTap: onEdit),
              AdminMenuAction(
                essay.published == true ? '取消发布' : '发布',
                onTap: onPublish,
              ),
              AdminMenuAction(
                essay.recommend ? '取消推荐' : '推荐',
                onTap: onRecommend,
              ),
              AdminMenuAction('删除', onTap: onDelete, destructive: true),
            ]),
          ],
        ),
      ),
    );
  }
}
