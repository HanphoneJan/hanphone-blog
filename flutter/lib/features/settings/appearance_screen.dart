import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/settings/app_settings.dart';
import '../../core/settings/theme_preferences.dart';
import '../../data/repo/file_repository.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/liquid_glass.dart';

/// 外观：主题模式、主题色、配色风格、纯黑、动画、液态玻璃、字体、文本、背景。
class AppearanceScreen extends ConsumerStatefulWidget {
  const AppearanceScreen({super.key});

  @override
  ConsumerState<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends ConsumerState<AppearanceScreen> {
  static const int _maxBackgroundBytes = 10 * 1024 * 1024;

  double? _draggingBlur;
  double? _draftTextScale;

  ThemePreferences get _prefs => ref.read(appSettingsProvider).theme;

  @override
  void dispose() {
    draftTextScaleNotifier.value = null;
    draftBackgroundBlurNotifier.value = null;
    super.dispose();
  }

  Future<void> _validateImageBytes(List<int> bytes) async {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    try {
      final codec = await ui.instantiateImageCodec(data);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } catch (_) {
      throw const FormatException('invalid image');
    }
  }

  Future<void> _update(ThemePreferences Function(ThemePreferences) update) {
    return ref.read(appSettingsProvider.notifier).updateTheme(update);
  }

  Future<void> _pickFromAlbum() async {
    try {
      final picked = await pickImageFile();
      if (picked == null || !mounted) return;
      final length = await picked.length();
      if (!mounted) return;
      if (length > _maxBackgroundBytes) {
        _toast(context.tr('图片超过 10MB，请换一张'));
        return;
      }
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await _validateImageBytes(bytes);
      await _saveBackgroundBytes(bytes);
      if (mounted) _toast(context.tr('背景已更新'));
    } on FormatException {
      if (mounted) _toast(context.tr('不是有效的图片文件'));
    } catch (error) {
      if (mounted) _toast(context.tr('图片读取失败：{error}', {'error': error}));
    }
  }

  Future<void> _deleteBackgroundFiles({String? keepPath}) async {
    try {
      final dir = await appBackgroundDir();
      await for (final entity in dir.list()) {
        if (entity is File && entity.path != keepPath) {
          try {
            await entity.delete();
          } catch (_) {
            // 忽略单个删除失败
          }
        }
      }
    } catch (_) {
      // 忽略目录清理失败
    }
  }

  Future<void> _saveBackgroundBytes(List<int> bytes) async {
    final oldPath = ref.read(appSettingsProvider).backgroundPath;
    final target = await newAppBackgroundFile();
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
    await _deleteBackgroundFiles(keepPath: target.path);
    if (oldPath != null && oldPath.isNotEmpty) {
      try {
        await FileImage(File(oldPath)).evict();
      } catch (_) {
        // 忽略
      }
    }
    await ref.read(appSettingsProvider.notifier).setBackgroundPath(target.path);
  }

  Future<void> _clearBackground() async {
    final oldPath = ref.read(appSettingsProvider).backgroundPath;
    await _deleteBackgroundFiles();
    if (oldPath != null && oldPath.isNotEmpty) {
      try {
        await FileImage(File(oldPath)).evict();
      } catch (_) {
        // 忽略
      }
    }
    await ref.read(appSettingsProvider.notifier).setBackgroundPath(null);
    if (mounted) _toast(context.tr('已清除自定义背景'));
  }

  Future<String?> _downloadBackground(String input) async {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return L10n.tr('请输入 http:// 或 https:// 开头的图片地址');
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: const <String, Object>{'Accept': 'image/*'},
      ),
    );
    try {
      final response = await dio.get<ResponseBody>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      final body = response.data;
      if (body == null) return L10n.tr('下载失败：响应为空');
      final contentLength = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      if (contentLength != null && contentLength > _maxBackgroundBytes) {
        return L10n.tr('图片超过 10MB，请换一张');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in body.stream) {
        builder.add(chunk);
        if (builder.length > _maxBackgroundBytes) {
          return L10n.tr('图片超过 10MB，请换一张');
        }
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return L10n.tr('下载失败：响应为空');
      try {
        await _validateImageBytes(bytes);
      } catch (_) {
        return L10n.tr('不是有效的图片文件');
      }
      await _saveBackgroundBytes(bytes);
      return null;
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      return code == null
          ? L10n.tr('下载失败，请检查网络或图片地址')
          : L10n.tr('下载失败（HTTP {code}）', {'code': code});
    } catch (error) {
      return L10n.tr('下载失败：{error}', {'error': error});
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openUrlDialog() async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) =>
          _BackgroundUrlDialog(onDownload: _downloadBackground),
    );
    if (added == true && mounted) _toast(context.tr('背景已更新'));
  }

  Future<void> _pickColor() async {
    final initial = _prefs.seedColor;
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => _ColorPickerDialog(initial: initial),
    );
    if (color == null) return;
    final value = color.toARGB32();
    await _update(
      (theme) => value == ThemePreferences.defaultAccent
          ? theme.copyWith(clearAccent: true)
          : theme.copyWith(accent: value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final prefs = settings.theme;
    final blur = _draggingBlur ?? settings.backgroundBlur.toDouble();
    final textScale = _draftTextScale ?? prefs.textScale;
    final hasBackground = settings.hasBackground;
    final backgroundExists =
        hasBackground && File(settings.backgroundPath!).existsSync();
    final seed = prefs.seedColor;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('外观'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: <Widget>[
          ContentWidth(
            maxWidth: 820,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: <Widget>[
                _ThemePreview(prefs: prefs),
                _SectionCard(
                  title: context.tr('主题模式'),
                  child: RadioGroup<ThemeMode>(
                    groupValue: prefs.themeMode,
                    onChanged: (mode) {
                      if (mode != null) {
                        _update((theme) => theme.copyWith(themeMode: mode));
                      }
                    },
                    child: Column(
                      children: <Widget>[
                        _ThemeModeRow(
                          value: ThemeMode.system,
                          label: context.tr('跟随系统'),
                        ),
                        _ThemeModeRow(
                          value: ThemeMode.light,
                          label: context.tr('浅色'),
                        ),
                        _ThemeModeRow(
                          value: ThemeMode.dark,
                          label: context.tr('深色'),
                        ),
                      ],
                    ),
                  ),
                ),
                _SectionCard(
                  title: context.tr('主题色'),
                  // 固定占位，避免「恢复默认」出现/消失时标题行高度变化导致整页抖动
                  trailing: SizedBox(
                    width: 84,
                    height: 32,
                    child: IgnorePointer(
                      ignoring: prefs.accent == null,
                      child: AnimatedOpacity(
                        opacity: prefs.accent == null ? 0 : 1,
                        duration: const Duration(milliseconds: 150),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => _update(
                              (theme) => theme.copyWith(clearAccent: true),
                            ),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(context.tr('恢复默认')),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: <Widget>[
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _ColorDot(
                            color: Color(ThemePreferences.defaultAccent),
                            selected:
                                prefs.accent == null ||
                                prefs.accent == ThemePreferences.defaultAccent,
                            onTap: () => _update(
                              (theme) => theme.copyWith(clearAccent: true),
                            ),
                          ),
                          for (final color in _presetColors)
                            _ColorDot(
                              color: Color(color),
                              selected: prefs.accent == color,
                              onTap: () => _update(
                                (theme) => theme.copyWith(accent: color),
                              ),
                            ),
                          _AddColorDot(onTap: _pickColor),
                        ],
                      ),
                      Text(
                        seed.toARGB32() == ThemePreferences.defaultAccent
                            ? context.tr('当前使用品牌默认蓝色')
                            : context.tr('当前主色 #{hex}', {
                                'hex': seed
                                    .toARGB32()
                                    .toRadixString(16)
                                    .padLeft(8, '0')
                                    .substring(2)
                                    .toUpperCase(),
                              }),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _SectionCard(
                  title: context.tr('配色风格'),
                  child: _ChoiceWrap<AppColorStyle>(
                    values: AppColorStyle.values,
                    selected: prefs.colorStyle,
                    labelOf: (style) => switch (style) {
                      AppColorStyle.vivid => context.tr('鲜明'),
                      AppColorStyle.tinted => context.tr('带色'),
                      AppColorStyle.soft => context.tr('柔和'),
                      AppColorStyle.monochrome => context.tr('单色'),
                    },
                    onSelected: (style) =>
                        _update((theme) => theme.copyWith(colorStyle: style)),
                  ),
                ),
                _SectionCard(
                  title: context.tr('纯黑模式'),
                  subtitle: context.tr('仅在深色模式下生效'),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('深色背景压到纯黑')),
                    value: prefs.pureBlack,
                    onChanged: (value) =>
                        _update((theme) => theme.copyWith(pureBlack: value)),
                  ),
                ),
                _SectionCard(
                  title: context.tr('动画'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: <Widget>[
                      Text(
                        context.tr('Tab 切换'),
                        style: theme.textTheme.labelLarge,
                      ),
                      _ChoiceWrap<AppTabTransition>(
                        values: AppTabTransition.values,
                        selected: prefs.tabTransition,
                        labelOf: (value) => switch (value) {
                          AppTabTransition.none => context.tr('无'),
                          AppTabTransition.fade => context.tr('淡入'),
                          AppTabTransition.slide => context.tr('滑动'),
                        },
                        onSelected: (value) => _update(
                          (theme) => theme.copyWith(tabTransition: value),
                        ),
                      ),
                      Text(
                        context.tr('页面切换'),
                        style: theme.textTheme.labelLarge,
                      ),
                      _ChoiceWrap<AppPageTransition>(
                        values: AppPageTransition.values,
                        selected: prefs.pageTransition,
                        labelOf: (value) => switch (value) {
                          AppPageTransition.system => context.tr('跟随系统'),
                          AppPageTransition.fade => context.tr('淡入'),
                          AppPageTransition.slide => context.tr('滑动'),
                        },
                        onSelected: (value) => _update(
                          (theme) => theme.copyWith(pageTransition: value),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.tr('减少动画')),
                        subtitle: Text(context.tr('同时遵循系统“移除动画”设置')),
                        value: prefs.reduceMotion,
                        onChanged: (value) => _update(
                          (theme) => theme.copyWith(reduceMotion: value),
                        ),
                      ),
                    ],
                  ),
                ),
                _SectionCard(
                  title: context.tr('液态玻璃'),
                  subtitle: context.tr('毛玻璃 + 高光 + 玻璃边缘，作用在导航栏和侧栏'),
                  child: _ChoiceWrap<AppLiquidGlass>(
                    values: AppLiquidGlass.values,
                    selected: prefs.liquidGlass,
                    labelOf: (value) => switch (value) {
                      AppLiquidGlass.none => context.tr('关闭'),
                      AppLiquidGlass.standard => context.tr('标准'),
                      AppLiquidGlass.ultra => context.tr('强化'),
                    },
                    onSelected: (value) =>
                        _update((theme) => theme.copyWith(liquidGlass: value)),
                  ),
                ),
                _SectionCard(
                  title: context.tr('字体'),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      prefs.fontFamily ?? context.tr('系统默认'),
                      style: TextStyle(fontFamily: prefs.fontFamily),
                    ),
                    subtitle: Text(context.tr('选择系统字体或手动输入字体名称')),
                    trailing: const Icon(Icons.chevron_right_outlined),
                    onTap: () => context.push('/settings/font'),
                  ),
                ),
                _SectionCard(
                  title: context.tr('文本大小'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: <Widget>[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.tr('自定义文本缩放')),
                        subtitle: Text(
                          prefs.textScaleEnabled
                              ? '${(textScale * 100).round()}%'
                              : context.tr('跟随系统'),
                        ),
                        value: prefs.textScaleEnabled,
                        onChanged: (value) {
                          if (!value) {
                            draftTextScaleNotifier.value = null;
                            if (mounted) {
                              setState(() => _draftTextScale = null);
                            }
                          }
                          _update(
                            (theme) => theme.copyWith(textScaleEnabled: value),
                          );
                        },
                      ),
                      Slider(
                        min: ThemePreferences.minTextScale,
                        max: ThemePreferences.maxTextScale,
                        divisions: 12,
                        value: textScale,
                        label: '${(textScale * 100).round()}%',
                        onChanged: prefs.textScaleEnabled
                            ? (value) {
                                draftTextScaleNotifier.value = value;
                                setState(() => _draftTextScale = value);
                              }
                            : null,
                        onChangeEnd: prefs.textScaleEnabled
                            ? (value) async {
                                await _update(
                                  (theme) => theme.copyWith(textScale: value),
                                );
                                draftTextScaleNotifier.value = null;
                                if (mounted) {
                                  setState(() => _draftTextScale = null);
                                }
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
                _SectionCard(
                  title: context.tr('自定义背景'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: <Widget>[
                      Text(
                        hasBackground && !backgroundExists
                            ? context.tr('背景文件不存在（可能已被清理），请重新选择')
                            : hasBackground
                            ? context.tr('已启用（模糊 {blur}）', {
                                'blur': settings.backgroundBlur,
                              })
                            : context.tr('从相册选择，或从 URL 添加一张图片'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hasBackground && !backgroundExists
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          OutlinedButton(
                            onPressed: _pickFromAlbum,
                            child: Text(
                              hasBackground
                                  ? context.tr('更换')
                                  : context.tr('选择'),
                            ),
                          ),
                          TextButton(
                            onPressed: _openUrlDialog,
                            child: Text(context.tr('从 URL 添加')),
                          ),
                          if (hasBackground)
                            TextButton(
                              onPressed: _clearBackground,
                              child: Text(context.tr('清除')),
                            ),
                        ],
                      ),
                      Row(
                        spacing: 12,
                        children: <Widget>[
                          Text(
                            context.tr('模糊'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: blur,
                              max: AppSettings.maxBackgroundBlur.toDouble(),
                              onChanged: (value) {
                                draftBackgroundBlurNotifier.value = value;
                                setState(() => _draggingBlur = value);
                              },
                              onChangeEnd: (value) async {
                                await ref
                                    .read(appSettingsProvider.notifier)
                                    .setBackgroundBlur(value.round());
                                draftBackgroundBlurNotifier.value = null;
                                if (mounted) {
                                  setState(() => _draggingBlur = null);
                                }
                              },
                            ),
                          ),
                          Text(
                            '${blur.round()}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const List<int> _presetColors = <int>[
  0xFF7C3AED,
  0xFF0D9488,
  0xFF16A34A,
  0xFFEA580C,
  0xFFE11D48,
  0xFF475569,
  0xFFDB2777,
];

class _BackgroundUrlDialog extends StatefulWidget {
  const _BackgroundUrlDialog({required this.onDownload});

  final Future<String?> Function(String url) onDownload;

  @override
  State<_BackgroundUrlDialog> createState() => _BackgroundUrlDialogState();
}

class _BackgroundUrlDialogState extends State<_BackgroundUrlDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _downloading = false;
  String? _urlError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _urlError = null;
    });
    final error = await widget.onDownload(_controller.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _downloading = false;
        _urlError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_downloading,
      child: AlertDialog(
        title: Text(context.tr('从 URL 添加背景')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: <Widget>[
            TextField(
              controller: _controller,
              enabled: !_downloading,
              keyboardType: TextInputType.url,
              autocorrect: false,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.tr('图片地址'),
                hintText: 'https://example.com/background.jpg',
                errorText: _urlError,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            Text(
              context.tr('仅支持 http/https，图片不超过 10MB；下载成功后替换当前背景。'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _downloading
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(context.tr('取消')),
          ),
          TextButton(
            onPressed: _downloading ? null : _submit,
            child: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(context.tr('确定')),
          ),
        ],
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.prefs});

  final ThemePreferences prefs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = prefs.liquidGlass != AppLiquidGlass.none;
    return Container(
      height: 150,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 8,
              children: <Widget>[
                Text(
                  context.tr('主题预览'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  context.tr('这是正文文字的示例，主题色、字体与缩放会实时应用。'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Row(
                  spacing: 6,
                  children: <Widget>[
                    _PreviewChip(scheme.primary, context.tr('主色')),
                    _PreviewChip(scheme.secondary, context.tr('次色')),
                    if (glass) _PreviewChip(scheme.tertiary, context.tr('玻璃')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          LiquidGlassSurface(
            fallbackColor: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Icon(
              Icons.auto_awesome_outlined,
              color: glass ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewChip extends StatelessWidget {
  const _PreviewChip(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    );
  }
}

class _ChoiceWrap<T> extends StatelessWidget {
  const _ChoiceWrap({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final value in values)
          ChoiceChip(
            label: Text(labelOf(value)),
            selected: value == selected,
            onSelected: (_) => onSelected(value),
          ),
      ],
    );
  }
}

class _ThemeModeRow extends StatelessWidget {
  const _ThemeModeRow({required this.value, required this.label});

  final ThemeMode value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final group = RadioGroup.maybeOf<ThemeMode>(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      onTap: () => group?.onChanged(value),
      leading: Radio<ThemeMode>(value: value),
      title: Text(label),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: color.toARGB32().toRadixString(16),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 38,
          height: 38,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.onSurface
                  : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: selected
                ? Icon(
                    Icons.check_outlined,
                    size: 18,
                    color:
                        ThemeData.estimateBrightnessForColor(color) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _AddColorDot extends StatelessWidget {
  const _AddColorDot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.add_outlined, size: 20),
      ),
    );
  }
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({required this.initial});

  final Color initial;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return AlertDialog(
      title: Text(context.tr('选择主题色')),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: <Widget>[
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            _HsvSlider(
              label: context.tr('色相'),
              value: _hsv.hue,
              max: 360,
              onChanged: (value) => setState(() => _hsv = _hsv.withHue(value)),
            ),
            _HsvSlider(
              label: context.tr('饱和度'),
              value: _hsv.saturation,
              max: 1,
              onChanged: (value) =>
                  setState(() => _hsv = _hsv.withSaturation(value)),
            ),
            _HsvSlider(
              label: context.tr('亮度'),
              value: _hsv.value,
              max: 1,
              onChanged: (value) =>
                  setState(() => _hsv = _hsv.withValue(value)),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(L10n.tr('取消')),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(color),
          child: Text(L10n.tr('确定')),
        ),
      ],
    );
  }
}

class _HsvSlider extends StatelessWidget {
  const _HsvSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(width: 54, child: Text(label)),
        Expanded(
          child: Slider(
            min: 0,
            max: max,
            value: value.clamp(0, max),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(
            max <= 1 ? '${(value * 100).round()}' : '${value.round()}',
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}
