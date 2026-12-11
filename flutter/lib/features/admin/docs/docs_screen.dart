import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/i18n/l10n.dart';
import '../../../data/model/doc.dart';
import '../../../data/repo/admin_repository.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'docs_controller.dart';

class AdminDocsScreen extends ConsumerWidget {
  const AdminDocsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminDocsProvider);
    final controller = ref.read(adminDocsProvider.notifier);
    return AdminScaffold(
      title: context.tr('文库管理'),
      actions: <Widget>[
        TextButton(
          onPressed: () => _edit(context, ref, controller, null),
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
              AdminEmpty(context.tr('还没有文库文件'))
            else
              for (final doc in state.items) ...<Widget>[
                _DocRow(
                  doc: doc,
                  onEdit: () => _edit(context, ref, controller, doc),
                  onPublish: () => controller.togglePublished(doc),
                  onRecommend: () => controller.toggleRecommend(doc),
                  onDelete: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: context.tr('删除文件记录'),
                      message: context.tr(
                        '「{title}」的记录会被删除（物理文件需到文件管理清理），确定继续？',
                        {'title': doc.title},
                      ),
                      confirmText: context.tr('删除'),
                      destructive: true,
                    );
                    if (ok) await controller.delete(doc);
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
    WidgetRef ref,
    AdminDocsController controller,
    Doc? doc,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _DocDialog(
        initial: doc,
        controller: controller,
        repository: ref.read(adminRepositoryProvider),
      ),
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.doc,
    required this.onEdit,
    required this.onPublish,
    required this.onRecommend,
    required this.onDelete,
  });

  final Doc doc;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onRecommend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
                        doc.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    if (doc.recommend) ...<Widget>[
                      const SizedBox(width: 6),
                      const AdminStarMark(),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    AdminBadge(
                      doc.fileType.isEmpty ? 'FILE' : doc.fileType,
                      color: scheme.secondary,
                    ),
                    AdminBadge(
                      doc.published == true
                          ? context.tr('已发布')
                          : context.tr('草稿'),
                      color: doc.published == true
                          ? scheme.primary
                          : scheme.outline,
                    ),
                    Text(
                      '${doc.docNamespace} · ${context.tr('{count} 次', {'count': doc.viewCount})}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AdminRowMenu(<AdminMenuAction>[
            AdminMenuAction(
              doc.published == true ? context.tr('取消发布') : context.tr('发布'),
              onTap: onPublish,
            ),
            AdminMenuAction(context.tr('编辑'), onTap: onEdit),
            AdminMenuAction(context.tr('推荐'), onTap: onRecommend),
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

class _DocDialog extends StatefulWidget {
  const _DocDialog({
    required this.initial,
    required this.controller,
    required this.repository,
  });

  final Doc? initial;
  final AdminDocsController controller;
  final AdminRepository repository;

  @override
  State<_DocDialog> createState() => _DocDialogState();
}

class _DocDialogState extends State<_DocDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.initial?.title ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late final TextEditingController _namespace = TextEditingController(
    text: (widget.initial?.docNamespace ?? '').isEmpty
        ? 'blog/docs'
        : widget.initial!.docNamespace,
  );
  late String _filename = widget.initial?.filename ?? '';
  late String _fileType = widget.initial?.fileType ?? '';
  late bool _published = widget.initial?.published != false;
  late bool _recommend = widget.initial?.recommend ?? false;
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _namespace.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final file = await openFile();
    if (file == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.uploadFile(
        file,
        namespace: _namespace.text.trim().isEmpty
            ? 'blog/docs'
            : _namespace.text.trim(),
      );
      if (!mounted) return;
      if (!result.ok) {
        setState(
          () => _error = result.message.isEmpty
              ? context.tr('上传失败')
              : result.message,
        );
        return;
      }
      final url = result.url ?? '';
      final name = (result.filename ?? url.split('/').last).trim();
      final decoded = Uri.decodeComponent(name);
      final dot = decoded.lastIndexOf('.');
      final ext = dot >= 0 ? decoded.substring(dot + 1).toUpperCase() : '';
      setState(() {
        _filename = decoded;
        _fileType = ext;
        if (_title.text.trim().isEmpty) {
          _title.text = dot > 0 ? decoded.substring(0, dot) : decoded;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_filename.trim().isEmpty) {
      setState(() => _error = context.tr('请先上传文件'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final docId = (widget.initial?.docId ?? '').isNotEmpty
          ? widget.initial!.docId
          : 'doc-${DateTime.now().millisecondsSinceEpoch}-${const Uuid().v4().substring(0, 6)}';
      final doc = Doc(
        id: widget.initial?.id ?? 0,
        docId: docId,
        title: _title.text.trim().isEmpty ? _filename : _title.text.trim(),
        description: _description.text.trim(),
        filename: _filename,
        fileType: _fileType.isEmpty
            ? (_filename.contains('.')
                  ? _filename
                        .substring(_filename.lastIndexOf('.') + 1)
                        .toUpperCase()
                  : '')
            : _fileType,
        docNamespace: _namespace.text.trim().isEmpty
            ? 'blog/docs'
            : _namespace.text.trim(),
        recommend: _recommend,
        published: _published,
      );
      await widget.controller.save(doc);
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
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.initial == null
                    ? context.tr('新增文库文件')
                    : context.tr('编辑文库文件'),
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
                        controller: _description,
                        label: context.tr('简介'),
                        maxLines: 2,
                        minLines: 2,
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _namespace,
                        label: context.tr('命名空间'),
                        hint: 'blog/docs',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: _uploading ? null : _pickFile,
                            icon: const Icon(Icons.upload_file_outlined),
                            label: Text(
                              _uploading
                                  ? context.tr('上传中…')
                                  : context.tr('选择并上传文件'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _filename.isEmpty
                              ? context.tr('尚未选择文件')
                              : '$_filename（${_fileType.isEmpty ? '?' : _fileType}）',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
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
                    onPressed: _saving || _uploading ? null : _save,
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
