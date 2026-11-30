import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/utils/format.dart';
import '../../data/model/login_session.dart';
import '../../data/repo/account_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';

final FutureProvider<List<LoginSession>> sessionsProvider =
    FutureProvider.autoDispose<List<LoginSession>>((ref) {
  final session = ref.watch(authControllerProvider);
  if (session?.user == null) {
    return Future<List<LoginSession>>.value(const <LoginSession>[]);
  }
  return ref.watch(accountRepositoryProvider).sessions();
});

class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    LoginSession session,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(session.current ? '退出本机' : '下线设备'),
        content: Text(
          session.current
              ? '这会让当前设备立即退出登录。'
              : '确定让「${session.title}」下线吗？',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(accountRepositoryProvider).revokeSession(session.sid);
      if (session.current) {
        await ref.read(authControllerProvider.notifier).signOut();
        if (context.mounted) context.go('/');
        return;
      }
      ref.invalidate(sessionsProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider);
    if (session?.user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('登录设备')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.push('/login'),
            child: const Text('去登录'),
          ),
        ),
      );
    }
    final async = ref.watch(sessionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('登录设备')),
      body: async.when(
        loading: () => const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(sessionsProvider),
        ),
        data: (sessions) {
          if (sessions.isEmpty) {
            return const AppEmptyView(message: '没有登录记录');
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: sessions.length,
            separatorBuilder: (context, index) =>
                const Divider(height: 1, indent: 16, endIndent: 16),
            itemBuilder: (context, index) {
              final item = sessions[index];
              return ContentWidth(
                maxWidth: 820,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: _SessionTile(
                  session: item,
                  onRevoke: () => _revoke(context, ref, item),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.onRevoke});

  final LoginSession session;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusLabel = session.revoked
        ? '已失效'
        : (session.active ? '活跃' : '已过期');
    final statusColor = session.active
        ? const Color(0xFF2E9E5B)
        : scheme.onSurfaceVariant;
    return Row(
      children: <Widget>[
        Icon(
          session.current
              ? Icons.phone_iphone_rounded
              : Icons.devices_other_rounded,
          size: 26,
          color: scheme.onSurfaceVariant,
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
                      session.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (session.current) ...<Widget>[
                    const SizedBox(width: 6),
                    const TypeBadge(label: '本机'),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${session.ip ?? '未知 IP'} · 最近使用 ${formatDateTime(session.lastUsedAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                session.revoked && session.revokedReason != null
                    ? '$statusLabel（${session.revokedReason}）'
                    : statusLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                ),
              ),
            ],
          ),
        ),
        if (session.active)
          TextButton(
            onPressed: onRevoke,
            child: Text(session.current ? '退出' : '下线'),
          ),
      ],
    );
  }
}
