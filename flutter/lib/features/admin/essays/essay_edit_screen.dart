import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/i18n/l10n.dart';
import '../../../core/utils/media_kind.dart';
import '../../../core/utils/url.dart';
import '../../../data/model/essay.dart';
import '../../../data/repo/admin_repository.dart';
import '../../../ui/components/remote_image.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';

class AdminEssayEditScreen extends ConsumerStatefulWidget {
  const AdminEssayEditScreen({super.key, this.id, this.initial});

  final int? id;
  final Essay? initial;

  @override
  ConsumerState<AdminEssayEditScreen> createState() =>
      _AdminEssayEditScreenState();
}

class _AdminEssayEditScreenState extends ConsumerState<AdminEssayEditScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _content = TextEditingController();
  final TextEditingController _attachmentUrl = TextEditingController();
  final Set<String> _unsavedUrls = <String>{};

  List<EssayFileUrl> _files = const <EssayFileUrl>[];
  bool _loading = false;
  bool _saving = false;
  bool _uploading = false;
  String? _uploadingLabel;
  String? _error;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _apply(widget.initial!);
    } else if (!_isNew) {
      _loading = true;
      Future<void>.microtask(_loadExisting);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _attachmentUrl.dispose();
    super.dispose();
  }

  void _apply(Essay essay) {
    _title.text = essay.title;
    _content.text = essay.content;
    _files = essay.files;
    _loading = false;
  }

  Future<void> _loadExisting() async {
    final repo = ref.read(adminRepositoryProvider);
    try {
      for (var page = 1; page <= 10; page++) {
        final result = await repo.essays(page: page, pageSize: 10);
        for (final item in result.content) {
          if (item.id == widget.id) {
            if (!mounted) return;
            setState(() => _apply(item));
            return;
          }
        }
        if (page >= result.totalPages) break;
      }
      if (mounted) setState(() => _error = context.tr('找不到这篇随笔，可能已被删除'));
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _namespace {
    var name = _title.text.trim();
    name = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '');
    name = name.replaceAll(RegExp(r'\.{2,}'), '');
    if (name.isEmpty) name = context.tr('未命名');
    if (name.length > 60) name = name.substring(0, 60);
    return 'blog/essay/$name';
  }

  Future<void> _pickFiles() async {
    if (_uploading) return;
    final files = await openFiles();
    if (files.isEmpty) return;
    final picked = files.take(20).toList(growable: false);
    setState(() {
      _uploading = true;
      _uploadingLabel = context.tr('处理 {count} 个文件…', {'count': picked.length});
      _error = null;
    });
    try {
      final repo = ref.read(adminRepositoryProvider);
      setState(() => _uploadingLabel = context.tr('上传中…'));
      final results = await repo.uploadBatch(picked, namespace: _namespace);
      if (!mounted) return;
      final added = <EssayFileUrl>[];
      for (final item in results) {
        if (!item.success || (item.url ?? '').isEmpty) continue;
        _unsavedUrls.add(item.url!);
        added.add(
          EssayFileUrl(
            url: item.url,
            urlType: mediaKindOf(
              item.originalName ?? item.url!,
              mimeType: item.mimetype,
            ),
            width: item.width,
            height: item.height,
            thumbPath: item.thumbPath,
          ),
        );
      }
      final failed = results.length - added.length;
      setState(() {
        _files = <EssayFileUrl>[..._files, ...added];
        if (failed > 0) {
          _error = context.tr('{count} 个文件上传失败', {'count': failed});
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadingLabel = null;
        });
      }
    }
  }

  Future<void> _addUrl() async {
    final raw = _attachmentUrl.text.trim();
    if (!isHttpUrl(raw)) {
      setState(() => _error = context.tr('请输入 http:// 或 https:// 开头的地址'));
      return;
    }
    final url = normalizeHttpUrl(raw);
    if (_files.any((file) => file.url == url)) {
      setState(() => _error = context.tr('该地址已添加'));
      return;
    }
    setState(() {
      _files = <EssayFileUrl>[
        ..._files,
        EssayFileUrl(url: url, urlType: mediaKindOf(url)),
      ];
      _attachmentUrl.clear();
      _error = null;
    });
  }

  Future<void> _remove(int index) async {
    final file = _files[index];
    setState(() {
      _files = <EssayFileUrl>[..._files]..removeAt(index);
    });
    final url = file.url;
    if (url != null && _unsavedUrls.remove(url)) {
      try {
        await ref.read(adminRepositoryProvider).deleteUploadedFile(url);
      } catch (_) {
        // 物理文件回收失败不影响表单。
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = context.tr('标题不能为空'));
      return;
    }
    if (_content.text.trim().isEmpty) {
      setState(() => _error = context.tr('内容不能为空'));
      return;
    }
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) {
      setState(() => _error = context.tr('登录态已失效，请重新登录'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(adminRepositoryProvider)
          .saveEssay(
            id: widget.id,
            title: _title.text.trim(),
            content: _content.text,
            userId: userId,
            files: _files,
          );
      _unsavedUrls.clear();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AdminScaffold(
      title: _isNew ? context.tr('新建随笔') : context.tr('编辑随笔'),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : _save,
          child: _saving ? Text(context.tr('保存中…')) : Text(context.tr('保存')),
        ),
      ],
      child: _loading
          ? const AdminLoading()
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminField(
                    controller: _title,
                    label: context.tr('标题'),
                    hint: context.tr('随笔标题'),
                  ),
                  const SizedBox(height: 10),
                  AdminField(
                    controller: _content,
                    label: context.tr('内容'),
                    hint: context.tr('写点什么…'),
                    maxLines: 10,
                    minLines: 8,
                  ),
                  AdminSectionTitle(
                    context.tr('附件'),
                    trailing: context.tr('{count} 个', {'count': _files.length}),
                  ),
                  if (_files.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (var index = 0; index < _files.length; index++)
                          _AttachmentThumb(
                            file: _files[index],
                            onRemove: () => _remove(index),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: _uploading ? null : _pickFiles,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(context.tr('添加图片/视频/文件')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AdminField(
                          controller: _attachmentUrl,
                          label: context.tr('附件 URL'),
                          hint: context.tr('https://…（外链图片 / 视频 / 文件）'),
                          keyboardType: TextInputType.url,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _addUrl,
                        child: Text(context.tr('添加 URL')),
                      ),
                    ],
                  ),
                  if (_uploadingLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _uploadingLabel!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      '图片会自动压缩后上传；视频保留原片（服务端异步转 HLS）。外链附件没有缩略图，列表会直接加载原图。',
                    ),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
    );
  }
}

class _AttachmentThumb extends StatelessWidget {
  const _AttachmentThumb({required this.file, required this.onRemove});

  final EssayFileUrl file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: file.isImage
                ? RemoteImage(
                    url: file.displayUrl,
                    width: 84,
                    height: 84,
                    borderRadius: 8,
                  )
                : Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.insert_drive_file_outlined),
                        Text(
                          file.isVideo ? context.tr('视频') : context.tr('文件'),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: InkWell(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.only(
                    topRight: Radius.circular(8),
                    bottomLeft: Radius.circular(8),
                  ),
                ),
                child: const Icon(Icons.close, size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
