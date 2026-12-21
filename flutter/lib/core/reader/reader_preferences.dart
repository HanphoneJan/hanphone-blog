import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 文库阅读偏好（与 Web / Android 对齐：字号 / 行距 / 背景主题）
class ReaderPreferences {
  const ReaderPreferences({
    this.fontSize = defaultFontSize,
    this.lineHeight = defaultLineHeight,
    this.theme = 'auto',
  });

  static const int minFontSize = 13;
  static const int maxFontSize = 24;
  static const int defaultFontSize = 16;
  static const double defaultLineHeight = 1.75;

  final int fontSize;
  final double lineHeight;

  /// auto / light / sepia / dark
  final String theme;

  ReaderPreferences copyWith({
    int? fontSize,
    double? lineHeight,
    String? theme,
  }) {
    return ReaderPreferences(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      theme: theme ?? this.theme,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'theme': theme,
  };

  factory ReaderPreferences.fromJson(Map<String, dynamic> json) {
    final fs = json['fontSize'];
    final lh = json['lineHeight'];
    final theme = json['theme'];
    return ReaderPreferences(
      fontSize: fs is num
          ? fs.toInt().clamp(minFontSize, maxFontSize)
          : defaultFontSize,
      lineHeight: lh is num
          ? lh.toDouble().clamp(1.2, 2.4)
          : defaultLineHeight,
      theme: theme == 'light' || theme == 'sepia' || theme == 'dark'
          ? theme as String
          : 'auto',
    );
  }
}

Future<File> _settingsFile(String name) async {
  final dir = await getApplicationSupportDirectory();
  final settingsDir = Directory('${dir.path}/settings');
  if (!await settingsDir.exists()) {
    await settingsDir.create(recursive: true);
  }
  return File('${settingsDir.path}/$name');
}

Future<ReaderPreferences> loadReaderPreferences() async {
  try {
    final file = await _settingsFile('reader_prefs.json');
    if (!await file.exists()) return const ReaderPreferences();
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is Map<String, dynamic>) {
      return ReaderPreferences.fromJson(decoded);
    }
  } catch (_) {
    // 读取失败回退默认值
  }
  return const ReaderPreferences();
}

Future<void> saveReaderPreferences(ReaderPreferences prefs) async {
  try {
    final file = await _settingsFile('reader_prefs.json');
    await file.writeAsString(jsonEncode(prefs.toJson()), flush: true);
  } catch (_) {
    // 忽略存储异常
  }
}

/// 每篇文档的阅读进度（0-1），按 docId 持久化；写入做 400ms 防抖。
class DocProgressStore {
  static Map<String, double>? _cache;
  static Timer? _writeTimer;
  static Future<void> _writeChain = Future<void>.value();

  static Future<Map<String, double>> _load() async {
    if (_cache != null) return _cache!;
    final result = <String, double>{};
    try {
      final file = await _settingsFile('doc_progress.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is num) {
              result[entry.key.toString()] = value.toDouble().clamp(0, 1);
            }
          }
        }
      }
    } catch (_) {
      // ignore
    }
    _cache ??= result;
    return _cache!;
  }

  static Future<double> progress(String docId) async {
    final map = await _load();
    return (map[docId] ?? 0).clamp(0, 1);
  }

  static Future<void> save(String docId, double progress) async {
    if (docId.isEmpty) return;
    final map = await _load();
    map[docId] = progress.clamp(0, 1);
    _writeTimer?.cancel();
    _writeTimer = Timer(const Duration(milliseconds: 400), () {
      final snapshot = Map<String, double>.from(map);
      _writeChain = _writeChain.then((_) async {
        try {
          final file = await _settingsFile('doc_progress.json');
          await file.writeAsString(jsonEncode(snapshot), flush: true);
        } catch (_) {
          // ignore
        }
      });
    });
  }
}
