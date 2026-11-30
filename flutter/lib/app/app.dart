import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/theme/app_theme.dart';
import '../core/auth/oauth_service.dart';
import 'router.dart';

class HanphoneBlogApp extends ConsumerWidget {
  const HanphoneBlogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // 冷启动时也要接住 OAuth 回跳。
    ref.watch(oauthServiceProvider);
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
