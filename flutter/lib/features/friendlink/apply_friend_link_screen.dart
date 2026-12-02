import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/i18n/l10n.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/net/api_exception.dart';
import '../../core/net/api_result.dart';
import '../../core/utils/image_url.dart';
import '../../core/utils/json.dart';
import '../../data/model/friend_link.dart';
import '../../data/repo/file_repository.dart';
import '../../ui/components/remote_image.dart';
import 'friend_links_screen.dart';

/// 申请友链的两种填写方式（对齐网页 ApplyModal 的「表单填写 / 文本粘贴」tab）
enum _ApplyMode { form, text }

class ApplyFriendLinkScreen extends ConsumerStatefulWidget {
  const ApplyFriendLinkScreen({super.key});

  @override
  ConsumerState<ApplyFriendLinkScreen> createState() =>
      _ApplyFriendLinkScreenState();
}

class _ApplyFriendLinkScreenState extends ConsumerState<ApplyFriendLinkScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _url = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _nickname = TextEditingController();
  final TextEditingController _avatar = TextEditingController();
  final TextEditingController _siteshot = TextEditingController();
  final TextEditingController _rss = TextEditingController();
  final TextEditingController _color = TextEditingController(text: '#1890ff');
  final TextEditingController _applyText = TextEditingController();

  _ApplyMode _mode = _ApplyMode.form;
  bool _submitting = false;
  bool _uploadingAvatar = false;
  bool _uploadingSiteshot = false;
  String? _error;

  /// 幂等 id：失败重试复用同一个，成功后才换新，避免重试写重复记录
  String _requestId = const Uuid().v4();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _description.dispose();
    _nickname.dispose();
    _avatar.dispose();
    _siteshot.dispose();
    _rss.dispose();
    _color.dispose();
    _applyText.dispose();
    super.dispose();
  }

  String? _blankToNull(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _fail(String message) => setState(() => _error = message);

  String _errorText(Object error) {
    if (error is ApiException) return error.message;
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final map = asMap(data);
        final message = asString(map['message']) ?? asString(map['error']);
        if (message != null && message.isNotEmpty) return message;
      }
      return L10n.tr('网络异常，请稍后重试');
    }
    return error.toString();
  }

  /// 相册图 → 公开上传接口（`/upload/public-image`，字段名 `file`）。
  /// 申请页免登录，不能走需要 Token 的 `uploadAvatar`。
  Future<String> _uploadPublicImage(String path, String name) async {
    final multipart = await MultipartFile.fromFile(path, filename: name);
    final response = await ref
        .read(apiClientProvider)
        .file
        .post<dynamic>(
          'upload/public-image',
          data: FormData.fromMap(<String, Object>{'file': multipart}),
        );
    final json = asMap(response.data);
    final url = asString(json['url']);
    if (asInt(json['code']) != 200 || url == null || url.isEmpty) {
      throw ApiException(L10n.tr('图片上传失败，请稍后重试'));
    }
    return url;
  }

  Future<void> _pickAndUpload(
    TextEditingController target, {
    required bool avatar,
  }) async {
    if (_submitting) return;
    final file = await pickImageFile();
    if (file == null) return;
    final uploading = avatar ? _uploadingAvatar : _uploadingSiteshot;
    if (uploading) return;
    setState(() {
      if (avatar) {
        _uploadingAvatar = true;
      } else {
        _uploadingSiteshot = true;
      }
      _error = null;
    });
    try {
      final size = await file.length();
      if (size > 10 * 1024 * 1024) {
        throw ApiException(L10n.tr('图片不能超过 10MB'));
      }
      final url = await _uploadPublicImage(file.path, file.name);
      if (!mounted) return;
      target.text = url;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(avatar ? context.tr('头像已上传') : context.tr('截图已上传')),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = avatar
            ? context.tr('头像上传失败：{error}', {'error': _errorText(error)})
            : context.tr('截图上传失败：{error}', {'error': _errorText(error)}),
      );
    } finally {
      if (mounted) {
        setState(() {
          if (avatar) {
            _uploadingAvatar = false;
          } else {
            _uploadingSiteshot = false;
          }
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting || _uploadingAvatar || _uploadingSiteshot) return;
    final name = _name.text.trim();
    final url = _url.text.trim();
    final description = _description.text.trim();
    final applyText = _applyText.text.trim();

    if (_mode == _ApplyMode.form) {
      if (name.isEmpty) return _fail(context.tr('请填写网站名称'));
      if (url.isEmpty) return _fail(context.tr('请填写网站地址'));
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        return _fail(context.tr('网站地址需以 http:// 或 https:// 开头'));
      }
      if (description.isEmpty) return _fail(context.tr('请填写网站描述'));
    } else if (applyText.isEmpty) {
      return _fail(context.tr('请粘贴站点信息'));
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final response = await ref
          .read(apiClientProvider)
          .blog
          .post<dynamic>(
            'friendLinks/apply',
            data: <String, Object?>{
              'name': name,
              'url': url,
              'description': description,
              'type': 'friend',
              'recommend': false,
              'published': false,
              'avatar': _blankToNull(_avatar) ?? '',
              'siteshot': _blankToNull(_siteshot),
              'rss': _blankToNull(_rss),
              'nickname': _blankToNull(_nickname),
              'color': _blankToNull(_color),
              if (_mode == _ApplyMode.text && applyText.isNotEmpty)
                'applyText': applyText,
            },
            options: Options(
              headers: <String, Object>{'X-Request-Id': _requestId},
            ),
          );
      unwrapResult<FriendLink>(
        response,
        (data) => FriendLink.fromJson(asMap(data)),
        fallbackMessage: L10n.tr('申请失败，请稍后重试'),
      );
      if (!mounted) return;
      _requestId = const Uuid().v4();
      final messenger = ScaffoldMessenger.of(context);
      ref.invalidate(friendLinksProvider);
      context.pop();
      messenger.showSnackBar(SnackBar(content: Text(context.tr('申请已提交，等待审核'))));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _errorText(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('申请友链'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    FilterChip(
                      label: Text(context.tr('表单填写')),
                      selected: _mode == _ApplyMode.form,
                      onSelected: (_) =>
                          setState(() => _mode = _ApplyMode.form),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(context.tr('文本粘贴')),
                      selected: _mode == _ApplyMode.text,
                      onSelected: (_) =>
                          setState(() => _mode = _ApplyMode.text),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_mode == _ApplyMode.form) ...<Widget>[
                  _field(controller: _name, label: '网站名称'),
                  const SizedBox(height: 10),
                  _field(
                    controller: _url,
                    label: '网站地址',
                    hint: 'https://example.com',
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  _field(
                    controller: _description,
                    label: '网站描述',
                    minLines: 2,
                    maxLines: 4,
                  ),
                  const SizedBox(height: 10),
                  _field(controller: _nickname, label: '站长昵称（可选）'),
                  const SizedBox(height: 10),
                  _field(
                    controller: _avatar,
                    label: '头像地址（可选）',
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _avatar,
                    builder: (context, value, child) => _ImageUploadRow(
                      url: value.text,
                      uploading: _uploadingAvatar,
                      hint: '可从相册上传头像',
                      onPick: () => _pickAndUpload(_avatar, avatar: true),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _field(
                    controller: _siteshot,
                    label: '站点截图（可选）',
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _siteshot,
                    builder: (context, value, child) => _ImageUploadRow(
                      url: value.text,
                      uploading: _uploadingSiteshot,
                      hint: '可从相册上传站点截图',
                      onPick: () => _pickAndUpload(_siteshot, avatar: false),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _field(
                    controller: _rss,
                    label: 'RSS 地址（可选）',
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 10),
                  _field(
                    controller: _color,
                    label: '主题颜色（可选）',
                    hint: '#1890ff',
                  ),
                ] else ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          context.tr('粘贴 JSON / YAML / 中文键值对均可，例如：'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr(
                            '名称: 云林有风\n链接: https://example.com\n描述: 一句话介绍\n头像 / 截图 / RSS / 昵称 / 颜色（可选）',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _field(
                    controller: _applyText,
                    label: '站点信息',
                    hint: '直接粘贴网站友链代码或键值文本',
                    minLines: 8,
                    maxLines: 12,
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed:
                        _submitting || _uploadingAvatar || _uploadingSiteshot
                        ? null
                        : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.tr('提交申请')),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr('提交后需人工审核，通过后会出现在友链页。'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    int minLines = 1,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      minLines: minLines,
      maxLines: maxLines,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: context.tr(label),
        hintText: hint == null ? null : context.tr(hint),
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}

/// 友链表单里的图片地址行：56dp 预览 + 相册上传。
class _ImageUploadRow extends StatelessWidget {
  const _ImageUploadRow({
    required this.url,
    required this.uploading,
    required this.hint,
    required this.onPick,
  });

  final String url;
  final bool uploading;
  final String hint;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = url.trim();
    final preview = trimmed.isEmpty ? null : resolveImageUrl(trimmed);
    return Row(
      children: <Widget>[
        if (preview != null) ...<Widget>[
          RemoteImage(url: trimmed, width: 56, height: 56),
          const SizedBox(width: 10),
        ],
        TextButton(
          onPressed: uploading ? null : onPick,
          child: Text(uploading ? context.tr('上传中…') : context.tr('从相册选择')),
        ),
        if (uploading) ...<Widget>[
          const SizedBox(width: 10),
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ] else if (preview == null) ...<Widget>[
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              context.tr(hint),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
