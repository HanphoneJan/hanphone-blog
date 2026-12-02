import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import 'translations_en.dart';

/// 轻量运行时翻译。
///
/// 以中文原文为 key，英文缺失时自动回退中文，便于按页面逐步迁移；
/// 新代码仍应优先使用 [BuildContext.tr]，非 widget 层使用 [L10n.tr]。
abstract final class L10n {
  static String _locale = 'zh';

  static String get locale => _locale;
  static bool get isEnglish => _locale.startsWith('en');

  static void configure(String? locale) {
    final code = (locale == null || locale.trim().isEmpty)
        ? PlatformDispatcher.instance.locale.languageCode
        : locale.trim();
    _locale = code.toLowerCase();
  }

  static String tr(String zh, [Map<String, Object?> args = const {}]) {
    var text = isEnglish ? (enTranslations[zh] ?? zh) : zh;
    if (args.isEmpty) return text;
    for (final entry in args.entries) {
      text = text.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return text;
  }
}

extension L10nBuildContext on BuildContext {
  String tr(String zh, [Map<String, Object?> args = const {}]) =>
      L10n.tr(zh, args);
}
