import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/breakpoints.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../data/model/site_stats.dart';
import '../../data/model/user.dart';
import '../../data/repo/blog_repository.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/user_widgets.dart';
import '../notification/notification_provider.dart';
import 'profile_edit_dialog.dart';

/// 我的：布局对齐原生 `ProfileScreen` —— 居中身份区 + 站点统计卡片 + 账号入口卡片，
/// 页面顶部不再重复「我的」标题（底部导航已经说明了当前页面）。
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth?.user;
    final unread = ref.watch(unreadCountProvider);
    final stats = ref.watch(siteStatsProvider).value;
    final visits = ref.watch(visitCountProvider).value;

    Future<void> refresh() async {
      ref.invalidate(siteStatsProvider);
      ref.invalidate(visitCountProvider);
      await Future.wait<void>(<Future<void>>[
        ref.read(siteStatsProvider.future),
        ref.read(visitCountProvider.future),
      ]).catchError((Object _) => <void>[]);
    }

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          child: ContentWidth(
            maxWidth: 760,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 8),
                user == null
                    ? _GuestIdentity(onLogin: () => context.push('/login'))
                    : _UserIdentity(
                        user: user,
                        onEdit: () {
                          // 窄屏（原生手机）点头像直接弹「编辑资料」；
                          // 桌面保持整页编辑。
                          final compact = breakpointOf(
                            MediaQuery.sizeOf(context).width,
                          ).isCompact;
                          if (compact) {
                            showProfileEditDialog(context, user);
                          } else {
                            context.push('/me/edit');
                          }
                        },
                      ),
                const SizedBox(height: 20),
                _StatsCard(stats: stats, visits: visits),
                const SizedBox(height: 20),
                _EntryCard(
                  children: <Widget>[
                    _EntryTile(
                      icon: Icons.notifications_outlined,
                      label: context.tr('通知'),
                      description: unread > 0
                          ? context.tr('{count} 条未读', {'count': unread})
                          : context.tr('评论与回复提醒'),
                      descriptionHighlighted: unread > 0,
                      onTap: () => context.push('/notifications'),
                    ),
                    _EntryTile(
                      icon: Icons.bookmark_border,
                      label: context.tr('我的收藏'),
                      description: context.tr('博客 · 随笔 · 文档'),
                      onTap: () => context.push('/bookmarks'),
                    ),
                    _EntryTile(
                      icon: Icons.share_outlined,
                      label: context.tr('友链'),
                      description: context.tr('小伙伴的博客'),
                      onTap: () => context.push('/friendlinks'),
                    ),
                    _EntryTile(
                      icon: Icons.auto_stories_outlined,
                      label: context.tr('技术文档'),
                      description: context.tr('笔记 · 算法训练'),
                      onTap: () => _openDocs(context, ref),
                    ),
                    _EntryTile(
                      icon: Icons.settings_outlined,
                      label: context.tr('设置'),
                      description: context.tr('账号与偏好'),
                      onTap: () => context.push('/settings'),
                    ),
                  ],
                ),
                // 管理入口：与原生一致，单独成组放在账号入口下方，不混进上面的卡片。
                if (user?.isAdmin == true) ...<Widget>[
                  const SizedBox(height: 20),
                  SectionHeader(title: context.tr('管理')),
                  _EntryCard(
                    children: <Widget>[
                      _EntryTile(
                        icon: Icons.admin_panel_settings_outlined,
                        label: context.tr('管理中心'),
                        description: context.tr('内容 · 站点 · 文件'),
                        onTap: () => context.push('/admin'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 技术文档站是独立站点（VuePress + PWA）：交给系统浏览器，
  /// 站点自己的离线包与「添加到主屏」才能生效。
  Future<void> _openDocs(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(linkOpenerProvider)
        .open(Uri.parse(AppConfig.docsSite));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('无法打开浏览器'))),
      );
    }
  }
}

class _GuestIdentity extends StatelessWidget {
  const _GuestIdentity({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        ClipOval(
          child: Image.asset(
            'assets/tray_icon.png',
            width: 80,
            height: 80,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 10),
        Text(context.tr('云林有风'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 2),
        Text(
          context.tr('Hanphone 的个人博客 · 记录与分享'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.tr('登录后可聊天、点赞、评论'),
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: onLogin, child: Text(context.tr('登录'))),
      ],
    );
  }
}

class _UserIdentity extends StatelessWidget {
  const _UserIdentity({required this.user, required this.onEdit});

  final User user;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final username = user.username;
    return Column(
      children: <Widget>[
        GestureDetector(
          onTap: onEdit,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Avatar(
                url: user.avatar,
                name: user.displayName,
                size: 76,
                radius: 38,
              ),
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.edit, size: 12, color: scheme.onPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          user.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(
          height: 20,
          child: Center(
            child: username == null || username.isEmpty
                ? null
                : Text(
                    '@$username',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats, required this.visits});

  final SiteStats? stats;
  final int? visits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = <(String, int)>[
      (context.tr('博客'), stats?.blogCount ?? 0),
      (context.tr('随笔'), stats?.essayCount ?? 0),
      (context.tr('项目'), stats?.projectCount ?? 0),
      (context.tr('留言'), stats?.messageCount ?? 0),
      (context.tr('文档'), stats?.docCount ?? 0),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                for (final item in items)
                  Column(
                    children: <Widget>[
                      Text(
                        '${item.$2}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        item.$1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: scheme.outline.withValues(alpha: 0.2)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  context.tr('累计访问量'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  visits == null ? '—' : '$visits',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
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

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        children: <Widget>[
          for (var i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) Divider(color: scheme.outline.withValues(alpha: 0.12)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
    this.descriptionHighlighted = false,
  });

  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;
  final bool descriptionHighlighted;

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
            Icon(icon, size: 24, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            Text(
              description,
              style: theme.textTheme.labelSmall?.copyWith(
                color: descriptionHighlighted ? scheme.primary : scheme.outline,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_outlined, size: 20, color: scheme.outline),
          ],
        ),
      ),
    );
  }
}
