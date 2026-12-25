import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show WindowCaption, DragToResizeArea, kWindowCaptionHeight;

import '../core/config.dart';
import '../core/settings/app_settings.dart';
import '../core/theme/app_theme.dart';
import '../core/auth/auth_controller.dart';
import '../core/i18n/l10n.dart';
import '../core/auth/oauth_service.dart';
import '../core/platform/tray_service.dart';
import '../data/chat/chat_socket.dart';
import '../features/call/call_overlay.dart';
import '../ui/components/app_skeleton.dart';
import '../ui/components/liquid_glass.dart';
import 'router.dart';
import 'startup_update_checker.dart';

class HanphoneBlogApp extends ConsumerWidget {
  const HanphoneBlogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(appSettingsProvider);
    final themePrefs = settings.theme;
    L10n.configure(settings.locale);
    // 自定义背景：App 私有目录里的本地文件（主题 / 背景设置见 AppearanceScreen）。
    final backgroundPath = settings.backgroundPath;
    final background = backgroundPath == null || backgroundPath.isEmpty
        ? null
        : File(backgroundPath);

    // 冷启动时也要接住 OAuth 回跳。
    ref.watch(oauthServiceProvider);
    ref.watch(trayServiceProvider);
    ref.listen(appSettingsProvider.select((value) => value.locale), (
      previous,
      next,
    ) {
      unawaited(ref.read(trayServiceProvider).refreshMenu());
    });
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
    return StartupUpdateChecker(
      router: router,
      child: MaterialApp.router(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.resolve(themePrefs, Brightness.light),
        darkTheme: AppTheme.resolve(themePrefs, Brightness.dark),
        themeMode: themePrefs.themeMode,
        // 与原生一致：切浅色/深色直接生效，不做全树 250ms 换色（大页面会掉帧）
        themeAnimationDuration: const Duration(milliseconds: 120),
        themeAnimationCurve: Curves.easeOut,
        locale: settings.locale == null ? null : Locale(settings.locale!),
        supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, child) {
          return ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              draftTextScaleNotifier,
              draftBackgroundBlurNotifier,
            ]),
            builder: (context, _) {
          final effectiveTextScale =
              draftTextScaleNotifier.value ?? themePrefs.textScale;
          final effectiveBlur =
              draftBackgroundBlurNotifier.value ??
              settings.backgroundBlur.toDouble();
          final effectiveLocale =
              settings.locale ??
              Localizations.maybeLocaleOf(context)?.languageCode;
          L10n.configure(effectiveLocale);
          // gpt_markdown / 其他仍依赖 package:flutter/material.dart 的包需要旧版
          // Theme 与 MaterialLocalizations；material_ui 提供官方桥接。
          // ignore: deprecated_member_use
          Widget content = MaterialUiCompatibilityBridge(
            child: child ?? const SizedBox.shrink(),
          );
          // 让 context.tr 依赖当前语言，切换语言时整个页面树可即时重建。
          content = L10nScope(locale: effectiveLocale, child: content);
          var media = MediaQuery.of(context);
          if (themePrefs.textScaleEnabled) {
            media = media.copyWith(
              textScaler: TextScaler.linear(effectiveTextScale),
            );
          }
          if (themePrefs.reduceMotion) {
            media = media.copyWith(disableAnimations: true);
          }
          content = MediaQuery(
            data: media,
            child: LiquidGlassScope(
              mode: themePrefs.liquidGlass,
              child: SkeletonPulseScope(child: content),
            ),
          );
          final theme = Theme.of(context);
          // 桌面端统一使用自绘标题栏：不再显示 16px 小图标，只保留标题和窗口按钮。
          // 原生标题栏图标在这个尺寸必然模糊，按“模糊就不展示”的约定直接去掉。
          if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
            content = DragToResizeArea(
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: kWindowCaptionHeight,
                    child: WindowCaption(
                      brightness: theme.brightness,
                      backgroundColor: theme.colorScheme.surfaceContainerLowest,
                      title: Text(L10n.tr(AppConfig.appName)),
                    ),
                  ),
                  Expanded(child: content),
                ],
              ),
            );
          }
          final backgroundFile = background;
          Widget attachCallOverlay(Widget app) => Stack(
            fit: StackFit.expand,
            children: <Widget>[
              app,
              // 全局来电/通话层，带 L10nScope 让文案跟随当前语言
              L10nScope(locale: effectiveLocale, child: const CallOverlay()),
            ],
          );
          // 没有背景（或文件已被清理）时保持原样，不动任何页面的底色。
          if (backgroundFile == null || !backgroundFile.existsSync()) {
            return attachCallOverlay(content);
          }
          final blur = effectiveBlur;
          // 有背景时把 Scaffold / AppBar 底色让出来，背景层才可见（原生同样是透明容器 +
          // 卡片保持 surface 色）。图片加载失败时底下仍是主题底色，不会变黑屏。
          final layered = Theme(
            data: theme.copyWith(
              scaffoldBackgroundColor: Colors.transparent,
              appBarTheme: theme.appBarTheme.copyWith(
                backgroundColor: Colors.transparent,
              ),
            ),
            child: content,
          );
          // 轻微放大再模糊：避免 blur 在图片边缘采样到透明，屏幕四周出现浅色描边。
          final image = Transform.scale(
            scale: 1.15,
            child: Image.file(
              backgroundFile,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.shrink(),
            ),
          );
          return attachCallOverlay(
            Stack(
              fit: StackFit.expand,
              alignment: Alignment.topLeft,
              children: <Widget>[
                ColoredBox(color: theme.scaffoldBackgroundColor),
                if (blur > 0)
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: blur,
                      sigmaY: blur,
                    ),
                    child: image,
                  )
                else
                  image,
                // 遮罩：让前景文字/卡片保持可读（与原生一致的 0.22 黑）。
                ColoredBox(color: Colors.black.withValues(alpha: 0.22)),
                layered,
              ],
            ),
          );
            },
          );
        },
        routerConfig: router,
      ),
    );
  }
}
