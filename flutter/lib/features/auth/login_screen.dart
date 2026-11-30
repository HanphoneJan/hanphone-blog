import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/oauth_service.dart';
import '../../core/config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validation.dart';
import '../../data/repo/account_repository.dart';

enum _AuthMode { login, register }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _nickname = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _captcha = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  _AuthMode _mode = _AuthMode.login;
  bool _obscure = true;
  bool _submitting = false;
  bool _sendingCaptcha = false;
  int _countdown = 0;
  Timer? _timer;
  String? _error;

  bool get _isRegister => _mode == _AuthMode.register;

  @override
  void dispose() {
    _timer?.cancel();
    _username.dispose();
    _nickname.dispose();
    _email.dispose();
    _captcha.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    if (_isRegister) {
      final email = _email.text.trim();
      if (!isValidEmail(email)) {
        setState(() => _error = '请输入有效邮箱');
        return;
      }
      if (!isValidPassword(password)) {
        setState(() => _error = '密码至少 6 位，且包含字母和数字');
        return;
      }
      if (password != _confirm.text) {
        setState(() => _error = '两次输入的密码不一致');
        return;
      }
      if (_captcha.text.trim().isEmpty) {
        setState(() => _error = '请填写邮箱验证码');
        return;
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_isRegister) {
        await ref.read(authControllerProvider.notifier).register(
              username: username,
              nickname: _nickname.text.trim().isEmpty
                  ? username
                  : _nickname.text.trim(),
              email: _email.text.trim(),
              password: password,
              captcha: _captcha.text.trim(),
            );
      } else {
        await ref
            .read(authControllerProvider.notifier)
            .signInWithPassword(username: username, password: password);
      }
      // 成功后由 build 里的 auth 监听统一 pop。
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendCaptcha() async {
    final email = _email.text.trim();
    if (!isValidEmail(email)) {
      setState(() => _error = '请先填写有效邮箱');
      return;
    }
    if (_countdown > 0 || _sendingCaptcha) return;
    setState(() {
      _sendingCaptcha = true;
      _error = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider)
          .sendCaptcha(email, scene: 'register');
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

  Future<void> _oauth(String provider) async {
    await ref.read(oauthServiceProvider).open(provider);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      if (next?.user != null && mounted && context.canPop()) {
        context.pop();
      }
    });

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final oauth = ref.watch(oauthServiceProvider);

    return Scaffold(
      appBar: AppBar(title: Text(_isRegister ? '注册' : '登录')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTones.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '云',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      AppConfig.appName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _username,
                  autofocus: !_isRegister,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '用户名',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_isRegister) ...<Widget>[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nickname,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '昵称（可选，默认用户名）',
                      prefixIcon: Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '邮箱',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _captcha,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: '邮箱验证码',
                            prefixIcon: Icon(Icons.verified_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 56,
                        child: OutlinedButton(
                          onPressed:
                              _countdown > 0 || _sendingCaptcha ? null : _sendCaptcha,
                          child: Text(
                            _countdown > 0
                                ? '${_countdown}s'
                                : (_sendingCaptcha ? '发送中' : '获取验证码'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _isRegister ? '密码（≥6 位，含字母和数字）' : '密码',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                if (_isRegister) ...<Widget>[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirm,
                    obscureText: true,
                    onSubmitted: (_) => _submitting ? null : _submit(),
                    decoration: const InputDecoration(
                      labelText: '确认密码',
                      prefixIcon: Icon(Icons.lock_reset_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: scheme.error)),
                ],
                ValueListenableBuilder<String?>(
                  valueListenable: oauth.lastError,
                  builder: (context, error, child) {
                    if (error == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error, style: TextStyle(color: scheme.error)),
                    );
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isRegister ? '注册并登录' : '登录'),
                  ),
                ),
                const SizedBox(height: 10),
                if (!_isRegister)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.push('/forgot'),
                      child: const Text('忘记密码？'),
                    ),
                  ),
                const Divider(height: 28),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _oauth('github'),
                        icon: const Icon(Icons.code_rounded, size: 18),
                        label: const Text('GitHub 登录'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _oauth('google'),
                        icon: const Icon(Icons.g_mobiledata_rounded, size: 22),
                        label: const Text('Google 登录'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => _switchMode(
                    _isRegister ? _AuthMode.login : _AuthMode.register,
                  ),
                  child: Text(_isRegister ? '已有账号？去登录' : '没有账号？立即注册'),
                ),
                const SizedBox(height: 8),
                Text(
                  '第三方登录会打开系统浏览器，授权完成后自动返回。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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

