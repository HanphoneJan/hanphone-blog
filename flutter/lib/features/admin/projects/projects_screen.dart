import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/project.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'projects_controller.dart';

class AdminProjectsScreen extends ConsumerWidget {
  const AdminProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminProjectsProvider);
    final controller = ref.read(adminProjectsProvider.notifier);
    return AdminScaffold(
      title: context.tr('项目管理'),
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
              AdminEmpty(context.tr('还没有项目'))
            else
              for (final project in state.items) ...<Widget>[
                _ProjectRow(
                  project: project,
                  onEdit: () => _edit(context, controller, project),
                  onPublish: () => controller.togglePublished(project),
                  onRecommend: () => controller.toggleRecommend(project),
                  onDelete: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('删除项目'),
                      message: context.tr('确定删除「{title}」？', {
                        'title': project.title,
                      }),
                      confirmText: context.tr('删除'),
                      destructive: true,
                    );
                    if (ok) await controller.delete(project);
                  },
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
    AdminProjectsController controller,
    Project? project,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) =>
          _ProjectDialog(initial: project, controller: controller),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
    required this.project,
    required this.onEdit,
    required this.onPublish,
    required this.onRecommend,
    required this.onDelete,
  });

  final Project project;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onRecommend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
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
                        project.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    if (project.recommend) ...<Widget>[
                      const SizedBox(width: 6),
                      const AdminStarMark(),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  children: <Widget>[
                    AdminBadge(project.typeLabel, color: scheme.secondary),
                    AdminBadge(
                      project.published == true
                          ? context.tr('已发布')
                          : context.tr('草稿'),
                      color: project.published == true
                          ? scheme.primary
                          : scheme.outline,
                    ),
                  ],
                ),
              ],
            ),
          ),
          AdminRowMenu(<AdminMenuAction>[
            AdminMenuAction(
              project.published == true ? context.tr('取消发布') : context.tr('发布'),
              onTap: onPublish,
            ),
            AdminMenuAction(
              project.recommend ? context.tr('取消推荐') : context.tr('设为推荐'),
              onTap: onRecommend,
            ),
            AdminMenuAction(context.tr('编辑'), onTap: onEdit),
            AdminMenuAction(
              context.tr('删除'),
              onTap: onDelete,
              destructive: true,
            ),
          ]),
        ],
      ),
    );
  }
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({required this.initial, required this.controller});

  final Project? initial;
  final AdminProjectsController controller;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.initial?.title ?? '',
  );
  late final TextEditingController _content = TextEditingController(
    text: widget.initial?.content ?? '',
  );
  late final TextEditingController _url = TextEditingController(
    text: widget.initial?.url ?? '',
  );
  late final TextEditingController _techs = TextEditingController(
    text: widget.initial?.techs ?? '',
  );
  late String _picUrl = widget.initial?.picUrl ?? '';
  late int _type = widget.initial?.type ?? 1;
  late bool _published = widget.initial?.published != false;
  late bool _recommend = widget.initial?.recommend ?? false;
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _url.dispose();
    _techs.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final url = await widget.controller.uploadImage(file);
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = context.tr('封面上传失败'));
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
    if (_title.text.trim().isEmpty) {
      setState(() => _error = context.tr('标题不能为空'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final project = (widget.initial ?? const Project(id: 0)).copyWith(
        title: _title.text.trim(),
        content: _content.text,
        url: _url.text.trim(),
        techs: _techs.text.trim(),
        picUrl: _picUrl,
        type: _type,
        published: _published,
        recommend: _recommend,
      );
      await widget.controller.save(project);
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
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.initial == null
                    ? context.tr('新增项目')
                    : context.tr('编辑项目'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      AdminField(controller: _title, label: context.tr('标题')),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _content,
                        label: context.tr('简介'),
                        maxLines: 3,
                        minLines: 3,
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _url,
                        label: context.tr('链接'),
                        hint: 'https://',
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _techs,
                        label: context.tr('技术栈'),
                        hint: context.tr('逗号分隔，如：Vue3, Vite'),
                      ),
                      const SizedBox(height: 10),
                      ImageInputField(
                        value: _picUrl,
                        onChanged: (value) => setState(() => _picUrl = value),
                        label: context.tr('项目封面'),
                        uploading: _uploading,
                        onPick: _pick,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: <Widget>[
                          for (final entry in <int, String>{
                            1: context.tr('完整项目'),
                            2: context.tr('工具箱'),
                            3: context.tr('小游戏'),
                            4: context.tr('小练习'),
                          }.entries)
                            AdminChip(
                              entry.value,
                              selected: _type == entry.key,
                              onTap: () => setState(() => _type = entry.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AdminSwitchRow(
                        context.tr('发布'),
                        value: _published,
                        onChanged: (value) =>
                            setState(() => _published = value),
                      ),
                      AdminSwitchRow(
                        context.tr('推荐'),
                        value: _recommend,
                        onChanged: (value) =>
                            setState(() => _recommend = value),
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
