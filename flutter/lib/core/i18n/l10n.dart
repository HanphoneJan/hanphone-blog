import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import 'translations_en.dart';

/// 轻量运行时翻译。
///
/// 以中文原文为 key，英文缺失时自动回退中文，便于按页面逐步迁移。
/// [L10nScope] 让 `context.tr` 建立依赖，切换语言时整棵页面树会重建；
/// 非 widget 层使用 [L10n.tr]（不会触发重建，适合错误文案/日志）。
abstract final class L10n {
  static String _locale = 'zh';

  static String get locale => _locale;
  static bool get isEnglish => _locale.startsWith('en');

  /// 仅用于非 widget 层（controller / 顶层函数）与首帧兜底。
  static void configure(String? locale) {
    final code = (locale == null || locale.trim().isEmpty)
        ? PlatformDispatcher.instance.locale.languageCode
        : locale.trim();
    _locale = code.toLowerCase();
  }

  static String tr(String zh, [Map<String, Object?> args = const {}]) {
    return translate(_locale, zh, args);
  }

  /// 按指定语言翻译；[locale] 为 null 时使用 [configure] 的值。
  static String translate(
    String? locale,
    String zh, [
    Map<String, Object?> args = const {},
  ]) {
    final code = (locale == null || locale.trim().isEmpty)
        ? _locale
        : locale.trim().toLowerCase();
    var text = code.startsWith('en') ? (enTranslations[zh] ?? zh) : zh;
    if (args.isEmpty) return text;
    for (final entry in args.entries) {
      text = text.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return text;
  }
}

/// 当前界面语言。`context.tr` 依赖它，切换语言时依赖方自动重建。
class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.locale, required super.child});

  /// 已解析的语言代码（如 zh / en）；null 表示跟随系统。
  final String? locale;

  @override
  bool updateShouldNotify(L10nScope oldWidget) => locale != oldWidget.locale;
}

extension L10nBuildContext on BuildContext {
  String tr(String zh, [Map<String, Object?> args = const {}]) {
    final scope = dependOnInheritedWidgetOfExactType<L10nScope>();
    return L10n.translate(scope?.locale, zh, args);
  }
}
