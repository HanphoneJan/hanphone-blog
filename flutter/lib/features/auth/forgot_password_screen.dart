import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: ClipOval(
                      child: Image.asset(
                        'assets/tray_icon.png',
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr('找回密码'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('向注册邮箱发送验证码，验证后设置新密码'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: context.tr('邮箱'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 56,
                        child: OutlinedButton(
                          onPressed: _countdown > 0 || _sendingCaptcha
                              ? null
                              : _sendCaptcha,
                          child: Text(
                            _countdown > 0
                                ? '${_countdown}s'
                                : (_sendingCaptcha
                                      ? context.tr('发送中')
                                      : context.tr('获取验证码')),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _captcha,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: context.tr('验证码'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (!_submitting) _submit();
                    },
                    decoration: InputDecoration(
                      labelText: context.tr('新密码'),
                      border: const OutlineInputBorder(),
                    ),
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
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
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
      ),
    );
  }
}
