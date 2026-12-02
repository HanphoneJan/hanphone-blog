import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/image_url.dart';
import '../../../data/model/blog.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'taxonomy_controllers.dart';

class AdminTypesScreen extends ConsumerWidget {
  const AdminTypesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminTypesProvider);
    final controller = ref.read(adminTypesProvider.notifier);
    return AdminScaffold(
      title: context.tr('分类管理'),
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
              AdminEmpty(context.tr('还没有分类'))
            else
              for (final type in state.items) ...<Widget>[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: type.picUrl == null || type.picUrl!.isEmpty
                      ? null
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            resolveImageUrl(type.picUrl) ?? '',
                            width: 44,
                            height: 30,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const SizedBox(width: 44, height: 30),
                          ),
                        ),
                  title: Text(type.name),
                  subtitle: Text(
                    (type.picUrl ?? '').isEmpty
                        ? context.tr('无分类图')
                        : context.tr('有分类图'),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: context.tr('编辑'),
                        onPressed: () => _edit(context, controller, type),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: context.tr('删除'),
                        onPressed: () async {
                          final ok = await confirmAdmin(
                            context,
                            title: context.tr('删除分类'),
                            message: context.tr('确定删除「{name}」？分类图会一并从服务器删除。', {
                              'name': type.name,
                            }),
                            confirmText: context.tr('删除'),
                            destructive: true,
                          );
                          if (!ok) return;
                          if (!context.mounted) return;
                          await runAdminAction(
                            context,
                            () => controller.delete(type),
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
    AdminTypesController controller,
    BlogType? type,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _TypeDialog(type: type, controller: controller),
    );
  }
}

class _TypeDialog extends StatefulWidget {
  const _TypeDialog({required this.type, required this.controller});

  final BlogType? type;
  final AdminTypesController controller;

  @override
  State<_TypeDialog> createState() => _TypeDialogState();
}

class _TypeDialogState extends State<_TypeDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.type?.name ?? '',
  );
  late String _picUrl = widget.type?.picUrl ?? '';
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final url = await widget.controller.uploadImage(file);
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        setState(() => _error = context.tr('分类图上传失败'));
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
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('分类名不能为空'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.save(widget.type?.id, _name.text, _picUrl);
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
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.type == null ? context.tr('新增分类') : context.tr('编辑分类'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                AdminField(controller: _name, label: context.tr('分类名')),
                const SizedBox(height: 10),
                ImageInputField(
                  value: _picUrl,
                  onChanged: (value) => setState(() => _picUrl = value),
                  label: context.tr('分类图'),
                  uploading: _uploading,
                  onPick: _pick,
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
                const SizedBox(height: 12),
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
      ),
    );
  }
}
