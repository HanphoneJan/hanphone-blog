import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/model/user.dart';
import '../../data/repo/account_repository.dart';
import '../../data/repo/file_repository.dart';
import '../../core/utils/validation.dart';
import '../../ui/components/user_widgets.dart';

final currentUserProvider = FutureProvider.autoDispose.family<User, int>(
  (ref, id) => ref.watch(accountRepositoryProvider).currentUser(id),
);

class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final TextEditingController _nickname = TextEditingController();
  final TextEditingController _avatar = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _captcha = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  bool _initialized = false;
  bool _saving = false;
  bool _uploading = false;
  bool _sendingCaptcha = false;
  int _countdown = 0;
  Timer? _timer;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _nickname.dispose();
    _avatar.dispose();
    _email.dispose();
    _captcha.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _fill(User user) {
    if (_initialized) return;
    _initialized = true;
    _nickname.text = user.nickname ?? user.username ?? '';
    _avatar.text = user.avatar ?? '';
    _email.text = user.email ?? '';
  }

  bool _emailChanged(User user) => _email.text.trim() != (user.email ?? '');

  bool _needCaptcha(User user) => _emailChanged(user) && !user.isAdmin;

  Future<void> _uploadAvatar() async {
    if (_uploading) return;
    final file = await pickImageFile();
    if (file == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await ref.read(fileRepositoryProvider).uploadAvatar(file);
      _avatar.text = url;
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _sendCaptcha(User user) async {
    final email = _email.text.trim();
    if (!isValidEmail(email)) {
      setState(() => _error = '请先填写有效的新邮箱');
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

  Future<void> _save(User user) async {
    final nickname = _nickname.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    if (nickname.isEmpty) {
      setState(() => _error = '昵称不能为空');
      return;
    }
    if (!isValidEmail(email)) {
      setState(() => _error = '请输入有效邮箱');
      return;
    }
    if (_needCaptcha(user) && _captcha.text.trim().isEmpty) {
      setState(() => _error = '修改邮箱需要填写验证码');
      return;
    }
    if (password.isNotEmpty) {
      if (!isValidPassword(password)) {
        setState(() => _error = '新密码至少 6 位，且包含字母和数字');
        return;
      }
      if (password != _confirm.text) {
        setState(() => _error = '两次输入的密码不一致');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(accountRepositoryProvider)
          .updateProfile(
            userId: user.id,
            nickname: nickname,
            avatar: _avatar.text.trim(),
            email: _emailChanged(user) ? email : null,
            password: password.isEmpty ? null : password,
            captcha: _needCaptcha(user) ? _captcha.text.trim() : null,
          );
      await ref.read(authControllerProvider.notifier).updateUser(updated);
      if (!mounted) return;
      context.pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('资料已更新')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final user = session?.user;
    final userId = user?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('编辑资料')),
      body: user == null || userId == null
          ? _loginPrompt(context)
          : ref
                .watch(currentUserProvider(userId))
                .when(
                  loading: () => const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(currentUserProvider(userId)),
                      child: Text('加载失败，点击重试：$error'),
                    ),
                  ),
                  data: (profile) {
                    _fill(profile);
                    return _buildForm(profile);
                  },
                ),
    );
  }

  Widget _loginPrompt(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text('请先登录'),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => context.push('/login'),
            child: const Text('去登录'),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(User profile) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final needCaptcha = _needCaptcha(profile);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Avatar(url: _avatar.text, size: 72),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      '头像同时支持上传和填写 http(s) 地址。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _uploading ? null : _uploadAvatar,
                    child: Text(_uploading ? '上传中…' : '选择图片'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _avatar,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: '头像地址',
                  prefixIcon: Icon(Icons.image_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nickname,
                decoration: const InputDecoration(
                  labelText: '昵称',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: '邮箱',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              if (needCaptcha) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _captcha,
                        decoration: const InputDecoration(
                          labelText: '新邮箱验证码',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        onPressed: _countdown > 0 || _sendingCaptcha
                            ? null
                            : () => _sendCaptcha(profile),
                        child: Text(
                          _countdown > 0
                              ? '${_countdown}s'
                              : (_sendingCaptcha ? '发送中' : '获取验证码'),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (_emailChanged(profile)) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '管理员修改邮箱无需验证码。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '新密码（可选，≥6 位含字母和数字）',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '确认新密码',
                  prefixIcon: Icon(Icons.lock_reset_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: _saving ? null : () => _save(profile),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
