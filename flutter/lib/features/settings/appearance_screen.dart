import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/app_settings.dart';
import '../../data/repo/file_repository.dart';
import '../../ui/components/content_width.dart';

/// 外观设置：主题（跟随系统 / 白日 / 黑夜）+ 自定义背景与模糊。
///
/// 对齐原生 `AppearanceScreen.kt`：AppBackBar 44、Card、页面 padding 16 / 间距 20。
/// 背景图始终保存到 App 私有目录（相册选图或从 URL 下载后覆盖同一文件），不上传。
class AppearanceScreen extends ConsumerStatefulWidget {
  const AppearanceScreen({super.key});

  @override
  ConsumerState<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends ConsumerState<AppearanceScreen> {
  static const int _maxBackgroundBytes = 10 * 1024 * 1024;

  double? _draggingBlur;

  Future<void> _setTheme(ThemeMode mode) async {
    await ref.read(appSettingsProvider.notifier).setThemeMode(mode);
  }

  Future<void> _pickFromAlbum() async {
    try {
      final picked = await pickImageFile();
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > _maxBackgroundBytes) {
        _toast('图片超过 10MB，请换一张');
        return;
      }
      await _saveBackgroundBytes(bytes);
      if (mounted) _toast('背景已更新');
    } catch (error) {
      if (mounted) _toast('图片读取失败：$error');
    }
  }

  Future<void> _saveBackgroundBytes(List<int> bytes) async {
    final target = await appBackgroundFile();
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) await target.delete();
    await tmp.rename(target.path);
    await ref.read(appSettingsProvider.notifier).setBackgroundPath(target.path);
  }

  Future<void> _clearBackground() async {
    await ref.read(appSettingsProvider.notifier).setBackgroundPath(null);
    if (mounted) _toast('已清除自定义背景');
  }

  /// 下载远程背景并写入私有目录；返回 null 表示成功，否则为错误文案。
  Future<String?> _downloadBackground(String input) async {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return '请输入 http:// 或 https:// 开头的图片地址';
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: const <String, Object>{'Accept': 'image/*'},
      ),
    );
    try {
      final response = await dio.get<List<int>>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      final bytes = response.data ?? const <int>[];
      if (bytes.isEmpty) return '下载失败：响应为空';
      if (bytes.length > _maxBackgroundBytes) return '图片超过 10MB，请换一张';
      await _saveBackgroundBytes(bytes);
      return null;
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      return code == null ? '下载失败，请检查网络或图片地址' : '下载失败（HTTP $code）';
    } catch (error) {
      return '下载失败：$error';
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openUrlDialog() async {
    final controller = TextEditingController();
    var downloading = false;
    String? urlError;
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: !downloading,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: const Text('从 URL 添加背景'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: <Widget>[
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: '图片地址',
                    hintText: 'https://example.com/background.jpg',
                    errorText: urlError,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                Text(
                  '仅支持 http/https，图片不超过 10MB；下载成功后替换当前背景。',
                  style: Theme.of(dialogContext).textTheme.labelSmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.outline,
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: downloading
                    ? null
                    : () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: downloading
                    ? null
                    : () async {
                        setDialogState(() {
                          downloading = true;
                          urlError = null;
                        });
                        final error = await _downloadBackground(
                          controller.text,
                        );
                        if (!dialogContext.mounted) return;
                        if (error == null) {
                          Navigator.of(dialogContext).pop(true);
                        } else {
                          setDialogState(() {
                            downloading = false;
                            urlError = error;
                          });
                        }
                      },
                child: downloading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('确定'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (added == true && mounted) _toast('背景已更新');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final blur = _draggingBlur ?? settings.backgroundBlur.toDouble();
    final hasBackground = settings.hasBackground;
    final backgroundExists =
        hasBackground && File(settings.backgroundPath!).existsSync();

    return Scaffold(
      appBar: AppBar(title: const Text('外观')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: <Widget>[
          ContentWidth(
            maxWidth: 760,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: <Widget>[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _SectionLabel('主题'),
                        RadioGroup<ThemeMode>(
                          groupValue: settings.themeMode,
                          onChanged: (mode) {
                            if (mode != null) _setTheme(mode);
                          },
                          child: const Column(
                            children: <Widget>[
                              _ThemeRow(value: ThemeMode.system, label: '跟随系统'),
                              _ThemeRow(
                                value: ThemeMode.light,
                                label: '白日（浅色）',
                              ),
                              _ThemeRow(value: ThemeMode.dark, label: '黑夜（深色）'),
                            ],
                          ),
                        ),
                        Divider(
                          height: 17,
                          thickness: 0.5,
                          indent: 16,
                          endIndent: 16,
                          color: scheme.outline.withValues(alpha: 0.15),
                        ),
                        _SectionLabel('自定义背景'),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: <Widget>[
                              Text(
                                hasBackground && !backgroundExists
                                    ? '背景文件不存在（可能已被清理），请重新选择'
                                    : hasBackground
                                    ? '已启用（模糊 ${settings.backgroundBlur}）'
                                    : '从相册选择，或从 URL 添加一张图片',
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
                                    child: Text(hasBackground ? '更换' : '选择'),
                                  ),
                                  TextButton(
                                    onPressed: _openUrlDialog,
                                    child: const Text('从 URL 添加'),
                                  ),
                                  if (hasBackground)
                                    TextButton(
                                      onPressed: _clearBackground,
                                      child: const Text('清除'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            spacing: 12,
                            children: <Widget>[
                              Text(
                                '模糊',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: blur,
                                  max: AppSettings.maxBackgroundBlur.toDouble(),
                                  onChanged: (value) {
                                    setState(() => _draggingBlur = value);
                                  },
                                  onChangeEnd: (value) async {
                                    await ref
                                        .read(appSettingsProvider.notifier)
                                        .setBackgroundBlur(value.round());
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
                        ),
                      ],
                    ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.value, required this.label});

  final ThemeMode value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final group = RadioGroup.maybeOf<ThemeMode>(context);
    return InkWell(
      onTap: () => group?.onChanged(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: <Widget>[
            Radio<ThemeMode>(value: value),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
            ),
          ],
        ),
      ),
    );
  }
}
