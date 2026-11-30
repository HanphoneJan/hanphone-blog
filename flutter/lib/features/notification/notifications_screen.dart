import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/format.dart';
import '../../data/model/notification.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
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
      ref.read(linkOpenerProvider).open(Uri.parse(url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final async = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('通知'),
        actions: <Widget>[
          if (loggedIn)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: const Text('全部已读'),
            ),
        ],
      ),
      body: !loggedIn
          ? _LoginPrompt(onLogin: () => context.push('/login'))
          : RefreshIndicator(
              onRefresh: () =>
                  ref.read(notificationsProvider.notifier).refresh(),
              child: async.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (error, stackTrace) => ListView(
                  children: <Widget>[
                    AppErrorView(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(notificationsProvider),
                    ),
                  ],
                ),
                data: (feed) {
                  if (feed.items.isEmpty) {
                    return ListView(
                      children: const <Widget>[
                        AppEmptyView(message: '还没有通知'),
                      ],
                    );
                  }
                  return ListView.separated(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: feed.items.length + (feed.loadingMore ? 1 : 0),
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1, indent: 66),
                    itemBuilder: (context, index) {
                      if (index >= feed.items.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      final item = feed.items[index];
                      return ContentWidth(
                        maxWidth: 820,
                        padding: EdgeInsets.zero,
                        child: _NotificationTile(
                          item: item,
                          onTap: () => _open(item),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                Avatar(url: item.actorAvatar, size: 38),
                if (!item.read)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 8,
                      height: 8,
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
                  Text.rich(
                    TextSpan(
                      children: <TextSpan>[
                        TextSpan(
                          text: item.actorName ?? '有人',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' ${item.title}'),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (item.excerpt != null && item.excerpt!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      item.excerpt!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    formatDateTime(item.createTime),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.notifications_none_rounded, size: 42),
          const SizedBox(height: 10),
          const Text('登录后查看站内通知'),
          const SizedBox(height: 14),
          FilledButton(onPressed: onLogin, child: const Text('去登录')),
        ],
      ),
    );
  }
}
