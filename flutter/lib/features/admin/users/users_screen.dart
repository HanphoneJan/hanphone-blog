import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/user.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../../../ui/components/search_field.dart';
import '../../../ui/components/user_widgets.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'users_controller.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminUsersProvider);
    final controller = ref.read(adminUsersProvider.notifier);
    final keyword = state.keyword.trim().toLowerCase();
    final filtered = keyword.isEmpty
        ? state.items
        : state.items
              .where(
                (user) =>
                    (user.nickname ?? '').toLowerCase().contains(keyword) ||
                    (user.username ?? '').toLowerCase().contains(keyword) ||
                    (user.email ?? '').toLowerCase().contains(keyword),
              )
              .toList(growable: false);

    return AdminScaffold(
      title: context.tr('用户管理'),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SearchField(
              controller: _search,
              onChanged: controller.search,
              placeholder: context.tr('搜索昵称 / 登录名 / 邮箱'),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              context.tr('共 {count} 位用户', {'count': filtered.length}),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: controller.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                children: <Widget>[
                  if (state.loading && state.items.isEmpty)
                    const AdminLoading()
                  else if (state.error != null && state.items.isEmpty)
                    AdminEmpty(state.error!)
                  else if (filtered.isEmpty)
                    AdminEmpty(context.tr('没有匹配的用户'))
                  else
                    for (final user in filtered) ...<Widget>[
                      _UserRow(
                        user: user,
                        isSelf: user.id == controller.selfId,
                        protected: controller.isProtected(user),
                        onEdit: () => _edit(context, controller, user),
                        onToggleAdmin: () =>
                            controller.setAdmin(user, user.type != '1'),
                        onReset: () => _reset(context, controller, user),
                        onDelete: () async {
                          final ok = await confirmAdmin(
                            context,
                            title: context.tr('删除用户'),
                            message: context.tr('确定删除「{name}」？此操作不可撤销。', {
                              'name': user.nickname ?? user.username ?? '',
                            }),
                            confirmText: context.tr('删除'),
                            destructive: true,
                          );
                          if (ok) await controller.delete(user);
                        },
                      ),
                      const AdminDivider(),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    AdminUsersController controller,
    User user,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _UserEditDialog(user: user, controller: controller),
    );
  }

  Future<void> _reset(
    BuildContext context,
    AdminUsersController controller,
    User user,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) =>
          _ResetPasswordDialog(user: user, controller: controller),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.isSelf,
    required this.protected,
    required this.onEdit,
    required this.onToggleAdmin,
    required this.onReset,
    required this.onDelete,
  });

  final User user;
  final bool isSelf;
  final bool protected;
  final VoidCallback onEdit;
  final VoidCallback onToggleAdmin;
  final VoidCallback onReset;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Avatar(
            url: user.avatar,
            name: user.nickname ?? user.username ?? context.tr('匿'),
            size: 34,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        user.nickname ?? context.tr('（未设置昵称）'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    if (user.type == '1') ...<Widget>[
                      const SizedBox(width: 6),
                      AdminBadge(context.tr('管理员')),
                    ],
                    if (isSelf) ...<Widget>[
                      const SizedBox(width: 6),
                      AdminBadge(context.tr('我'), color: scheme.secondary),
                    ],
                  ],
                ),
                Text(
                  <String>[
                    if ((user.username ?? '').isNotEmpty) '@${user.username}',
                    if ((user.email ?? '').isNotEmpty) user.email!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          AdminRowMenu(<AdminMenuAction>[
            AdminMenuAction(context.tr('编辑资料'), onTap: onEdit),
            AdminMenuAction(
              user.type == '1' ? context.tr('取消管理员') : context.tr('设为管理员'),
              onTap: onToggleAdmin,
              enabled: !protected,
            ),
            AdminMenuAction(context.tr('重置密码'), onTap: onReset),
            AdminMenuAction(
              context.tr('删除'),
              onTap: onDelete,
              enabled: !protected,
              destructive: true,
            ),
          ]),
        ],
      ),
    );
  }
}

class _UserEditDialog extends StatefulWidget {
  const _UserEditDialog({required this.user, required this.controller});

  final User user;
  final AdminUsersController controller;

  @override
  State<_UserEditDialog> createState() => _UserEditDialogState();
}

class _UserEditDialogState extends State<_UserEditDialog> {
  late final TextEditingController _nickname = TextEditingController(
    text: widget.user.nickname ?? '',
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.user.email ?? '',
  );
  late String _avatar = widget.user.avatar ?? '';
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nickname.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      await widget.controller.uploadAvatar(file, (url) {
        if (mounted) setState(() => _avatar = url);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_nickname.text.trim().isEmpty) {
      setState(() => _error = context.tr('昵称不能为空'));
      return;
    }
    if (_email.text.trim() != (widget.user.email ?? '').trim()) {
      final ok = await confirmAdmin(
        context,
        title: context.tr('确认修改邮箱'),
        message: context.tr('改完后该用户下次登录需使用新邮箱：{email}', {
          'email': _email.text.trim(),
        }),
        confirmText: context.tr('确认修改'),
      );
      if (!ok) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveProfile(
        widget.user,
        nickname: _nickname.text,
        email: _email.text,
        avatar: _avatar,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(context.tr('编辑用户')),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      Text(
                        context.tr('用户名 {username}（不可修改）', {
                          'username': widget.user.username ?? '—',
                        }),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ImageInputField(
                        value: _avatar,
                        onChanged: (value) => setState(() => _avatar = value),
                        label: context.tr('头像'),
                        uploading: _uploading,
                        round: true,
                        onPick: _pick,
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _nickname,
                        label: context.tr('昵称'),
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _email,
                        label: context.tr('邮箱'),
                        keyboardType: TextInputType.emailAddress,
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(context.tr('取消')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving ? context.tr('保存中…') : context.tr('保存'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.user, required this.controller});

  final User user;
  final AdminUsersController controller;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.length < 6) {
      setState(() => _error = context.tr('密码至少 6 位'));
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = context.tr('两次输入的密码不一致'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.resetPassword(widget.user, _password.text);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('重置密码')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            context.tr('为「{name}」设置新密码，重置后该用户所有设备需重新登录。', {
              'name': widget.user.nickname ?? widget.user.username ?? '',
            }),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          AdminField(
            controller: _password,
            label: context.tr('新密码'),
            obscure: true,
          ),
          const SizedBox(height: 10),
          AdminField(
            controller: _confirm,
            label: context.tr('确认新密码'),
            obscure: true,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(context.tr('取消')),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? context.tr('重置中…') : context.tr('重置')),
        ),
      ],
    );
  }
}
