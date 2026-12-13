import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/validation.dart';
import '../../data/model/user.dart';
import '../../data/repo/account_repository.dart';
import '../../data/repo/file_repository.dart';
import '../../ui/components/form_field.dart';
import '../../ui/components/user_widgets.dart';

/// 打开「编辑资料」整页（原生 `ProfileEditPage` 的 Flutter 版）。
///
/// 2026-12 起手机也走整页：254dp 宽的弹窗里 84dp 的 label 列会把「新密码」折行、
/// 值被截断，用户判定比整页更丑。
Future<void> showProfileEditDialog(BuildContext context, User profile) {
  return context.push('/me/edit');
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
          context.tr('点击头像从相册更换，或填写下方头像地址'),
          textAlign: TextAlign.center,
          style: hintStyle,
        ),
        const SizedBox(height: 16),
        FormCard(
          children: <Widget>[
            FormRow(
              controller: _avatarInput,
              label: context.tr('头像'),
              placeholder: 'https://example.com/avatar.jpg',
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              onChanged: _onAvatarInputChanged,
              error: _avatarInvalid
                  ? context.tr('需为 http:// 或 https:// 开头的完整地址')
                  : null,
            ),
            const FormDivider(),
            FormRow(
              controller: _nickname,
              label: context.tr('昵称'),
              placeholder: context.tr('请输入昵称'),
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            const FormDivider(),
            FormRow(
              controller: _email,
              label: context.tr('邮箱'),
              placeholder: context.tr('登录邮箱'),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              onChanged: (value) => setState(() {
                if (value.trim() != (widget.profile.email ?? '').trim()) {
                  _captcha.clear();
                }
              }),
              trailing: TextButton(
                onPressed: _emailChanged && !busy ? _sendCaptcha : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _countdown > 0
                      ? context.tr('重发({seconds}s)', {'seconds': _countdown})
                      : (_emailChanged
                            ? context.tr('获取验证码')
                            : context.tr('未修改')),
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ),
            if (_needCaptcha) ...<Widget>[
              const FormDivider(),
              FormRow(
                controller: _captcha,
                label: context.tr('验证码'),
                placeholder: context.tr('已发送到新邮箱'),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
            ],
            const FormDivider(),
            FormRow(
              controller: _password,
              label: context.tr('新密码'),
              placeholder: context.tr('留空不改'),
              mask: true,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _needCaptcha
              ? context.tr('修改邮箱需向新邮箱发送验证码；密码留空则不改（至少 6 位且含字母和数字）。')
              : (widget.profile.isAdmin
                    ? context.tr('管理员修改邮箱免验证码；密码留空则不改（至少 6 位且含字母和数字）。')
                    : context.tr('密码留空则不改；至少 6 位且含字母和数字。')),
          style: hintStyle,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: busy ? null : widget.onCancel,
              child: Text(context.tr('取消')),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: busy ? null : _save,
              child: Text(_saving ? context.tr('保存中…') : context.tr('保存')),
            ),
          ],
        ),
      ],
    );
  }
}
