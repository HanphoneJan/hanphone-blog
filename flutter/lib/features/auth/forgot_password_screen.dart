import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../ui/components/form_field.dart';
import '../../core/utils/validation.dart';
import '../../data/repo/account_repository.dart';

/// 找回密码：对齐原生 `ForgotPasswordScreen.kt`。
///
/// 向注册邮箱发通用验证码，验证后设置新密码；重置成功会让该用户全端下线，
/// 所以这里不自动登录，回到上一层让用户用新密码登录。
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _captcha = TextEditingController();
  final TextEditingController _password = TextEditingController();

  bool _submitting = false;
  bool _sendingCaptcha = false;
  int _countdown = 0;
  Timer? _timer;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _captcha.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCaptcha() async {
    final email = _email.text.trim();
    if (!isValidEmail(email)) {
      setState(() => _error = context.tr('请先填写有效邮箱'));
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

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!isValidEmail(email)) {
      setState(() => _error = context.tr('请输入有效邮箱'));
      return;
    }
    if (_captcha.text.trim().isEmpty) {
      setState(() => _error = context.tr('请填写邮箱验证码'));
      return;
    }
    if (!isValidPassword(password)) {
      setState(() => _error = context.tr('新密码至少 6 位，且包含字母和数字'));
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider)
          .resetPassword(
            email: email,
            captcha: _captcha.text.trim(),
            newPassword: password,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      context.pop();
      messenger.showSnackBar(
        SnackBar(content: Text(L10n.tr('密码重置成功，请用新密码登录'))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 4, bottom: 12),
                  child: Text(
                    context.tr('向注册邮箱发送验证码，验证后设置新密码；重置成功会令该账号全端下线。'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FormCard(
                  children: <Widget>[
                    FormRow(
                      controller: _email,
                      label: context.tr('邮箱'),
                      placeholder: context.tr('请输入注册邮箱'),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      trailing: OutlinedButton(
                        onPressed: _countdown > 0 || _sendingCaptcha
                            ? null
                            : _sendCaptcha,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          _countdown > 0
                              ? '${_countdown}s'
                              : (_sendingCaptcha
                                    ? context.tr('发送中')
                                    : context.tr('获取验证码')),
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    ),
                    const FormDivider(),
                    FormRow(
                      controller: _captcha,
                      label: context.tr('验证码'),
                      placeholder: context.tr('邮箱验证码'),
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                    ),
                    const FormDivider(),
                    FormRow(
                      controller: _password,
                      label: context.tr('新密码'),
                      placeholder: context.tr('字母 + 数字'),
                      mask: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (!_submitting) _submit();
                      },
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 40,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      _submitting ? context.tr('提交中…') : context.tr('重置密码'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
