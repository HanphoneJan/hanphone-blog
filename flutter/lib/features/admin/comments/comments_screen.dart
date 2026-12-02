import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/comment.dart';
import '../../../ui/components/search_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'comments_controller.dart';

class AdminCommentsScreen extends ConsumerStatefulWidget {
  const AdminCommentsScreen({super.key});

  @override
  ConsumerState<AdminCommentsScreen> createState() =>
      _AdminCommentsScreenState();
}

class _AdminCommentsScreenState extends ConsumerState<AdminCommentsScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminCommentsProvider);
    final controller = ref.read(adminCommentsProvider.notifier);
    final keyword = state.keyword.trim().toLowerCase();
    final filtered = keyword.isEmpty
        ? state.items
        : state.items
              .where(
                (item) =>
                    item.content.toLowerCase().contains(keyword) ||
                    item.nickname.toLowerCase().contains(keyword) ||
                    (item.blogTitle ?? '').toLowerCase().contains(keyword),
              )
              .toList(growable: false);

    return AdminScaffold(
      title: context.tr('评论管理'),
      child: RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SearchField(
                controller: _search,
                onChanged: controller.search,
                placeholder: context.tr('搜索评论 / 昵称 / 文章'),
              ),
            ),
            Text(
              context.tr('共 {count} 条', {'count': filtered.length}),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (state.loading && state.items.isEmpty)
              const AdminLoading()
            else if (state.error != null && state.items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  state.error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              )
            else if (filtered.isEmpty)
              AdminEmpty(context.tr('没有匹配的评论'))
            else
              for (final comment in filtered)
                _CommentRow(
                  comment: comment,
                  onDelete: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('删除评论'),
                      message: context.tr('「{preview}」删除后不可恢复，确定继续？', {
                        'preview': comment.content.length > 40
                            ? '${comment.content.substring(0, 40)}…'
                            : comment.content,
                      }),
                      confirmText: context.tr('删除'),
                      destructive: true,
                    );
                    if (ok) {
                      if (!context.mounted) return;
                      await runAdminAction(
                        context,
                        () => controller.delete(comment),
                      );
                    }
                  },
                ),
          ],
        ),
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({required this.comment, required this.onDelete});

  final Comment comment;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            comment.nickname.isEmpty
                                ? context.tr('匿名')
                                : comment.nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                        const SizedBox(width: 6),
                        AdminBadge(
                          comment.adminComment
                              ? context.tr('博主')
                              : context.tr('用户'),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formatDateTime(comment.createTime),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.outline),
                        ),
                      ],
                    ),
                    if ((comment.blogTitle ?? '').isNotEmpty)
                      Text(
                        '《${comment.blogTitle}》',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.primary),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(comment.content),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('删除'),
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline, color: scheme.error),
              ),
            ],
          ),
        ),
        const AdminDivider(),
      ],
    );
  }
}
