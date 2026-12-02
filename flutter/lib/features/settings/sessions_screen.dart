import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/login_session.dart';
import '../../data/repo/account_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/content_width.dart';

final FutureProvider<List<LoginSession>> sessionsProvider =
    FutureProvider.autoDispose<List<LoginSession>>((ref) {
      final session = ref.watch(authControllerProvider);
      if (session?.user == null) {
        return Future<List<LoginSession>>.value(const <LoginSession>[]);
      }
      return ref.watch(accountRepositoryProvider).sessions();
    });

/// 登录设备：查看当前账号登录过的设备，下线其他设备。
///
/// 对齐原生 `SessionsScreen.kt`：
/// - 本机（current）不提供「下线」，避免误触把自己踢掉；
/// - 只有本机在服务端已被吊销/过期时才给「退出登录」，直接执行（不再二次确认）；
/// - 下线他机才弹确认框。
class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  bool _busy = false;

  /// 本机已失效/过期时的「退出登录」：只清本地，不再打 /auth（与原生一致）。
  Future<void> _exitCurrent() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signOut(revokeRemote: false);
      messenger.showSnackBar(SnackBar(content: Text(L10n.tr('已退出登录'))));
      if (!mounted) return;
      context.go('/me');
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeOther(LoginSession session) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('下线该设备？')),
        content: Text(
          dialogContext.tr('「{device}」将立即退出登录，需要重新登录才能继续使用。', {
            'device': _deviceTitle(session),
          }),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('取消')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: Text(dialogContext.tr('下线')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(accountRepositoryProvider).revokeSession(session.sid);
      ref.invalidate(sessionsProvider);
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;

    Widget body;
    if (!loggedIn) {
      body = Center(child: AppEmptyView(message: L10n.tr('请先登录')));
    } else {
      body = ref
          .watch(sessionsProvider)
          .when(
            loading: () => const RowListSkeleton(
              count: 5,
              leading: null,
              maxWidth: 820,
              lineCount: 3,
              trailingWidth: 56,
              showDividers: true,
            ),
            error: (error, stackTrace) => Center(
              child: AppErrorView(
                message: error.toString(),
                onRetry: () => ref.invalidate(sessionsProvider),
              ),
            ),
            data: (sessions) {
              if (sessions.isEmpty) {
                return Center(child: AppEmptyView(message: L10n.tr('暂无登录设备')));
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: sessions.length,
                separatorBuilder: (context, index) {
                  final scheme = Theme.of(context).colorScheme;
                  return Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: 16,
                    endIndent: 16,
                    color: scheme.outline.withValues(alpha: 0.1),
                  );
                },
                itemBuilder: (context, index) {
                  final item = sessions[index];
                  return ContentWidth(
                    maxWidth: 820,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: _SessionRow(
                      session: item,
                      busy: _busy,
                      onRevoke: () => _revokeOther(item),
                      onExit: _exitCurrent,
                    ),
                  );
                },
              );
            },
          );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('登录设备'))),
      body: body,
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.busy,
    required this.onRevoke,
    required this.onExit,
  });

  final LoginSession session;
  final bool busy;
  final VoidCallback onRevoke;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reason = _revokedLabel(session.revokedReason);

    return Row(
      spacing: 8,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: <Widget>[
              Row(
                spacing: 6,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      _deviceTitle(session),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (session.current)
                    _SessionBadge(
                      label: context.tr('本机'),
                      background: scheme.primary.withValues(alpha: 0.14),
                      foreground: scheme.primary,
                    ),
                  if (!session.active)
                    _SessionBadge(
                      label: context.tr('已失效'),
                      background: scheme.error.withValues(alpha: 0.12),
                      foreground: scheme.error,
                    )
                  else if (!session.current)
                    _SessionBadge(
                      label: context.tr('活跃'),
                      background: scheme.surfaceContainerHighest,
                      foreground: scheme.onSurfaceVariant,
                    ),
                ],
              ),
              Text(
                'IP ${_ipOf(session)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                _metaLine(session),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              if (reason != null)
                Text(
                  reason,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.error.withValues(alpha: 0.85),
                  ),
                ),
            ],
          ),
        ),
        // 本机不给「下线」；本机在服务端已失效时才给「退出登录」。
        if (session.current && !session.active)
          TextButton(
            onPressed: busy ? null : onExit,
            child: Text(context.tr('退出登录'), style: theme.textTheme.labelMedium),
          )
        else if (!session.current && session.active)
          TextButton(
            onPressed: busy ? null : onRevoke,
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: Text(context.tr('下线'), style: theme.textTheme.labelMedium),
          ),
      ],
    );
  }
}

class _SessionBadge extends StatelessWidget {
  const _SessionBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground),
      ),
    );
  }
}

String _ipOf(LoginSession session) {
  final ip = session.ip?.trim() ?? '';
  return ip.isEmpty ? L10n.tr('未知') : ip;
}

String _clip(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

/// 设备标题：优先 deviceName，其次 UA 里的机型片段，最后「未知设备」。
String _deviceTitle(LoginSession session) {
  final name = session.deviceName?.trim() ?? '';
  if (name.isNotEmpty) return _clip(name, 40);

  final ua = session.userAgent?.trim() ?? '';
  if (ua.isEmpty) return L10n.tr('未知设备');

  // Mozilla/5.0 (Linux; Android 14; RMX6699 Build/...) … → RMX6699
  final open = ua.indexOf('(');
  final inner = open >= 0 ? ua.substring(open + 1).split(')').first : '';
  String? segment;
  for (final part in inner.split(';')) {
    final buildIndex = part.indexOf(' Build');
    final candidate = (buildIndex >= 0 ? part.substring(0, buildIndex) : part)
        .trim();
    if (candidate.isEmpty ||
        candidate.startsWith('Linux') ||
        candidate.startsWith('Android') ||
        candidate.startsWith('wv') ||
        candidate == 'K') {
      continue;
    }
    segment = candidate;
  }

  final fallback = ua.contains(' ') ? ua.split(' ').first : ua;
  final title = _clip(segment ?? fallback, 32);
  return title.isEmpty ? L10n.tr('未知设备') : title;
}

/// 第三行：最近使用 / 登录时间 / 到期（缺失用「—」占位，保持三段时间一致）。
String _metaLine(LoginSession session) {
  String value(DateTime? date) {
    final text = formatDateTime(date);
    return text.isEmpty ? '—' : text;
  }

  return L10n.tr('最近使用 {lastUsed} / 登录时间 {createdAt} / 到期 {expiresAt}', {
    'lastUsed': value(session.lastUsedAt),
    'createdAt': value(session.createdAt),
    'expiresAt': value(session.expiresAt),
  });
}

/// 吊销原因文案（服务端取值：logout / password_changed / refresh_reused / user_revoked）。
String? _revokedLabel(String? reason) {
  final value = reason?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return null;
  return switch (value) {
    'logout' => L10n.tr('已退出登录'),
    'password_changed' || 'password' => L10n.tr('修改密码后失效'),
    'refresh_reused' || 'reuse' => L10n.tr('登录凭证被重复使用，已强制下线'),
    'user_revoked' => L10n.tr('已被下线'),
    _ => L10n.tr('已失效（{reason}）', {'reason': reason}),
  };
}
