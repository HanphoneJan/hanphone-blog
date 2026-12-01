import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/model/friend_link.dart';
import '../../../data/repo/file_repository.dart';
import '../../../ui/components/image_input_field.dart';
import '../../../ui/components/user_widgets.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'links_controller.dart';
import 'parse_apply_text.dart';

class AdminLinksScreen extends ConsumerWidget {
  const AdminLinksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminLinksProvider);
    final controller = ref.read(adminLinksProvider.notifier);
    return AdminScaffold(
      title: '友链管理',
      actions: <Widget>[
        TextButton(
          onPressed: () => _edit(context, controller, null),
          child: const Text('新增'),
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
              const AdminEmpty('还没有友链申请')
            else
              for (final link in state.items) ...<Widget>[
                _LinkRow(
                  link: link,
                  onEdit: () => _edit(context, controller, link),
                  onPublish: () => controller.togglePublished(link),
                  onRecommend: () => controller.toggleRecommend(link),
                  onDelete: () async {
                    final ok = await confirmAdmin(
                      context,
                      title: '删除友链',
                      message: '确定删除「${link.name}」？',
                      confirmText: '删除',
                      destructive: true,
                    );
                    if (ok) await controller.delete(link);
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
    AdminLinksController controller,
    FriendLink? link,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _LinkDialog(initial: link, controller: controller),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.link,
    required this.onEdit,
    required this.onPublish,
    required this.onRecommend,
    required this.onDelete,
  });

  final FriendLink link;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onRecommend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final apply = (link.applyText ?? '').replaceAll(RegExp(r'\s+'), ' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Avatar(url: link.avatar, name: link.name, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        link.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    if (link.recommend) ...<Widget>[
                      const SizedBox(width: 6),
                      const AdminStarMark(),
                    ],
                  ],
                ),
                Text(
                  link.url.isNotEmpty ? link.url : (link.linkUrl ?? '（未填写网址）'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (apply.isNotEmpty)
                  Text(
                    '申请原文：${apply.length > 40 ? '${apply.substring(0, 40)}…' : apply}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: AdminBadge(
                    link.published == true ? '已上线' : '待审核',
                    color: link.published == true
                        ? scheme.primary
                        : scheme.outline,
                  ),
                ),
              ],
            ),
          ),
          AdminRowMenu(<AdminMenuAction>[
            AdminMenuAction(
              link.published == true ? '下线' : '上线',
              onTap: onPublish,
            ),
            AdminMenuAction(
              link.recommend ? '取消推荐' : '设为推荐',
              onTap: onRecommend,
            ),
            AdminMenuAction('编辑', onTap: onEdit),
            AdminMenuAction('删除', onTap: onDelete, destructive: true),
          ]),
        ],
      ),
    );
  }
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.initial, required this.controller});

  final FriendLink? initial;
  final AdminLinksController controller;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _url = TextEditingController(
    text: widget.initial?.url ?? '',
  );
  late final TextEditingController _linkUrl = TextEditingController(
    text: widget.initial?.linkUrl ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late final TextEditingController _rss = TextEditingController(
    text: widget.initial?.rss ?? '',
  );
  late final TextEditingController _nickname = TextEditingController(
    text: widget.initial?.nickname ?? '',
  );
  late final TextEditingController _color = TextEditingController(
    text: widget.initial?.color ?? '',
  );
  late String _avatar = widget.initial?.avatar ?? '';
  late String _siteshot = widget.initial?.siteshot ?? '';
  late bool _published = widget.initial?.published == true;
  late bool _recommend = widget.initial?.recommend ?? false;
  bool _uploadingAvatar = false;
  bool _uploadingSiteshot = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _linkUrl.dispose();
    _description.dispose();
    _rss.dispose();
    _nickname.dispose();
    _color.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploadingAvatar = true);
    try {
      final url = await widget.controller.uploadImage(file, avatar: true);
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = '头像上传失败');
      } else {
        setState(() => _avatar = url);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _pickSiteshot() async {
    final file = await pickImageFile();
    if (file == null) return;
    setState(() => _uploadingSiteshot = true);
    try {
      final url = await widget.controller.uploadImage(file, avatar: false);
      if (!mounted) return;
      if (url == null) {
        setState(() => _error = '截图上传失败');
      } else {
        setState(() => _siteshot = url);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploadingSiteshot = false);
    }
  }

  void _applyParsed() {
    final parsed = parseApplyText(widget.initial?.applyText ?? '');
    if (parsed.isEmpty) {
      setState(() => _error = '未能从文本中解析出有效字段');
      return;
    }
    setState(() {
      if (parsed.name != null) _name.text = parsed.name!;
      if (parsed.url != null) _url.text = parsed.url!;
      if (parsed.linkUrl != null) _linkUrl.text = parsed.linkUrl!;
      if (parsed.description != null) _description.text = parsed.description!;
      if (parsed.avatar != null) _avatar = parsed.avatar!;
      if (parsed.siteshot != null) _siteshot = parsed.siteshot!;
      if (parsed.rss != null) _rss.text = parsed.rss!;
      if (parsed.nickname != null) _nickname.text = parsed.nickname!;
      if (parsed.color != null) _color.text = parsed.color!;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '名称不能为空');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final link = (widget.initial ?? const FriendLink(id: 0)).copyWith(
        name: _name.text.trim(),
        url: _url.text.trim(),
        linkUrl: _linkUrl.text.trim(),
        description: _description.text.trim(),
        avatar: _avatar,
        siteshot: _siteshot,
        rss: _rss.text.trim(),
        nickname: _nickname.text.trim(),
        color: _color.text.trim(),
        published: _published,
        recommend: _recommend,
      );
      await widget.controller.save(link);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apply = widget.initial?.applyText ?? '';
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.initial == null ? '新增友链' : '编辑友链',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      if (apply.isNotEmpty) ...<Widget>[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Text('申请原文'),
                              const SizedBox(height: 4),
                              Text(
                                apply,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              TextButton(
                                onPressed: _applyParsed,
                                child: const Text('解析文本填入表单'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      AdminField(controller: _name, label: '名称'),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _url,
                        label: '链接',
                        hint: 'https://',
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _linkUrl,
                        label: '回访链接',
                        hint: '可留空',
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _description,
                        label: '简介',
                        maxLines: 2,
                        minLines: 2,
                      ),
                      const SizedBox(height: 10),
                      ImageInputField(
                        value: _avatar,
                        onChanged: (value) => setState(() => _avatar = value),
                        label: '头像',
                        uploading: _uploadingAvatar,
                        onPick: _pickAvatar,
                        round: true,
                      ),
                      const SizedBox(height: 10),
                      ImageInputField(
                        value: _siteshot,
                        onChanged: (value) => setState(() => _siteshot = value),
                        label: '站点截图',
                        uploading: _uploadingSiteshot,
                        onPick: _pickSiteshot,
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _rss,
                        label: 'RSS 地址',
                        hint: '可留空',
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _nickname,
                        label: '站长昵称',
                        hint: '可留空',
                      ),
                      const SizedBox(height: 10),
                      AdminField(
                        controller: _color,
                        label: '主题颜色',
                        hint: '可留空，如 #1890ff',
                      ),
                      const SizedBox(height: 8),
                      AdminSwitchRow(
                        '上线（审核通过）',
                        value: _published,
                        onChanged: (value) =>
                            setState(() => _published = value),
                      ),
                      AdminSwitchRow(
                        '推荐',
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
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? '保存中…' : '保存'),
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
