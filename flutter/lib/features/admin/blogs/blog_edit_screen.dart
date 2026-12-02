import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/i18n/l10n.dart';
import '../../../data/model/blog.dart';
import '../../../data/model/user.dart';
import '../../../data/repo/admin_repository.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../../../ui/components/markdown_view.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';

class AdminBlogEditScreen extends ConsumerStatefulWidget {
  const AdminBlogEditScreen({super.key, this.id, this.initial});

  final int? id;
  final Blog? initial;

  @override
  ConsumerState<AdminBlogEditScreen> createState() =>
      _AdminBlogEditScreenState();
}

class _AdminBlogEditScreenState extends ConsumerState<AdminBlogEditScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _content = TextEditingController();

  List<BlogType> _types = const <BlogType>[];
  List<Tag> _tags = const <Tag>[];
  int? _typeId;
  final Set<int> _selectedTagIds = <int>{};
  String _cover = '';
  String _flag = '原创';
  bool _commentabled = true;
  bool _published = true;
  bool _recommend = false;
  bool _shareStatement = false;

  bool _loading = true;
  bool _saving = false;
  bool _uploadingCover = false;
  bool _uploadingContentImage = false;
  bool _preview = false;
  String? _error;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        repo.fullTypes().catchError((Object _) => const <BlogType>[]),
        repo.fullTags().catchError((Object _) => const <Tag>[]),
      ]);
      _types = results[0] as List<BlogType>;
      _tags = results[1] as List<Tag>;
      if (widget.initial != null) {
        _apply(widget.initial!);
      } else if (!_isNew) {
        await _loadBlog(repo);
      }
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadBlog(AdminRepository repo) async {
    for (var page = 1; page <= 10; page++) {
      final result = await repo.blogs(page: page, pageSize: 10);
      for (final item in result.content) {
        if (item.id == widget.id) {
          _apply(item);
          return;
        }
      }
      if (page >= result.totalPages) break;
    }
    _error = L10n.tr('找不到这篇博客');
  }

  void _apply(Blog blog) {
    _title.text = blog.title;
    _description.text = blog.description ?? '';
    _content.text = blog.content;
    _cover = blog.firstPicture ?? '';
    _flag = blog.flag;
    _commentabled = blog.commentabled;
    _published = blog.published;
    _recommend = blog.recommend;
    _shareStatement = blog.shareStatement;
    _typeId = blog.type?.id;
    _selectedTagIds
      ..clear()
      ..addAll(blog.tags.map((tag) => tag.id));
  }

  BlogType? get _selectedType {
    for (final type in _types) {
      if (type.id == _typeId) return type;
    }
    return null;
  }

  Future<void> _pickCover() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() {
      _uploadingCover = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .uploadFile(file, namespace: 'blog/blogs');
      if (!mounted) return;
      if (result.ok) {
        setState(() => _cover = result.url ?? '');
      } else {
        setState(
          () => _error = result.message.isEmpty
              ? context.tr('封面上传失败')
              : result.message,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploadingCover = false);
    }
  }

  Future<void> _insertImage() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() {
      _uploadingContentImage = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .uploadFile(file, namespace: 'blog/blogs');
      if (!mounted) return;
      if (!result.ok || (result.url ?? '').isEmpty) {
        setState(
          () => _error = result.message.isEmpty
              ? context.tr('图片上传失败')
              : result.message,
        );
        return;
      }
      final snippet = '\n\n![${context.tr('图片')}](${result.url})\n\n';
      final text = _content.text;
      final selection = _content.selection;
      final start = selection.isValid ? selection.start : text.length;
      final end = selection.isValid ? selection.end : text.length;
      final next = text.replaceRange(start, end, snippet);
      setState(() {
        _content.text = next;
        _content.selection = TextSelection.collapsed(
          offset: start + snippet.length,
        );
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploadingContentImage = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = context.tr('标题不能为空'));
      return;
    }
    if (_description.text.trim().isEmpty) {
      setState(() => _error = context.tr('摘要不能为空'));
      return;
    }
    if (_content.text.trim().isEmpty) {
      setState(() => _error = context.tr('正文不能为空'));
      return;
    }
    if (!_isNew && _types.isEmpty) {
      setState(() => _error = context.tr('分类列表加载失败，请返回重试'));
      return;
    }
    if (!_isNew && _tags.isEmpty) {
      setState(() => _error = context.tr('标签列表加载失败，请返回重试'));
      return;
    }
    final type = _selectedType;
    if (type == null) {
      setState(() => _error = context.tr('请选择分类'));
      return;
    }
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) {
      setState(() => _error = context.tr('登录态已失效，请重新登录'));
      return;
    }
    final blog = Blog(
      id: widget.id ?? 0,
      title: _title.text.trim(),
      content: _content.text,
      firstPicture: _cover.trim().isEmpty ? null : _cover.trim(),
      description: _description.text.trim(),
      flag: _flag,
      commentabled: _commentabled,
      published: _published,
      recommend: _recommend,
      shareStatement: _shareStatement,
      type: type,
      tags: _tags
          .where((tag) => _selectedTagIds.contains(tag.id))
          .toList(growable: false),
      user: User(id: userId),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).saveBlog(blog, isNew: _isNew);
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
      title: _isNew ? context.tr('新建博客') : context.tr('编辑博客'),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? context.tr('保存中…') : context.tr('保存')),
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
                    hint: context.tr('文章标题'),
                  ),
                  const SizedBox(height: 10),
                  AdminField(
                    controller: _description,
                    label: context.tr('摘要'),
                    hint: context.tr('列表页展示的简介'),
                    maxLines: 2,
                    minLines: 2,
                  ),
                  const SizedBox(height: 10),
                  AdminDropdown<BlogType>(
                    label: context.tr('分类'),
                    options: _types,
                    selected: _selectedType,
                    labelOf: (type) => type.name,
                    onSelected: (type) => setState(() => _typeId = type.id),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      for (final flag in const <String>['原创', '转载', '翻译'])
                        AdminChip(
                          context.tr(flag),
                          selected: _flag == flag,
                          onTap: () => setState(() => _flag = flag),
                        ),
                    ],
                  ),
                  AdminSectionTitle(
                    context.tr('标签'),
                    trailing: context.tr('已选 {count} 个', {
                      'count': _selectedTagIds.length,
                    }),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final tag in _tags)
                        AdminChip(
                          tag.name,
                          selected: _selectedTagIds.contains(tag.id),
                          onTap: () => setState(() {
                            if (!_selectedTagIds.remove(tag.id)) {
                              _selectedTagIds.add(tag.id);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ImageInputField(
                    value: _cover,
                    onChanged: (value) => setState(() => _cover = value),
                    label: context.tr('封面'),
                    uploading: _uploadingCover,
                    onPick: _pickCover,
                  ),
                  AdminSectionTitle(context.tr('正文')),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      AdminChip(
                        context.tr('源码'),
                        selected: !_preview,
                        onTap: () => setState(() => _preview = false),
                      ),
                      AdminChip(
                        context.tr('预览'),
                        selected: _preview,
                        onTap: () => setState(() => _preview = true),
                      ),
                      TextButton.icon(
                        onPressed: _uploadingContentImage ? null : _insertImage,
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: Text(
                          _uploadingContentImage
                              ? context.tr('上传中…')
                              : context.tr('插入图片'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_preview)
                    Container(
                      constraints: const BoxConstraints(minHeight: 300),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: MarkdownView(data: _content.text),
                    )
                  else
                    AdminField(
                      controller: _content,
                      label: 'Markdown',
                      hint: context.tr('支持表格 / 代码块 / 图片'),
                      maxLines: 22,
                      minLines: 16,
                    ),
                  const SizedBox(height: 12),
                  AdminSwitchRow(
                    context.tr('立即发布'),
                    value: _published,
                    onChanged: (value) => setState(() => _published = value),
                    subtitle: context.tr('关闭后保存为草稿'),
                  ),
                  AdminSwitchRow(
                    context.tr('推荐到首页'),
                    value: _recommend,
                    onChanged: (value) => setState(() => _recommend = value),
                  ),
                  AdminSwitchRow(
                    context.tr('允许评论'),
                    value: _commentabled,
                    onChanged: (value) => setState(() => _commentabled = value),
                  ),
                  AdminSwitchRow(
                    context.tr('转载声明'),
                    value: _shareStatement,
                    onChanged: (value) =>
                        setState(() => _shareStatement = value),
                    subtitle: context.tr('控制文章底部是否显示版权声明'),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr('网页详情页与列表通过 ISR 自动更新，保存后通常 5 分钟内生效。'),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
    );
  }
}
