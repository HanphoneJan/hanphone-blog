import 'package:material_ui/material_ui.dart';

/// 主题色生成风格。默认 [vivid] 且不改色时仍使用品牌固定色板。
enum AppColorStyle { vivid, tinted, soft, monochrome }

/// 底部 Tab 切换动画。默认淡入，与原生 NavHost 的 200ms/150ms 交叉淡化一致。
enum AppTabTransition { none, fade, slide }

/// 页面 push 转场。
enum AppPageTransition { system, fade, slide }

/// 液态玻璃强度。
enum AppLiquidGlass { none, standard, ultra }

extension AppColorStyleValue on AppColorStyle {
  String get value => name;

  static AppColorStyle from(Object? value) => switch (value) {
    'tinted' => AppColorStyle.tinted,
    'soft' => AppColorStyle.soft,
    'monochrome' => AppColorStyle.monochrome,
    _ => AppColorStyle.vivid,
  };
}

extension AppTabTransitionValue on AppTabTransition {
  String get value => name;

  static AppTabTransition from(Object? value) => switch (value) {
    'none' => AppTabTransition.none,
    'slide' => AppTabTransition.slide,
    // 旧配置没有该字段时跟随新默认（淡入）
    _ => AppTabTransition.fade,
  };
}

extension AppPageTransitionValue on AppPageTransition {
  String get value => name;

  static AppPageTransition from(Object? value) => switch (value) {
    'fade' => AppPageTransition.fade,
    'slide' => AppPageTransition.slide,
    _ => AppPageTransition.system,
  };
}

extension AppLiquidGlassValue on AppLiquidGlass {
  String get value => name;

  static AppLiquidGlass from(Object? value) => switch (value) {
    'standard' => AppLiquidGlass.standard,
    'ultra' => AppLiquidGlass.ultra,
    _ => AppLiquidGlass.none,
  };
}

/// 主题/动效/排版偏好。全部默认值时保持原有 light/dark 品牌色板。
@immutable
class ThemePreferences {
  const ThemePreferences({
    this.themeMode = ThemeMode.system,
    this.accent,
    this.colorStyle = AppColorStyle.vivid,
    this.pureBlack = false,
    this.tabTransition = AppTabTransition.fade,
    this.pageTransition = AppPageTransition.system,
    this.reduceMotion = false,
    this.liquidGlass = AppLiquidGlass.none,
    this.fontFamily,
    this.textScaleEnabled = false,
    this.textScale = 1.0,
  });

  /// 品牌默认主色，与浅色固定色板的 primary (#0066FF) 保持一致。
  static const int defaultAccent = 0xFF0066FF;
  static const double minTextScale = 0.8;
  static const double maxTextScale = 1.4;

  final ThemeMode themeMode;

  /// ARGB；null 表示品牌默认 #2563EB。
  final int? accent;
  final AppColorStyle colorStyle;
  final bool pureBlack;
  final AppTabTransition tabTransition;
  final AppPageTransition pageTransition;
  final bool reduceMotion;
  final AppLiquidGlass liquidGlass;
  final String? fontFamily;
  final bool textScaleEnabled;
  final double textScale;

  Color get seedColor => Color(accent ?? defaultAccent);

  bool get isDefault =>
      themeMode == ThemeMode.system &&
      accent == null &&
      colorStyle == AppColorStyle.vivid &&
      !pureBlack &&
      tabTransition == AppTabTransition.fade &&
      pageTransition == AppPageTransition.system &&
      !reduceMotion &&
      liquidGlass == AppLiquidGlass.none &&
      fontFamily == null &&
      !textScaleEnabled &&
      textScale == 1.0;

  ThemePreferences copyWith({
    ThemeMode? themeMode,
    int? accent,
    bool clearAccent = false,
    AppColorStyle? colorStyle,
    bool? pureBlack,
    AppTabTransition? tabTransition,
    AppPageTransition? pageTransition,
    bool? reduceMotion,
    AppLiquidGlass? liquidGlass,
    String? fontFamily,
    bool clearFontFamily = false,
    bool? textScaleEnabled,
    double? textScale,
  }) {
    return ThemePreferences(
      themeMode: themeMode ?? this.themeMode,
      accent: clearAccent ? null : (accent ?? this.accent),
      colorStyle: colorStyle ?? this.colorStyle,
      pureBlack: pureBlack ?? this.pureBlack,
      tabTransition: tabTransition ?? this.tabTransition,
      pageTransition: pageTransition ?? this.pageTransition,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      liquidGlass: liquidGlass ?? this.liquidGlass,
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
      textScaleEnabled: textScaleEnabled ?? this.textScaleEnabled,
      textScale: (textScale ?? this.textScale).clamp(
        minTextScale,
        maxTextScale,
      ),
    );
  }

  factory ThemePreferences.fromJson(Map<String, Object?> json) {
    final mode = json['themeMode'];
    final accent = json['accent'];
    final scale = json['textScale'];
    return ThemePreferences(
      themeMode: switch (mode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      accent: accent is num && accent.toInt() != defaultAccent
          ? accent.toInt()
          : null,
      colorStyle: AppColorStyleValue.from(json['colorStyle']),
      pureBlack: json['pureBlack'] == true,
      tabTransition: AppTabTransitionValue.from(json['tabTransition']),
      pageTransition: AppPageTransitionValue.from(json['pageTransition']),
      reduceMotion: json['reduceMotion'] == true,
      liquidGlass: AppLiquidGlassValue.from(json['liquidGlass']),
      fontFamily: switch (json['fontFamily']) {
        final String value when value.trim().isNotEmpty => value.trim(),
        _ => null,
      },
      textScaleEnabled: json['textScaleEnabled'] == true,
      textScale: scale is num
          ? scale.toDouble().clamp(minTextScale, maxTextScale)
          : 1.0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ThemePreferences &&
        other.themeMode == themeMode &&
        other.accent == accent &&
        other.colorStyle == colorStyle &&
        other.pureBlack == pureBlack &&
        other.tabTransition == tabTransition &&
        other.pageTransition == pageTransition &&
        other.reduceMotion == reduceMotion &&
        other.liquidGlass == liquidGlass &&
        other.fontFamily == fontFamily &&
        other.textScaleEnabled == textScaleEnabled &&
        other.textScale == textScale;
  }

  @override
  int get hashCode => Object.hash(
    themeMode,
    accent,
    colorStyle,
    pureBlack,
    tabTransition,
    pageTransition,
    reduceMotion,
    liquidGlass,
    fontFamily,
    textScaleEnabled,
    textScale,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'themeMode': switch (themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    },
    'accent': accent,
    'colorStyle': colorStyle.value,
    'pureBlack': pureBlack,
    'tabTransition': tabTransition.value,
    'pageTransition': pageTransition.value,
    'reduceMotion': reduceMotion,
    'liquidGlass': liquidGlass.value,
    'fontFamily': fontFamily,
    'textScaleEnabled': textScaleEnabled,
    'textScale': textScale,
  };
}
