import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config.dart';
import '../../core/platform/link_opener.dart';
import '../../data/model/site_stats.dart';
import '../../data/model/user.dart';
import '../../data/repo/blog_repository.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';
import '../notification/notification_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth?.user;
    final unread = ref.watch(unreadCountProvider);
    final stats = ref.watch(siteStatsProvider).value;
    final theme = Theme.of(context);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          ContentWidth(
            maxWidth: 760,
            child: Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 10),
              child: Text(
                '我的',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          ContentWidth(
            maxWidth: 760,
            child: user == null
                ? _GuestCard(onLogin: () => context.push('/login'))
                : _UserCard(
                    user: user,
                    onEdit: () => context.push('/me/edit'),
                  ),
          ),
          const SizedBox(height: 12),
          ContentWidth(
            maxWidth: 760,
            child: _StatsCard(stats: stats),
          ),
          const SizedBox(height: 14),
          ContentWidth(
            maxWidth: 760,
            child: _EntryCard(
              children: <Widget>[
                _EntryTile(
                  icon: Icons.notifications_none_rounded,
                  label: '通知',
                  trailing: unread > 0
                      ? _CountBadge(count: unread, tone: theme.colorScheme.error)
                      : null,
                  onTap: () => context.push('/notifications'),
                ),
                _EntryTile(
                  icon: Icons.bookmark_border_rounded,
                  label: '我的收藏',
                  onTap: () => context.push('/bookmarks'),
                ),
                _EntryTile(
                  icon: Icons.link_rounded,
                  label: '友链',
                  onTap: () => context.push('/friendlinks'),
                ),
                if (user != null)
                  _EntryTile(
                    icon: Icons.devices_other_rounded,
                    label: '登录设备',
                    onTap: () => context.push('/sessions'),
                  ),
                _EntryTile(
                  icon: Icons.settings_outlined,
                  label: '设置',
                  onTap: () => context.push('/settings'),
                ),
                _EntryTile(
                  icon: Icons.public_rounded,
                  label: '前往博客网站',
                  onTap: () => ref
                      .read(linkOpenerProvider)
                      .open(Uri.parse(AppConfig.siteBase)),
                ),
              ],
            ),
          ),
          if (user != null) ...<Widget>[
            const SizedBox(height: 16),
            ContentWidth(
              maxWidth: 760,
              child: OutlinedButton.icon(
                onPressed: () => _confirmSignOut(context, ref),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('退出登录'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  minimumSize: const Size.fromHeight(42),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('退出后本机将清除登录态，收藏与通知需要重新登录。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authControllerProvider.notifier).signOut();
  }
}

class _GuestCard extends StatelessWidget {
  const _GuestCard({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: <Widget>[
          const Avatar(size: 56, radius: 14),
          const SizedBox(height: 12),
          Text(
            '还没有登录',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '登录后可评论、收藏，并同步站内通知与登录设备。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 180,
            height: 40,
            child: FilledButton(
              onPressed: onLogin,
              child: const Text('登录 / 注册'),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onEdit});

  final User user;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Avatar(url: user.avatar, size: 58, radius: 14),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (user.isAdmin) ...<Widget>[
                      const SizedBox(width: 6),
                      const TypeBadge(label: '管理员'),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  user.username == null ? '' : '@${user.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('编辑'),
          ),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final SiteStats? stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = <String, int>{
      '博客': stats?.blogCount ?? 0,
      '随笔': stats?.essayCount ?? 0,
      '项目': stats?.projectCount ?? 0,
      '文档': stats?.docCount ?? 0,
      '留言': stats?.messageCount ?? 0,
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          for (final item in items.entries)
            Expanded(
              child: Column(
                children: <Widget>[
                  Text(
                    stats == null ? '—' : '${item.value}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.key,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            ?trailing,
            const SizedBox(width: 4),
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

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count, required this.tone});

  final int count;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: tone,
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
