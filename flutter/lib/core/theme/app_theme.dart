import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../settings/theme_preferences.dart';
import 'app_radius.dart';

/// 与 Android / Web 对齐的设计 token。
///
/// 色值直接照搬 `android/.../ui/theme/Color.kt`（该文件又对齐 `web/.../globals.css`），
/// 不再用 `ColorScheme.fromSeed` 生成：种子算法会得到另一套 tonal 色板，
/// 同一份界面在原生与 Flutter 上会出现明显色差（尤其 primaryContainer / surfaceVariant）。
abstract final class AppTones {
  static const Color primary = Color(0xFF2563EB);
  static const Color recommend = Color(0xFFFBBF24);

  /// 三级文字（腾讯会议实测 #B0B6C3）：表单空值/占位、禁用态文字。
  /// M3 ColorScheme 没有对应角色；暗色取 #64748B（与原 outline 同量级）。
  static const Color lightTextTertiary = Color(0xFFB0B6C3);
  static const Color darkTextTertiary = Color(0xFF64748B);
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color darkBackground = Color(0xFF020617);
  static const Color darkSurface = Color(0xFF0F172A);

  static const List<String> fontFallback = <String>[
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'PingFang SC',
    'Microsoft YaHei',
  ];
}

abstract final class AppTheme {
  static final Map<String, ThemeData> _cache = <String, ThemeData>{};

  static ThemeData light() => _build(_lightScheme);

  static ThemeData dark() => _build(_darkScheme);

  /// 按用户偏好生成主题；默认偏好仍返回原来的固定色板。
  static ThemeData resolve(ThemePreferences prefs, Brightness brightness) {
    final key =
        '${brightness.name}|${prefs.accent}|${prefs.colorStyle.value}|${prefs.pureBlack}|${prefs.fontFamily}|${prefs.pageTransition.value}|${prefs.reduceMotion}';
    final cached = _cache[key];
    if (cached != null) return cached;
    final useBrandScheme =
        prefs.colorStyle == AppColorStyle.vivid &&
        (prefs.accent == null ||
            prefs.accent == ThemePreferences.defaultAccent);
    final scheme = useBrandScheme
        ? (brightness == Brightness.dark ? _darkScheme : _lightScheme)
        : _seededScheme(prefs, brightness);
    final theme = _build(
      prefs.pureBlack && brightness == Brightness.dark
          ? _pureBlack(scheme)
          : scheme,
      fontFamily: prefs.fontFamily,
      pageTransition: prefs.pageTransition,
      reduceMotion: prefs.reduceMotion,
    );
    _cache[key] = theme;
    return theme;
  }

  static ColorScheme _seededScheme(
    ThemePreferences prefs,
    Brightness brightness,
  ) {
    final variant = switch (prefs.colorStyle) {
      AppColorStyle.vivid => DynamicSchemeVariant.vibrant,
      AppColorStyle.tinted => DynamicSchemeVariant.fidelity,
      AppColorStyle.soft => DynamicSchemeVariant.neutral,
      AppColorStyle.monochrome => DynamicSchemeVariant.monochrome,
    };
    final base = brightness == Brightness.dark ? _darkScheme : _lightScheme;
    final seeded = ColorScheme.fromSeed(
      seedColor: prefs.seedColor,
      brightness: brightness,
      dynamicSchemeVariant: variant,
    );
    // Material 3 seeded scheme 会把种子色染到 surface/surfaceContainer/outline 上，
    // 导致换主题色后卡片底色不再是中性灰白。这里保留 seed 生成的强调色，
    // 中性背景/描边统一沿用品牌固定色板（与默认蓝色时的夜晚/白昼观感一致）。
    return seeded.copyWith(
      surface: base.surface,
      surfaceDim: base.surfaceDim,
      surfaceBright: base.surfaceBright,
      surfaceContainerLowest: base.surfaceContainerLowest,
      surfaceContainerLow: base.surfaceContainerLow,
      surfaceContainer: base.surfaceContainer,
      surfaceContainerHigh: base.surfaceContainerHigh,
      surfaceContainerHighest: base.surfaceContainerHighest,
      onSurface: base.onSurface,
      onSurfaceVariant: base.onSurfaceVariant,
      outline: base.outline,
      outlineVariant: base.outlineVariant,
      inverseSurface: base.inverseSurface,
      onInverseSurface: base.onInverseSurface,
      shadow: base.shadow,
      scrim: base.scrim,
      surfaceTint: Colors.transparent,
    );
  }

