import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/admin_stats.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'taxonomy_controllers.dart';

class AdminTagsScreen extends ConsumerWidget {
  const AdminTagsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminTagsProvider);
    final controller = ref.read(adminTagsProvider.notifier);
    return AdminScaffold(
      title: context.tr('标签管理'),
      actions: <Widget>[
        TextButton(
          onPressed: () => _edit(context, controller, null),
          child: Text(context.tr('新增')),
        ),
      ],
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
            else if (state.items.isEmpty)
              AdminEmpty(context.tr('还没有标签'))
            else
              for (final tag in state.items) ...<Widget>[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tag.name),
                  subtitle: Text(
                    context.tr('{count} 篇文章', {'count': tag.blogsNumber}),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: context.tr('编辑'),
                        onPressed: () => _edit(context, controller, tag),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: context.tr('删除'),
                        onPressed: () async {
                          final ok = await confirmAdmin(
                            context,
                            title: context.tr('删除标签'),
                            message: context.tr(
                              '确定删除「{name}」？仍有关联文章时后端会拒绝删除。',
                              {'name': tag.name},
                            ),
                            confirmText: context.tr('删除'),
                            destructive: true,
                          );
                          if (!ok) return;
                          if (!context.mounted) return;
                          await runAdminAction(
                            context,
                            () => controller.delete(tag),
                          );
                        },
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
                const AdminDivider(),
              ],
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    AdminTagsController controller,
    TagBlogCount? tag,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _TagDialog(tag: tag, controller: controller),
    );
  }
}

class _TagDialog extends StatefulWidget {
  const _TagDialog({required this.tag, required this.controller});

  final TagBlogCount? tag;
  final AdminTagsController controller;

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.tag?.name ?? '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('标签名不能为空'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.save(widget.tag?.id, _name.text);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.tag == null ? context.tr('新增标签') : context.tr('重命名标签'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AdminField(
            controller: _name,
            label: context.tr('标签名'),
            hint: context.tr('例如：Kotlin'),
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
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(context.tr('取消')),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? context.tr('保存中…') : context.tr('保存')),
        ),
      ],
    );
  }
}
