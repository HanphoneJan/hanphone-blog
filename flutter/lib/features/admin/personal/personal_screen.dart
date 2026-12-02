import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/mcp_key.dart';
import '../../../data/model/person_info.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../../../ui/components/user_widgets.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'personal_controller.dart';

class AdminPersonalScreen extends ConsumerWidget {
  const AdminPersonalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminPersonalProvider);
    final controller = ref.read(adminPersonalProvider.notifier);
    ref.listen<String?>(
      adminPersonalProvider.select((value) => value.message),
      (previous, next) {
        if (next == null || next.isEmpty) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next)));
        controller.consumeMessage();
      },
    );
    ref.listen<bool>(adminPersonalProvider.select((value) => value.loggedOut), (
      previous,
      next,
    ) {
      if (next == true) {
        controller.consumeLoggedOut();
        context.go('/login');
      }
    });
    ref.listen<McpKeyCreated?>(
      adminPersonalProvider.select((value) => value.revealed),
      (previous, next) {
        if (next == null) return;
        _showRevealed(context, controller, next);
      },
    );

    final canAdd =
        state.tab == PersonalTab.keys ||
        (state.tab.category != null && state.tab.category!.isNotEmpty);
    return AdminScaffold(
      title: context.tr('个人中心'),
      actions: <Widget>[
        if (canAdd)
          TextButton(
            onPressed: state.busy
                ? null
                : () => state.tab == PersonalTab.keys
                      ? _createKey(context, controller)
                      : _editItem(context, controller, state, null),
            child: Text(context.tr('新增')),
          ),
      ],
      child: state.loading
          ? const AdminLoading()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: <Widget>[
                      for (final tab in PersonalTab.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(context.tr(tab.label)),
                            selected: state.tab == tab,
                            onSelected: (_) => controller.chooseTab(tab),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (state.tab) {
                    PersonalTab.info => _InfoTab(
                      state: state,
                      controller: controller,
                    ),
                    PersonalTab.keys => _KeysTab(
                      state: state,
                      controller: controller,
                    ),
                    _ => _ItemsTab(state: state, controller: controller),
                  },
                ),
              ],
            ),
    );
  }

  Future<void> _editItem(
    BuildContext context,
    AdminPersonalController controller,
    AdminPersonalState state,
    PersonInfo? item,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _PersonItemDialog(
        initial: item ?? PersonInfo(category: state.tab.category ?? ''),
        tab: state.tab,
        controller: controller,
        uploadImage: controller.uploadPersonImage,
        uploading: state.uploadingPic,
      ),
    );
  }

  Future<void> _createKey(
    BuildContext context,
    AdminPersonalController controller,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _CreateKeyDialog(controller: controller),
    );
  }

  Future<void> _showRevealed(
    BuildContext context,
    AdminPersonalController controller,
    McpKeyCreated created,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(context.tr('密钥已生成')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              context.tr('完整密钥只显示这一次，请立即复制保存。关闭后列表里只能看到前缀。'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 10),
            SelectableText(
              created.key ?? '',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: created.key ?? ''));
              if (context.mounted) {
                (ScaffoldMessenger.of(context)..hideCurrentSnackBar())
                    .showSnackBar(SnackBar(content: Text(context.tr('已复制'))));
                Navigator.of(context).pop();
              }
            },
            child: Text(context.tr('复制并关闭')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('取消')),
          ),
        ],
      ),
    );
    controller.consumeRevealed();
  }
}

class _InfoTab extends StatelessWidget {
  const _InfoTab({required this.state, required this.controller});

  final AdminPersonalState state;
  final AdminPersonalController controller;

