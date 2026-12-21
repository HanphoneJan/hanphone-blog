import 'dart:convert';
import 'dart:io';

import '../utils/log.dart';

/// 系统字体目录。
///
/// 桌面端尽量枚举真实字体（Linux fontconfig / Windows 注册表 / macOS
/// system_profiler）；Android/iOS 没有稳定枚举 API，退回候选列表。
/// 用户仍可手填字体 family 名称。
abstract final class FontCatalog {
  static List<String>? _cache;

  static const List<String> _fallback = <String>[
    'Noto Sans CJK SC',
    'Noto Serif CJK SC',
    'Source Han Sans SC',
    'Source Han Serif SC',
    'PingFang SC',
    'Microsoft YaHei',
    'SimSun',
    'Segoe UI',
    'DejaVu Sans',
    'JetBrains Mono',
    'Consolas',
    'Menlo',
    'monospace',
    'serif',
  ];

  // Android 没有稳定的字体枚举 API，Flutter 能直接解析的是系统通用 family；
  // 不要把桌面字体（PingFang/SimSun/Consolas…）列给手机用户，选了也只会静默回退。
  static const List<String> _androidFallback = <String>[
    'sans-serif',
    'sans-serif-condensed',
    'sans-serif-light',
    'sans-serif-medium',
    'serif',
    'serif-monospace',
    'monospace',
    'casual',
    'cursive',
  ];

  static const List<String> _iosFallback = <String>[
    'sans-serif',
    'serif',
    'monospace',
  ];

  static Future<List<String>> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final seed = Platform.isAndroid
        ? _androidFallback
        : Platform.isIOS
        ? _iosFallback
        : _fallback;
    final names = <String>{...seed};
    try {
      if (Platform.isLinux) {
        names.addAll(await _linuxFonts());
      } else if (Platform.isWindows) {
        names.addAll(await _windowsFonts());
      } else if (Platform.isMacOS) {
        names.addAll(await _macFonts());
      }
    } catch (error, stackTrace) {
      AppLog.w('load system fonts failed', error, stackTrace);
    }
    final result = names
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty && name.length <= 80)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return _cache = result;
  }

  static Future<List<String>> _linuxFonts() async {
    final result = await Process.run('fc-list', <String>[':', 'family']);
    if (result.exitCode != 0) return const <String>[];
    return (result.stdout as String)
        .split('\n')
        .expand((line) => line.split(','))
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
  }

  static Future<List<String>> _windowsFonts() async {
    final result = await Process.run('reg', <String>[
      'query',
      r'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
    ]);
    if (result.exitCode != 0) return const <String>[];
    final names = <String>[];
    final pattern = RegExp(r'^\s{4}(.+?)\s{2,}REG_SZ\s', multiLine: true);
    for (final match in pattern.allMatches(result.stdout as String)) {
      var name = match.group(1) ?? '';
      name = name
          .replaceAll(RegExp(r'\s*\((TrueType|OpenType|All res)\)\s*$'), '')
          .trim();
      if (name.isEmpty) continue;
      for (final part in name.split('&')) {
        final family = part.trim();
        if (family.isNotEmpty) names.add(family);
      }
    }
    return names;
  }

  static Future<List<String>> _macFonts() async {
    final result = await Process.run('system_profiler', <String>[
      'SPFontsDataType',
      '-json',
    ]);
    if (result.exitCode != 0) return const <String>[];
    try {
      final decoded = jsonDecode(result.stdout as String);
      final names = <String>[];
      if (decoded is Map && decoded['SPFontsDataType'] is List) {
        for (final family in decoded['SPFontsDataType'] as List) {
          if (family is! Map) continue;
          final typefaces = family['typefaces'];
          if (typefaces is List) {
            for (final face in typefaces) {
              if (face is Map) {
                final name = face['family'];
                if (name is String && name.isNotEmpty) names.add(name);
              }
            }
          }
        }
      }
      return names;
    } catch (_) {
      return const <String>[];
    }
  }
}
