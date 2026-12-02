import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';

/// 管理中心权限闸门：未登录 / 非管理员不创建子页面的 provider，也不发请求。
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider);
    final user = session?.user;
    if (user == null) {
      return _DeniedView(
        title: context.tr('请先登录'),
        message: context.tr('登录管理员账号后才能进入管理中心。'),
        actionLabel: context.tr('去登录'),
        onAction: () => context.push('/login'),
      );
    }
    if (!user.isAdmin) {
      return _DeniedView(
        title: context.tr('仅管理员可用'),
        message: context.tr('当前账号没有管理中心权限。'),
        actionLabel: context.tr('返回'),
        onAction: () => context.pop(),
      );
    }
    return child;
  }
}

class _DeniedView extends StatelessWidget {
  const _DeniedView({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('管理中心'))),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.lock_outline,
                size: 40,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}
