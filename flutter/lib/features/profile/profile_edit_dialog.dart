import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/validation.dart';
import '../../data/model/user.dart';
import '../../data/repo/account_repository.dart';
import '../../data/repo/file_repository.dart';
import '../../ui/components/user_widgets.dart';

/// 打开「编辑资料」对话框（原生 `ProfileEditDialog` 的 Flutter 版）。
///
/// 窄屏（手机）用弹窗，内容可滚动、最大高度约 62% 屏高；桌面仍走整页
/// [ProfileEditScreen]（见 `profile_screen.dart`）。
Future<void> showProfileEditDialog(BuildContext context, User profile) {
  final messenger = ScaffoldMessenger.of(context);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('编辑资料')),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      content: SizedBox(
        width: 340,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.62,
          ),
          child: SingleChildScrollView(
            child: ProfileEditForm(
              profile: profile,
              onSaved: (user) {
                Navigator.of(dialogContext).pop();
                messenger.showSnackBar(
                  SnackBar(content: Text(L10n.tr('资料已更新'))),
                );
              },
              onCancel: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 编辑资料表单：头像（上传 / 填地址）+ 昵称 + 邮箱（改邮箱需验证码）+ 新密码。
///
/// 对话框与桌面整页共用同一份实现，保存后已同步登录态（[AuthController.updateUser]），
/// 由调用方决定关闭方式。
class ProfileEditForm extends ConsumerStatefulWidget {
  const ProfileEditForm({
    super.key,
    required this.profile,
    required this.onSaved,
    required this.onCancel,
  });

  final User profile;
  final ValueChanged<User> onSaved;
  final VoidCallback onCancel;

  @override
  ConsumerState<ProfileEditForm> createState() => _ProfileEditFormState();
}

class _ProfileEditFormState extends ConsumerState<ProfileEditForm> {
  late final TextEditingController _nickname;
  late final TextEditingController _avatarInput;
  late final TextEditingController _email;
  final TextEditingController _captcha = TextEditingController();
  final TextEditingController _password = TextEditingController();

  /// 预览 / 保存用的头像地址：只有完整合法的 http(s) 才更新，
  /// 避免半截地址把预览打空、或被当成头像提交。
  late String _avatarUrl;
  bool _avatarTouched = false;

  bool _saving = false;
  bool _uploading = false;
  bool _sendingCaptcha = false;
  int _countdown = 0;
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nickname = TextEditingController(
      text: profile.nickname ?? profile.username ?? '',
    );
    _avatarUrl = profile.avatar ?? '';
    _avatarInput = TextEditingController(text: _avatarUrl);
    _email = TextEditingController(text: profile.email ?? '');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nickname.dispose();
    _avatarInput.dispose();
    _email.dispose();
    _captcha.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _emailChanged {
    final email = _email.text.trim();
    return email.isNotEmpty && email != (widget.profile.email ?? '').trim();
  }

  bool get _needCaptcha => _emailChanged && !widget.profile.isAdmin;

  bool get _avatarInvalid =>
      _avatarTouched &&
      _avatarInput.text.trim().isNotEmpty &&
      !_isHttpUrl(_avatarInput.text);

  static bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  void _onAvatarInputChanged(String value) {
    setState(() {
      _avatarTouched = true;
      if (value.trim().isEmpty) {
        _avatarUrl = '';
      } else if (_isHttpUrl(value)) {
        _avatarUrl = value.trim();
      }
    });
  }

  Future<void> _pickAvatar() async {
    if (_uploading) return;
    final file = await pickImageFile();
    if (file == null || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await ref.read(fileRepositoryProvider).uploadAvatar(file);
      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _avatarInput.text = url;
        _avatarTouched = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _sendCaptcha() async {
    final email = _email.text.trim();
    if (!isValidEmail(email)) {
      setState(() => _error = context.tr('请先填写正确的新邮箱'));
      return;
    }
    if (_countdown > 0 || _sendingCaptcha) return;
    setState(() {
      _sendingCaptcha = true;
      _error = null;
    });
    try {
      await ref.read(accountRepositoryProvider).sendCaptcha(email);
      _startCountdown();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sendingCaptcha = false);
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _countdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_countdown <= 1) {
        timer.cancel();
        setState(() => _countdown = 0);
      } else {
        setState(() => _countdown--);
      }
    });
  }

  Future<void> _save() async {
    final nickname = _nickname.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    if (nickname.isEmpty) {
      setState(() => _error = context.tr('昵称不能为空'));
      return;
    }
    if (!isValidEmail(email)) {
      setState(() => _error = context.tr('请输入有效邮箱'));
      return;
    }
    if (_needCaptcha && _captcha.text.trim().isEmpty) {
      setState(() => _error = context.tr('修改邮箱需要填写验证码'));
      return;
    }
    if (password.isNotEmpty && !isValidPassword(password)) {
      setState(() => _error = context.tr('新密码至少 6 位，且包含字母和数字'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(accountRepositoryProvider)
          .updateProfile(
            userId: widget.profile.id,
            nickname: nickname,
            avatar: _avatarUrl.trim(),
            email: _emailChanged ? email : null,
            password: password.isEmpty ? null : password,
            captcha: _needCaptcha ? _captcha.text.trim() : null,
          );
      await ref.read(authControllerProvider.notifier).updateUser(updated);
      if (!mounted) return;
      widget.onSaved(updated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = _saving || _uploading || _sendingCaptcha;
    final hintStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.outline,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: InkWell(
            onTap: _uploading ? null : _pickAvatar,
            customBorder: const CircleBorder(),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Avatar(
                  url: _avatarUrl.isEmpty ? null : _avatarUrl,
                  name: _nickname.text.trim(),
                  size: 72,
                ),
                if (_uploading)
                  const SizedBox(
                    width: 72,
                    height: 72,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.tr('点击头像从相册更换，或直接填头像地址'),
          textAlign: TextAlign.center,
          style: hintStyle,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nickname,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: context.tr('昵称'),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _avatarInput,
          textInputAction: TextInputAction.next,
          onChanged: _onAvatarInputChanged,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: context.tr('头像地址'),
            hintText: 'https://example.com/avatar.jpg',
            border: const OutlineInputBorder(),
            isDense: true,
            errorText: _avatarInvalid
                ? context.tr('需为 http:// 或 https:// 开头的完整地址')
                : null,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                onChanged: (value) => setState(() {
                  if (value.trim() != (widget.profile.email ?? '').trim()) {
                    _captcha.clear();
                  }
                }),
                decoration: InputDecoration(
                  labelText: context.tr('邮箱'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 48,
              child: TextButton(
                onPressed: _emailChanged && !busy ? _sendCaptcha : null,
                child: Text(
                  _countdown > 0
                      ? context.tr('重新发送({seconds}s)', {'seconds': _countdown})
                      : (_emailChanged
                            ? context.tr('获取验证码')
                            : context.tr('未修改')),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _captcha,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: context.tr('邮箱验证码'),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        if (!_needCaptcha && !widget.profile.isAdmin)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.tr('修改邮箱时需向新邮箱发送验证码'), style: hintStyle),
          ),
        const SizedBox(height: 10),
        TextField(
          controller: _password,
          obscureText: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: context.tr('新密码（可选）'),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 4),
        Text(context.tr('密码留空则不改；至少 6 位且含字母和数字'), style: hintStyle),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: busy ? null : widget.onCancel,
              child: Text(context.tr('取消')),
            ),
            TextButton(
              onPressed: busy ? null : _save,
              child: Text(_saving ? context.tr('保存中…') : context.tr('保存')),
            ),
          ],
        ),
      ],
    );
  }
}
