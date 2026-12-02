import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config.dart';
import '../../core/auth/oauth_service.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../app/breakpoints.dart';
import '../../ui/components/desktop_back_button.dart';

/// 登录页：对齐原生 `LoginScreen.kt`。
///
/// 顶栏只保留返回（标题由页面里的品牌区承担），四组内容等距铺满整屏：
/// 品牌 / 账号密码 / 第三方 / 注册入口。
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();

  bool _submitting = false;
  bool _awaitingWebLogin = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = context.tr('请输入用户名和密码'));
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signInWithPassword(username: username, password: password);
      // 成功后由 build 里的 auth 监听统一 pop。
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// 第三方登录：打开系统浏览器，回跳后由 auth_guard 收尾（这里不等待结果）。
  Future<void> _oauth(String provider) async {
    await ref.read(oauthServiceProvider).open(provider);
  }

  /// 桌面端：打开网页 SSO 交接页，网页登录态生成一次性 code 后通过
  /// `hanphone://oauth/callback?code=...` 回到 App，由 OAuthService 兑换。
  Future<void> _webLogin() async {
    final ok = await ref
        .read(linkOpenerProvider)
        .open(Uri.parse('${AppConfig.siteBase}/desktop-login'));
    if (!mounted) return;
    setState(() {
      _awaitingWebLogin = ok;
      _error = ok ? null : context.tr('无法打开浏览器，请检查系统默认浏览器');
    });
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
    final compact = breakpointOf(MediaQuery.sizeOf(context).width).isCompact;

    final content = LayoutBuilder(
      builder: (context, viewport) {
        Widget capped(Widget child) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: child,
          ),
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: viewport.maxHeight - 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                // ===== 品牌 =====
                capped(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ClipOval(
                        child: Image.asset(
                          'assets/tray_icon.png',
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.tr('登录云林有风'),
                        style: theme.textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),

                // ===== 账号密码 =====
                capped(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        controller: _username,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: context.tr('用户名'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (!_submitting) _submit();
                        },
                        decoration: InputDecoration(
                          labelText: context.tr('密码'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      // 忘记密码入口：右对齐紧跟密码框，不把登录按钮顶开。
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _submitting
                              ? null
                              : () => context.push('/forgot'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            context.tr('忘记密码？'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 4),
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ),
                      SizedBox(
                        height: 44,
                        child: FilledButton(
                          onPressed: _submitting ? null : _submit,
                          child: Text(
                            _submitting ? context.tr('登录中…') : context.tr('登录'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ===== 第三方登录 =====
                capped(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Divider(
                              color: scheme.outline.withValues(alpha: 0.12),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              context.tr('或'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: scheme.outline.withValues(alpha: 0.12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _submitting
                                  ? null
                                  : () => _oauth('github'),
                              child: Text(context.tr('GitHub 登录')),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _submitting
                                  ? null
                                  : () => _oauth('google'),
                              child: Text(context.tr('Google 登录')),
                            ),
                          ),
                        ],
                      ),
                      ValueListenableBuilder<String?>(
                        valueListenable: oauth.lastError,
                        builder: (context, error, child) {
                          if (error == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              error,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                if (PlatformCapabilities.forCurrent().isDesktop)
                  capped(
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        TextButton.icon(
                          onPressed: _submitting ? null : _webLogin,
                          icon: const Icon(Icons.language, size: 16),
                          label: Text(context.tr('使用网页登录状态')),
                        ),
                        if (_awaitingWebLogin)
                          Text(
                            context.tr('已在浏览器打开授权页，完成后会自动回到本窗口'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),

                // ===== 注册入口 =====
                capped(
                  TextButton(
                    onPressed: () => context.push('/register'),
                    child: Text(context.tr('没有账号？立即注册')),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    return Scaffold(
      appBar: compact ? AppBar() : null,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: content),
          if (!compact)
            const Positioned(top: 12, left: 12, child: DesktopBackButton()),
        ],
      ),
    );
  }
}
