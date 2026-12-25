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
    final baseTheme = theme ?? this.theme;
    return AppSettings(
      theme: themeMode == null
          ? baseTheme
          : baseTheme.copyWith(themeMode: themeMode),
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
    final legacyMode = switch (mode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final theme = themeJson is Map
        ? (() {
            final map = Map<String, Object?>.from(themeJson);
            var parsed = ThemePreferences.fromJson(map);
            if (!map.containsKey('themeMode')) {
              parsed = parsed.copyWith(themeMode: legacyMode);
            }
            // 旧版默认 tabTransition=none 会随任意设置保存落盘；一次性迁移成新默认淡入，
            // 之后用户再主动选「无」会连同标记一起落盘，不再改回。
            if (json['tabTransitionMigrated'] != true &&
                parsed.tabTransition == AppTabTransition.none) {
              parsed = parsed.copyWith(tabTransition: AppTabTransition.fade);
            }
            return parsed;
          })()
        : ThemePreferences(themeMode: legacyMode);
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
    'tabTransitionMigrated': true,
  };
}

final NotifierProvider<AppSettingsController, AppSettings> appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettings> {
  static const String _fileName = 'settings.json';

  File? _file;
  bool _loaded = false;
  bool _dirtyBeforeLoad = false;
  Future<void> _writeChain = Future<void>.value();

  void _markDirty() {
    if (!_loaded) _dirtyBeforeLoad = true;
  }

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
      if (decoded is Map && !_dirtyBeforeLoad) {
        state = AppSettings.fromJson(Map<String, Object?>.from(decoded));
      }
    } catch (error, stackTrace) {
      AppLog.w('settings load failed', error, stackTrace);
    } finally {
      _loaded = true;
    }
  }

  Future<void> _persist() async {
    final snapshot = jsonEncode(state.toJson());
    _writeChain = _writeChain.then((_) async {
      try {
        final file = await _settingsFile();
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(snapshot, flush: true);
        if (await file.exists()) await file.delete();
        await tmp.rename(file.path);
      } catch (error, stackTrace) {
        AppLog.w('settings save failed', error, stackTrace);
      }
    });
    await _writeChain;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) return;
    _markDirty();
    state = state.copyWith(themeMode: mode);
    await _persist();
  }

  Future<void> setLocale(String? locale) async {
    if (state.locale == locale) return;
    _markDirty();
    state = state.copyWith(locale: locale, clearLocale: locale == null);
    await _persist();
  }

  Future<void> setTheme(ThemePreferences theme) async {
    if (state.theme == theme) return;
    _markDirty();
    state = state.copyWith(theme: theme);
    await _persist();
  }

  Future<void> updateTheme(ThemePreferences Function(ThemePreferences) update) {
    return setTheme(update(state.theme));
  }

  Future<void> setAutoCheckUpdate(bool value) async {
    if (state.autoCheckUpdate == value) return;
    _markDirty();
    state = state.copyWith(autoCheckUpdate: value);
    await _persist();
  }

  Future<void> setBackgroundBlur(int blur) async {
    final value = blur.clamp(0, AppSettings.maxBackgroundBlur);
    if (state.backgroundBlur == value) return;
    _markDirty();
    state = state.copyWith(backgroundBlur: value);
    await _persist();
  }

  /// 写入背景文件路径；传 null 表示清除（不删除文件，下次设置会覆盖）。
  Future<void> setBackgroundPath(String? path) async {
    if (state.backgroundPath == path) return;
    _markDirty();
    state = state.copyWith(backgroundPath: path, clearBackground: path == null);
    await _persist();
  }
}

/// 自定义背景在 App 私有目录里的固定落点（兼容旧版单文件路径）。
Future<File> appBackgroundFile() async {
  final dir = await appBackgroundDir();
  return File('${dir.path}/background.jpg');
}

Future<Directory> appBackgroundDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/background');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// 每次更换背景使用唯一文件名，避免 FileImage 按路径缓存导致换图不刷新。
Future<File> newAppBackgroundFile() async {
  final dir = await appBackgroundDir();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  return File('${dir.path}/background-$stamp.jpg');
}

/// 阅读页/外观页拖动中的临时预览值（不改 Provider，也不落盘）。
final ValueNotifier<double?> draftTextScaleNotifier = ValueNotifier<double?>(null);
final ValueNotifier<double?> draftBackgroundBlurNotifier = ValueNotifier<double?>(
  null,
);