  @override
  Widget build(BuildContext context) {
    final user = state.user;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24, top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Avatar(
              url: state.avatar.isEmpty ? null : state.avatar,
              name: state.nickname.isEmpty ? context.tr('寒') : state.nickname,
              size: 76,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            state.uploading
                ? context.tr('头像上传中…')
                : context.tr('点击下方图片字段可更换头像'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: state.nickname,
            onChanged: controller.onNickname,
            decoration: InputDecoration(
              labelText: context.tr('昵称'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: state.email,
            onChanged: controller.onEmail,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: context.tr('邮箱'),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('用户名 {username} · 用户类型 {type}', {
              'username': user?.username ?? '—',
              'type': context.tr(user?.type == '1' ? '管理员' : '普通用户'),
            }),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline),
          ),
          const SizedBox(height: 10),
          ImageInputField(
            value: state.avatar,
            onChanged: controller.onAvatar,
            label: context.tr('头像 URL'),
            uploading: state.uploading,
            round: true,
            onPick: () async {
              final file = await pickImageFile();
              if (file != null) await controller.uploadAvatar(file);
            },
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: state.busy ? null : controller.saveProfile,
            child: Text(state.busy ? context.tr('保存中…') : context.tr('保存修改')),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: state.busy
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (context) => _ChangePasswordDialog(
                      controller: controller,
                      busy: state.busy,
                    ),
                  ),
            child: Text(context.tr('修改密码')),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('修改密码后所有设备（含当前设备）都需要重新登录。'),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline),
          ),
        ],
      ),
    );
  }
}

class _ItemsTab extends StatelessWidget {
  const _ItemsTab({required this.state, required this.controller});

  final AdminPersonalState state;
  final AdminPersonalController controller;

  @override
  Widget build(BuildContext context) {
    final items = state.itemsFor(state.tab);
    if (items.isEmpty) {
      return Center(
        child: Text(
          context.tr('还没有{tab}条目，点右上角「新增」', {
            'tab': context.tr(state.tab.label),
          }),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (context, index) => const AdminDivider(),
      itemBuilder: (context, index) {
        final item = items[index];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    if ((item.description ?? '').isNotEmpty)
                      Text(
                        item.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if ((item.url ?? '').isNotEmpty)
                      Text(
                        item.url!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                  ],
                ),
              ),
              AdminRowMenu(<AdminMenuAction>[
                AdminMenuAction(
                  context.tr('编辑'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (context) => _PersonItemDialog(
                      initial: item,
                      tab: state.tab,
                      controller: controller,
                      uploadImage: controller.uploadPersonImage,
                      uploading: state.uploadingPic,
                    ),
                  ),
                ),
                AdminMenuAction(
                  context.tr('删除'),
                  destructive: true,
                  onTap: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('删除条目'),
                      message: context.tr('确定删除「{name}」？此操作不可撤销。', {
                        'name': item.name ?? '',
                      }),
                      confirmText: context.tr('删除'),
                      destructive: true,
                    );
                    if (ok) await controller.deleteItem(item);
                  },
                ),
              ]),
            ],
          ),
        );
      },
    );
  }
}

class _KeysTab extends StatelessWidget {
  const _KeysTab({required this.state, required this.controller});

  final AdminPersonalState state;
  final AdminPersonalController controller;

  @override
  Widget build(BuildContext context) {
    if (state.keys.isEmpty) {
      return Center(
        child: Text(
          context.tr('还没有 MCP 密钥，点右上角「新增」创建一把'),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }
    return ListView.separated(
      itemCount: state.keys.length,
      separatorBuilder: (context, index) => const AdminDivider(),
      itemBuilder: (context, index) {
        final key = state.keys[index];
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
                            key.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        const SizedBox(width: 6),
                        AdminBadge(
                          key.active ? context.tr('启用中') : context.tr('已停用'),
                          color: key.active
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outline,
                        ),
                      ],
                    ),
                    Text(
                      '${key.prefix}••••••••',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      key.lastUsedAt == null
                          ? context.tr('尚未使用')
                          : context.tr('最近使用 {time}', {
                              'time': formatDateTime(key.lastUsedAt),
                            }),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              AdminRowMenu(<AdminMenuAction>[
                AdminMenuAction(
                  context.tr('轮转密钥'),
                  onTap: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('轮转密钥'),
                      message: context.tr('轮转后旧密钥立即失效，使用它的 Agent 需要换成新密钥。继续？'),
                      confirmText: context.tr('轮转'),
                    );
                    if (ok) await controller.regenerateKey(key);
                  },
                ),
                AdminMenuAction(
                  key.active ? context.tr('停用') : context.tr('启用'),
                  onTap: () => controller.toggleKey(key),
                ),
                AdminMenuAction(
                  context.tr('删除'),
                  destructive: true,
                  onTap: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('删除密钥'),
                      message: context.tr('确定删除「{name}」？使用它的 Agent 将立即无法访问。', {
                        'name': key.name,
                      }),
                      confirmText: context.tr('删除'),
                      destructive: true,
                    );
                    if (ok) await controller.deleteKey(key);
                  },
                ),
              ]),
            ],
          ),
        );
      },
    );
  }
}

