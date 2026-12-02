import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../data/model/user.dart';
import '../../data/repo/account_repository.dart';
import 'profile_edit_dialog.dart';

final currentUserProvider = FutureProvider.autoDispose.family<User, int>(
  (ref, id) => ref.watch(accountRepositoryProvider).currentUser(id),
);

/// 编辑资料整页（桌面使用；手机走 `showProfileEditDialog`）。
///
/// 表单本身与弹窗共用 [ProfileEditForm]，样式保持一致。
class ProfileEditScreen extends ConsumerWidget {
  const ProfileEditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider)?.user;
    final userId = user?.id;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('编辑资料'))),
      body: user == null || userId == null
          ? _loginPrompt(context)
          : ref
                .watch(currentUserProvider(userId))
                .when(
                  loading: () => const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(currentUserProvider(userId)),
                      child: Text(
                        context.tr('加载失败，点击重试：{error}', {'error': error}),
                      ),
                    ),
                  ),
                  data: (profile) => SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: ProfileEditForm(
                          profile: profile,
                          onSaved: (updated) {
                            if (!context.mounted) return;
                            final messenger = ScaffoldMessenger.of(context);
                            _close(context);
                            messenger.showSnackBar(
                              SnackBar(content: Text(L10n.tr('资料已更新'))),
                            );
                          },
                          onCancel: () => _close(context),
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }

  /// 正常从「我的」进入时直接返回；直接打开 `/me/edit` 时退回「我的」。
  void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/me');
    }
  }

  Widget _loginPrompt(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(context.tr('请先登录')),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => context.push('/login'),
            child: Text(context.tr('去登录')),
          ),
        ],
      ),
    );
  }
}
