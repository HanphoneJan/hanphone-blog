import 'package:material_ui/material_ui.dart';

/// 与 Android / Web 对齐的设计 token：只有 Light / Dark 两套主题。
abstract final class AppTones {
  static const Color primary = Color(0xFF2C7BE5);
  static const Color recommend = Color(0xFFFBBF24);
  static const Color lightBackground = Color(0xFFF2F6FB);
  static const Color darkBackground = Color(0xFF0F141B);
  static const Color darkSurface = Color(0xFF161C24);

  static const List<String> fontFallback = <String>[
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'PingFang SC',
    'Microsoft YaHei',
  ];
}

abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background =
        isDark ? AppTones.darkBackground : AppTones.lightBackground;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppTones.primary,
      brightness: brightness,
    ).copyWith(
      primary: AppTones.primary,
      surface: isDark ? AppTones.darkSurface : Colors.white,
    );

    final base = ThemeData(
      colorScheme: scheme,
      fontFamilyFallback: AppTones.fontFallback,
    );

    return base.copyWith(
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.55),
        thickness: 0.5,
        space: 1,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppTones.primary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppTones.primary,
        selectionColor: AppTones.primary.withValues(alpha: 0.24),
        selectionHandleColor: AppTones.primary,
      ),
    );
  }
}