class _PersonItemDialog extends StatefulWidget {
  const _PersonItemDialog({
    required this.initial,
    required this.tab,
    required this.controller,
    required this.uploadImage,
    required this.uploading,
  });

  final PersonInfo initial;
  final PersonalTab tab;
  final AdminPersonalController controller;
  final Future<String?> Function(XFile) uploadImage;
  final bool uploading;

  @override
  State<_PersonItemDialog> createState() => _PersonItemDialogState();
}

class _PersonItemDialogState extends State<_PersonItemDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.initial.description ?? '',
  );
  late final TextEditingController _url = TextEditingController(
    text: widget.initial.url ?? '',
  );
  late final TextEditingController _icon = TextEditingController(
    text: widget.initial.iconSrc ?? '',
  );
  late final TextEditingController _rank = TextEditingController(
    text: '${widget.initial.rank ?? 0}',
  );
  late String _picUrl = widget.initial.picUrl ?? '';
  bool _busy = false;
  bool _uploading = false;
  String? _error;

  bool get _showPic =>
      widget.tab == PersonalTab.work || widget.tab == PersonalTab.hobby;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _url.dispose();
    _icon.dispose();
    _rank.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final url = await widget.uploadImage(file);
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = context.tr('配图上传失败'));
      } else {
        setState(() => _picUrl = url);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('名称不能为空'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = widget.initial.copyWith(
        category: widget.tab.category ?? '',
        name: _name.text.trim(),
        description: _description.text.trim(),
        url: _url.text.trim(),
        iconSrc: _icon.text.trim(),
        picUrl: _picUrl,
        rank: int.tryParse(_rank.text.trim()) ?? 0,
      );
      final ok = await widget.controller.saveItem(item);
      if (ok && mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.initial.id == null
                    ? context.tr('新增{tab}', {
                        'tab': context.tr(widget.tab.label),
                      })
                    : context.tr('编辑{tab}', {
                        'tab': context.tr(widget.tab.label),
                      }),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      AdminField(controller: _name, label: context.tr('名称')),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _description,
                        label: context.tr('描述'),
                        maxLines: 3,
                        minLines: 3,
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _url,
                        label: context.tr('链接'),
                        hint: context.tr('https://，可留空'),
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _icon,
                        label: context.tr('图标类型'),
                        hint: context.tr('如 music / video / sport / code，可留空'),
                      ),
                      if (_showPic) ...<Widget>[
                        const SizedBox(height: 10),
                        ImageInputField(
                          value: _picUrl,
                          onChanged: (value) => setState(() => _picUrl = value),
                          label: context.tr('配图'),
                          uploading: _uploading,
                          onPick: _pick,
                        ),
                      ],
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _rank,
                        label: context.tr('排序（越小越靠前）'),
                        keyboardType: TextInputType.number,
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
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: Text(context.tr('取消')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? context.tr('保存中…') : context.tr('保存')),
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

class _CreateKeyDialog extends StatefulWidget {
  const _CreateKeyDialog({required this.controller});

  final AdminPersonalController controller;

  @override
  State<_CreateKeyDialog> createState() => _CreateKeyDialogState();
}

class _CreateKeyDialogState extends State<_CreateKeyDialog> {
  final TextEditingController _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('请填写密钥名称'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.createKey(_name.text.trim());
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
      title: Text(context.tr('新建 MCP 密钥')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AdminField(
            controller: _name,
            label: context.tr('名称'),
            hint: context.tr('如：Claude Desktop / 我的脚本'),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('创建后会立即显示一次完整密钥，请复制保存；列表里只保留前缀。'),
            style: Theme.of(context).textTheme.labelSmall,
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
          onPressed: _busy ? null : _create,
          child: Text(_busy ? context.tr('创建中…') : context.tr('创建')),
        ),
      ],
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.controller, required this.busy});

  final AdminPersonalController controller;
  final bool busy;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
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
      await widget.controller.changePassword(_password.text);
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
      title: Text(context.tr('修改密码')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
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
          const SizedBox(height: 6),
          Text(
            context.tr('修改后所有设备（含当前设备）都会退出登录。'),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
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
          child: Text(_busy ? context.tr('修改中…') : context.tr('修改')),
        ),
      ],
    );
  }
}
