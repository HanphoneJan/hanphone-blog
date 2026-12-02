import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/log.dart';
import 'theme_preferences.dart';

/// 本地设置：主题 / 启动检查更新 / 自定义背景（本地文件 + 模糊）。
///
/// 持久化到应用支持目录的 `settings/settings.json`（桌面与移动端共用一份实现，
/// 不依赖平台专有存储插件）。背景图始终是 App 私有目录里的本地文件，不上传。
@immutable
class AppSettings {
  const AppSettings({
    this.theme = const ThemePreferences(),
    this.locale,
    this.autoCheckUpdate = true,
    this.backgroundPath,
    this.backgroundBlur = defaultBackgroundBlur,
  });

  static const int defaultBackgroundBlur = 10;
  static const int maxBackgroundBlur = 25;

  /// 主题/动效/排版偏好；默认值保持原品牌色板。
  final ThemePreferences theme;

  /// null = 跟随系统；zh / en。
  final String? locale;
  final bool autoCheckUpdate;
  final String? backgroundPath;
  final int backgroundBlur;

  /// 与原生 Settings.kt 的字符串取值保持一致（system / light / dark）。
  ThemeMode get themeMode => theme.themeMode;

  String get themeModeValue => switch (theme.themeMode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };

  bool get hasBackground =>
      backgroundPath != null && backgroundPath!.trim().isNotEmpty;

  AppSettings copyWith({
    ThemePreferences? theme,
    ThemeMode? themeMode,
    String? locale,
    bool clearLocale = false,
    bool? autoCheckUpdate,
    String? backgroundPath,
    bool clearBackground = false,
    int? backgroundBlur,
  }) {
    return AppSettings(
      theme: themeMode == null
          ? (theme ?? this.theme)
          : this.theme.copyWith(themeMode: themeMode),
      locale: clearLocale ? null : (locale ?? this.locale),
      autoCheckUpdate: autoCheckUpdate ?? this.autoCheckUpdate,
      backgroundPath: clearBackground
          ? null
          : (backgroundPath ?? this.backgroundPath),
      backgroundBlur: backgroundBlur ?? this.backgroundBlur,
    );
  }

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final mode = json['themeMode'];
    final blur = json['backgroundBlur'];
    final path = json['backgroundPath'];
    final themeJson = json['theme'];
    final theme = themeJson is Map
        ? ThemePreferences.fromJson(Map<String, Object?>.from(themeJson))
        : ThemePreferences(
            themeMode: switch (mode) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
          );
    return AppSettings(
      theme: theme,
      locale: switch (json['locale']) {
        final String value when value.trim().isNotEmpty => value.trim(),
        _ => null,
      },
      autoCheckUpdate: json['autoCheckUpdate'] is bool
          ? json['autoCheckUpdate']! as bool
          : true,
      backgroundPath: path is String && path.trim().isNotEmpty ? path : null,
      backgroundBlur: blur is num
          ? blur.toInt().clamp(0, maxBackgroundBlur)
          : defaultBackgroundBlur,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    // 保留旧字段，方便回退旧版本；新字段以 theme 为准。
    'themeMode': themeModeValue,
    'theme': theme.toJson(),
    'locale': locale,
    'autoCheckUpdate': autoCheckUpdate,
    'backgroundPath': backgroundPath,
    'backgroundBlur': backgroundBlur,
  };
}

final NotifierProvider<AppSettingsController, AppSettings> appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettings> {
  static const String _fileName = 'settings.json';

  File? _file;

  @override
  AppSettings build() {
    // 磁盘是异步的：先给默认值，读到后再覆盖（主题会在首帧后立刻切换）。
    Future<void>.microtask(_load);
    return const AppSettings();
  }

  Future<File> _settingsFile() async {
    final cached = _file;
    if (cached != null) return cached;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/settings');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return _file = File('${dir.path}/$_fileName');
  }

  Future<void> _load() async {
    try {
      final file = await _settingsFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        state = AppSettings.fromJson(Map<String, Object?>.from(decoded));
      }
    } catch (error, stackTrace) {
      AppLog.w('settings load failed', error, stackTrace);
    }
  }

  Future<void> _persist() async {
    try {
      final file = await _settingsFile();
      await file.writeAsString(jsonEncode(state.toJson()), flush: true);
    } catch (error, stackTrace) {
      AppLog.w('settings save failed', error, stackTrace);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) return;
    state = state.copyWith(themeMode: mode);
    await _persist();
  }

  Future<void> setLocale(String? locale) async {
    if (state.locale == locale) return;
    state = state.copyWith(locale: locale, clearLocale: locale == null);
    await _persist();
  }

  Future<void> setTheme(ThemePreferences theme) async {
    if (state.theme == theme) return;
    state = state.copyWith(theme: theme);
    await _persist();
  }

  Future<void> updateTheme(ThemePreferences Function(ThemePreferences) update) {
    return setTheme(update(state.theme));
  }

  Future<void> setAutoCheckUpdate(bool value) async {
    if (state.autoCheckUpdate == value) return;
    state = state.copyWith(autoCheckUpdate: value);
    await _persist();
  }

  Future<void> setBackgroundBlur(int blur) async {
    final value = blur.clamp(0, AppSettings.maxBackgroundBlur);
    if (state.backgroundBlur == value) return;
    state = state.copyWith(backgroundBlur: value);
    await _persist();
  }

  /// 写入背景文件路径；传 null 表示清除（不删除文件，下次设置会覆盖）。
  Future<void> setBackgroundPath(String? path) async {
    if (state.backgroundPath == path) return;
    state = state.copyWith(backgroundPath: path, clearBackground: path == null);
    await _persist();
  }
}

/// 自定义背景在 App 私有目录里的固定落点（始终覆盖同一文件）。
Future<File> appBackgroundFile() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/background');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return File('${dir.path}/background.jpg');
}
