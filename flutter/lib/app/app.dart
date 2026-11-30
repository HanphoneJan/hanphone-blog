import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/theme/app_theme.dart';
import '../core/auth/auth_controller.dart';
import '../core/auth/oauth_service.dart';
import '../core/platform/tray_service.dart';
import '../data/chat/chat_socket.dart';
import 'router.dart';

class HanphoneBlogApp extends ConsumerWidget {
  const HanphoneBlogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // 冷启动时也要接住 OAuth 回跳。
    ref.watch(oauthServiceProvider);
    ref.watch(trayServiceProvider);
    void syncChat(String? token) {
      final socket = ref.read(chatSocketProvider);
      if (token != null && token.isNotEmpty) {
        socket.connect(token);
      } else {
        socket.disconnect();
      }
    }

    // Riverpod 3 的 ref.listen 没有 fireImmediately：先同步一次当前登录态。
    syncChat(ref.read(authControllerProvider)?.token);
    ref.listen(authControllerProvider, (previous, next) {
      syncChat(next?.token);
    });
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        // gpt_markdown / 其他仍依赖 package:flutter/material.dart 的包需要旧版
        // Theme 与 MaterialLocalizations；material_ui 提供官方桥接。
        // ignore: deprecated_member_use
        return MaterialUiCompatibilityBridge(
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: router,
    );
  }
}
