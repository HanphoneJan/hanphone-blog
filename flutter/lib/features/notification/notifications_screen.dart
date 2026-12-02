import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/url.dart';
import '../../core/utils/format.dart';
import '../../data/model/notification.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/list_footer.dart';
import '../../ui/components/user_widgets.dart';
import 'notification_provider.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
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
    if (_scrollController.position.extentAfter < 300) {
      ref.read(notificationsProvider.notifier).loadMore();
    }
  }

  Future<void> _open(NotificationItem item) async {
    await ref.read(notificationsProvider.notifier).markRead(item);
    if (!mounted) return;
    if (item.targetType == 'BLOG' && item.targetId > 0) {
      context.push('/blog/${item.targetId}');
      return;
    }
    if (item.targetType == 'ESSAY' && item.targetId > 0) {
      context.push('/essays/${item.targetId}');
      return;
    }
    final url = item.url;
    if (url != null && url.isNotEmpty) {
      ref.read(linkOpenerProvider).open(Uri.parse(normalizeHttpUrl(url)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final async = ref.watch(notificationsProvider);
    final feed = async.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('通知')),
        actions: <Widget>[
          // 对齐原生：登录且有未读才给「全部已读」。
          if (loggedIn && (feed?.unread ?? 0) > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: Text(context.tr('全部已读')),
            ),
        ],
      ),
      body: !loggedIn
          ? _LoginPrompt(onLogin: () => context.push('/login'))
          : RefreshIndicator(
              onRefresh: () =>
                  ref.read(notificationsProvider.notifier).refresh(),
              child: _buildList(async),
            ),
    );
  }

  Widget _buildList(AsyncValue<NotificationFeed> async) {
    final feed = async.value;
    final items = feed?.items ?? const <NotificationItem>[];

    if (items.isEmpty && async.isLoading && !async.hasError) {
      return const RowListSkeleton(
        count: 6,
        leading: 40,
        maxWidth: 820,
        trailingWidth: 52,
        showDividers: true,
      );
    }
    if (items.isEmpty && async.hasError) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          AppErrorView(
            message: async.error?.toString() ?? L10n.tr('加载失败'),
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
        ],
      );
    }
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[AppEmptyView(message: L10n.tr('暂无通知'))],
      );
    }
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index >= items.length) {
          return ContentWidth(
            maxWidth: 820,
            padding: EdgeInsets.zero,
            child: ListFooter(
              loadingMore: feed?.loadingMore ?? false,
              hasMore: feed?.hasMore ?? false,
              showText: items.isNotEmpty,
            ),
          );
        }
        final item = items[index];
        return ContentWidth(
          maxWidth: 820,
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _NotificationTile(item: item, onTap: () => _open(item)),
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outline
                    .withValues(alpha: 0.1),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 单条通知：头像（未读小圆点）+ 昵称/类型 + 摘要 + 时间。
class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rawName = item.actorName?.trim() ?? '';
    final actorName = rawName.isEmpty ? context.tr('有人') : rawName;
    final excerpt = item.excerpt?.trim() ?? '';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Avatar(url: item.actorAvatar, name: actorName, size: 40),
                if (!item.read)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: scheme.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          actorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _typeLabel(item.type),
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  if (excerpt.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatDateTime(item.createTime),
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _typeLabel(String type) => switch (type.toUpperCase()) {
  'BLOG_COMMENT' => L10n.tr('博客评论'),
  'ESSAY_COMMENT' => L10n.tr('随笔评论'),
  _ => L10n.tr('通知'),
};

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(context.tr('请先登录'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              context.tr('登录后可查看评论与回复提醒'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onLogin, child: Text(context.tr('去登录'))),
          ],
        ),
      ),
    );
  }
}