  static ColorScheme _pureBlack(ColorScheme scheme) {
    if (scheme.brightness != Brightness.dark) return scheme;
    return scheme.copyWith(
      // 页面底色压到纯黑，但卡片 surface 略抬一档，避免无边卡片和背景糊成一片
      surface: const Color(0xFF0E0E0E),
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF070707),
      surfaceContainer: const Color(0xFF0B0B0B),
      surfaceContainerHigh: const Color(0xFF151515),
      surfaceContainerHighest: const Color(0xFF202020),
    );
  }

  // ---- 白日（白画布 + 发丝边分卡）----
  //
  // 2026-12 改口径：页面纯白，卡片也纯白，两者靠 1dp #EBEBEB 描边分界，不用投影
  // （与 android/.../ui/theme/Color.kt 同口径）。上一版「灰画布 + 无描边白卡」实测
  // 首页纯白只占 43.7%、随笔 8.3%、文库 1.7%，整屏读起来偏灰；腾讯会议的内容页
  // （消息 93.4%、历史会议 94.6%）都是整页白 + 发丝线。
  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF0066FF),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFEDF2FF),
    onPrimaryContainer: Color(0xFF0052CC),
    secondary: Color(0xFF7B818F),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFF2F2F2),
    onSecondaryContainer: Color(0xFF000000),
    tertiary: Color(0xFF4E5461),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFEBEBEB),
    onTertiaryContainer: Color(0xFF000000),
    error: Color(0xFFEF4444),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFF7F1D1D),
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF000000),
    surfaceDim: Color(0xFFF2F2F2),
    surfaceBright: Color(0xFFFFFFFF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFFAFAFA),
    surfaceContainerHigh: Color(0xFFF2F2F2),
    surfaceContainerHighest: Color(0xFFEBEBEB),
    onSurfaceVariant: Color(0xFF7B818F),
    outline: Color(0xFFA8AEB8),
    outlineVariant: Color(0xFFEBEBEB),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF0F172A),
    onInverseSurface: Color(0xFFF1F5F9),
    inversePrimary: Color(0xFF93C5FD),
    surfaceTint: Colors.transparent,
  );

  // ---- 黑夜（对齐 web .dark）----
  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF3B82F6),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF1E293B),
    onPrimaryContainer: Color(0xFF93C5FD),
    secondary: Color(0xFF94A3B8),
    onSecondary: Color(0xFF0F172A),
    secondaryContainer: Color(0xFF1E293B),
    onSecondaryContainer: Color(0xFFE2E8F0),
    tertiary: Color(0xFFCBD5E1),
    onTertiary: Color(0xFF0F172A),
    tertiaryContainer: Color(0xFF334155),
    onTertiaryContainer: Color(0xFFE2E8F0),
    error: Color(0xFFEF4444),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFF7F1D1D),
    onErrorContainer: Color(0xFFFECACA),
    surface: Color(0xFF0F172A),
    onSurface: Color(0xFFF1F5F9),
    surfaceDim: Color(0xFF020617),
    surfaceBright: Color(0xFF1E293B),
    surfaceContainerLowest: Color(0xFF020617),
    surfaceContainerLow: Color(0xFF0B1324),
    surfaceContainer: Color(0xFF0F172A),
    surfaceContainerHigh: Color(0xFF1E293B),
    surfaceContainerHighest: Color(0xFF24324A),
    onSurfaceVariant: Color(0xFF94A3B8),
    outline: Color(0xFF475569),
    outlineVariant: Color(0xFF253A60),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFF1F5F9),
    onInverseSurface: Color(0xFF0F172A),
    inversePrimary: Color(0xFF1D4ED8),
    surfaceTint: Colors.transparent,
  );

  static ThemeData _build(
    ColorScheme scheme, {
    String? fontFamily,
    AppPageTransition pageTransition = AppPageTransition.system,
    bool reduceMotion = false,
  }) {
    // Android 原生 Compose 使用系统默认字体（FontFamily.Default → sans-serif），
    // Flutter 的 Material3 Typography 却固定挂到 Roboto + 我们旧的 Noto CJK fallback，
    // 导致中文字体与字重（Noto Regular 合成粗体）和原生不一致。
    // 未自定义字体时，Android 上改用系统 sans-serif，与原生对齐。
    final useAndroidSystemFont =
        fontFamily == null && defaultTargetPlatform == TargetPlatform.android;
    final effectiveFontFamily = useAndroidSystemFont
        ? 'sans-serif'
        : fontFamily;
    final effectiveFontFallback = useAndroidSystemFont
        ? null
        : AppTones.fontFallback;
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: effectiveFontFamily,
      fontFamilyFallback: effectiveFontFallback,
    );
    final textTheme = base.textTheme.copyWith(
      // 对齐 android/.../ui/theme/Type.kt
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontSize: 20,
        height: 28 / 20,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(
        fontSize: 16,
        height: 26 / 16,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 22 / 14,
      ),
      labelSmall: base.textTheme.labelSmall?.copyWith(
        fontSize: 11,
        height: 16 / 11,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surfaceContainerLowest,
      appBarTheme: AppBarThemeData(
        // 透明：页面自己决定底色（卡片页是灰画布，阅读页是白），顶栏跟着走，
        // 不用为两种页面各配一套 AppBar 主题
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // 原生 AppBackBar：44dp 行、返回按钮 40dp、标题 titleMedium（16sp, w600），无额外左边距
        toolbarHeight: 44,
        titleSpacing: 0,
        leadingWidth: 40,
        iconTheme: IconThemeData(size: 24, color: scheme.onSurface),
        actionsIconTheme: IconThemeData(size: 24, color: scheme.onSurface),
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 16,
          height: 24 / 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          fontFamily: effectiveFontFamily,
          fontFamilyFallback: effectiveFontFallback,
        ),
      ),
      dividerTheme: DividerThemeData(
        // 发丝线：不再叠 alpha，否则在 #EBEBEB 上再淡一档，列表分栏会看不见
        color: scheme.outlineVariant,
        thickness: 0.5,
        space: 1,
      ),
      cardTheme: CardThemeData(
        // 白画布上的白卡：边界靠 1dp #EBEBEB 发丝线，不用投影
        elevation: 0,
        shadowColor: scheme.shadow.withValues(alpha: 0.18),
        surfaceTintColor: Colors.transparent,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lg,
          // 白画布下靠发丝边与页面分界；深色保持原来的无描边
          side: scheme.brightness == Brightness.dark
              ? BorderSide.none
              : BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xl),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xlValue),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.md),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.md),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.md),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.24),
        selectionHandleColor: scheme.primary,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
          fontFamily: effectiveFontFamily,
          fontFamilyFallback: effectiveFontFallback,
        ),
      ),
      // 自定义页面转场只影响 MaterialPageRoute；GoRouter 默认使用 MaterialPage。
      pageTransitionsTheme: _pageTransitions(
        reduceMotion ? AppPageTransition.system : pageTransition,
      ),
    );
  }

  static PageTransitionsTheme _pageTransitions(AppPageTransition transition) {
    if (transition == AppPageTransition.system) {
      // 跟随系统：Android / 桌面用与原生 NavHost 一致的 200ms/150ms 纯淡入淡出；
      // iOS / macOS 保留 Cupertino 侧滑返回。
      return const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: _FadePageTransitionsBuilder(),
          TargetPlatform.fuchsia: _FadePageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: _FadePageTransitionsBuilder(),
          TargetPlatform.linux: _FadePageTransitionsBuilder(),
        },
      );
    }
    final builder = transition == AppPageTransition.fade
        ? const _FadePageTransitionsBuilder()
        : const _SlidePageTransitionsBuilder();
    return PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        for (final platform in TargetPlatform.values) platform: builder,
      },
    );
  }
}

/// 旧页面随新页面入场淡出：secondaryAnimation 0→1 时透明度 1→0，
/// 在前 75% 时长内完成（与原生 fadeOut 150ms / fadeIn 200ms 对齐）。
Animation<double> _outgoingOpacity(Animation<double> secondaryAnimation) {
  return ReverseAnimation(
    CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.75, curve: Curves.easeOut),
    ),
  );
}

/// 与原生 `AppNav.kt` 对齐：入场 200ms、退场 150ms，只做淡入淡出。
class _FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadePageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) return child;
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: FadeTransition(
        opacity: _outgoingOpacity(secondaryAnimation),
        child: child,
      ),
    );
  }
}

class _SlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _SlidePageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.06, 0),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: curved,
        child: FadeTransition(
          opacity: _outgoingOpacity(secondaryAnimation),
          child: child,
        ),
      ),
    );
  }
}
