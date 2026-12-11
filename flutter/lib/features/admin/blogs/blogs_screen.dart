import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/blog.dart';
import '../../../ui/components/list_footer.dart';
import '../../../ui/components/search_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'blogs_controller.dart';

class AdminBlogsScreen extends ConsumerStatefulWidget {
  const AdminBlogsScreen({super.key});

  @override
  ConsumerState<AdminBlogsScreen> createState() => _AdminBlogsScreenState();
}

class _AdminBlogsScreenState extends ConsumerState<AdminBlogsScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminBlogsProvider);
    final controller = ref.read(adminBlogsProvider.notifier);
    return AdminScaffold(
      title: context.tr('博客管理'),
      fab: FloatingActionButton.extended(
        onPressed: () async {
          final changed = await context.push<bool>('/admin/blogs/new');
          if (changed == true) await controller.refresh();
        },
        icon: const Icon(Icons.add_outlined),
        label: Text(context.tr('新建')),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SearchField(
              controller: _search,
              onChanged: controller.search,
              placeholder: context.tr('按标题搜索'),
            ),
          ),
          Expanded(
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
                      return AdminEmpty(context.tr('没有匹配的博客'));
                    }
                    if (state.hasMore) {
                      return Center(
                        child: TextButton(
                          onPressed: state.loadingMore
                              ? null
                              : controller.loadMore,
                          child: Text(
                            state.loadingMore
                                ? context.tr('加载中…')
                                : context.tr('加载更多'),
                          ),
                        ),
                      );
                    }
                    return const ListFooter(loadingMore: false, hasMore: false);
                  }
                  final blog = state.items[index];
                  return Column(
                    children: <Widget>[
                      _BlogRow(
                        blog: blog,
                        onEdit: () async {
                          final changed = await context.push<bool>(
                            '/admin/blogs/${blog.id}/edit',
                            extra: blog,
                          );
                          if (changed == true) await controller.refresh();
                        },
                        onPublish: () => controller.togglePublished(blog),
                        onRecommend: () => controller.toggleRecommend(blog),
                        onDelete: () async {
                          final ok = await confirmAdmin(
                            context,
                            title: context.tr('删除博客'),
                            message: context.tr(
                              '「{title}」删除后不可恢复（封面图会一并从服务器删除），确定继续？',
                              {'title': blog.title},
                            ),
                            confirmText: context.tr('删除'),
                            destructive: true,
                          );
                          if (ok) await controller.delete(blog);
                        },
                      ),
                      const AdminDivider(),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlogRow extends StatelessWidget {
  const _BlogRow({
    required this.blog,
    required this.onEdit,
    required this.onPublish,
    required this.onRecommend,
    required this.onDelete,
  });

  final Blog blog;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onRecommend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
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
                        blog.title.isEmpty ? context.tr('（无标题）') : blog.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (blog.recommend) ...<Widget>[
                      const SizedBox(width: 6),
                      const AdminStarMark(),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    AdminBadge(
                      blog.published ? context.tr('已发布') : context.tr('草稿'),
                      color: blog.published ? scheme.primary : scheme.outline,
                    ),
                    if ((blog.type?.name ?? '').isNotEmpty)
                      AdminBadge(blog.type!.name, color: scheme.secondary),
                    Text(
                      '${formatDate(blog.createTime)} · ${context.tr('{count} 阅读', {'count': blog.views})}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AdminRowMenu(<AdminMenuAction>[
            AdminMenuAction(context.tr('编辑'), onTap: onEdit),
            AdminMenuAction(
              blog.published ? context.tr('取消发布') : context.tr('发布'),
              onTap: onPublish,
            ),
            AdminMenuAction(
              blog.recommend ? context.tr('取消推荐') : context.tr('推荐'),
              onTap: onRecommend,
            ),
            AdminMenuAction(
              context.tr('删除'),
              onTap: onDelete,
              destructive: true,
            ),
          ]),
        ],
      ),
    );
  }
}
