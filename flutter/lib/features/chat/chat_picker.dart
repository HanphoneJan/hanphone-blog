import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/i18n/l10n.dart';
import '../../data/repo/chat_file_repository.dart';

class GalleryImageItem {
  const GalleryImageItem({
    required this.uri,
    required this.thumbPath,
    required this.name,
    required this.size,
    required this.date,
  });

  final String uri;
  final String thumbPath;
  final String name;
  final int size;
  final int date;

  factory GalleryImageItem.fromMap(Map<String, dynamic> map) {
    return GalleryImageItem(
      uri: map['uri'] as String? ?? '',
      thumbPath: map['thumbPath'] as String? ?? '',
      name: map['name'] as String? ?? '',
      size: (map['size'] as num?)?.toInt() ?? 0,
      date: (map['date'] as num?)?.toInt() ?? 0,
    );
  }
}

class LocalFileItem {
  const LocalFileItem({
    required this.uri,
    required this.name,
    required this.mime,
    required this.size,
    required this.date,
  });

  final String uri;
  final String name;
  final String mime;
  final int size;
  final int date;

  factory LocalFileItem.fromMap(Map<String, dynamic> map) {
    return LocalFileItem(
      uri: map['uri'] as String? ?? '',
      name: map['name'] as String? ?? '',
      mime: map['mime'] as String? ?? '',
      size: (map['size'] as num?)?.toInt() ?? 0,
      date: (map['date'] as num?)?.toInt() ?? 0,
    );
  }
}

class GalleryPick {
  const GalleryPick.image(this.image) : fallback = false;
  const GalleryPick.fallback() : image = null, fallback = true;

  final GalleryImageItem? image;
  final bool fallback;
}

class FilePick {
  const FilePick.item(this.file) : browseAll = false;
  const FilePick.browseAll() : file = null, browseAll = true;

  final LocalFileItem? file;
  final bool browseAll;
}

/// 原生 MediaStore 桥：列相册图片/最近文件、复制 content URI 到缓存。
class ChatMediaChannel {
  static const MethodChannel _channel = MethodChannel('hanphone/media');

  static List<Map<String, dynamic>> _asMaps(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  static Future<List<GalleryImageItem>> listImages() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('listImages');
      return _asMaps(raw).map(GalleryImageItem.fromMap).toList();
    } on MissingPluginException {
      return const <GalleryImageItem>[];
    }
  }

  static Future<List<LocalFileItem>> listFiles() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('listFiles');
      return _asMaps(raw).map(LocalFileItem.fromMap).toList();
    } on MissingPluginException {
      return const <LocalFileItem>[];
    }
  }

  static Future<XFile?> copyUri(
    String uri, {
    String? name,
    String? mime,
  }) async {
    final raw = await _channel.invokeMethod<dynamic>(
      'copyUri',
      <String, Object?>{'uri': uri, 'name': name, 'mime': mime},
    );
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final path = map['path'] as String? ?? '';
    if (path.isEmpty) return null;
    return XFile(
      path,
      name: map['name'] as String? ?? name,
      mimeType: map['mime'] as String? ?? mime,
    );
  }

  static Future<XFile?> capturePhoto() async {
    final raw = await _channel.invokeMethod<dynamic>('capturePhoto');
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final path = map['path'] as String? ?? '';
    if (path.isEmpty) return null;
    return XFile(
      path,
      name: map['name'] as String?,
      mimeType: map['mime'] as String? ?? 'image/jpeg',
    );
  }

  static Future<String?> pickSystemImage() async {
    final raw = await _channel.invokeMethod<dynamic>('pickSystemImage');
    if (raw is! Map) return null;
    final uri = Map<String, dynamic>.from(raw)['uri'] as String?;
    return (uri == null || uri.isEmpty) ? null : uri;
  }

  static Future<bool> canManageAllFiles() async {
    try {
      return await _channel.invokeMethod<bool>('canManageAllFiles') ?? false;
    } on MissingPluginException {
      return true;
    }
  }

  static Future<bool> requestAllFilesAccess() async {
    try {
      return await _channel.invokeMethod<bool>('requestAllFilesAccess') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }
}

Future<void> showAttachmentSourceSheet(
  BuildContext context, {
  required VoidCallback onGallery,
  required VoidCallback onCamera,
  required VoidCallback onFile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      Widget item(IconData icon, String label, VoidCallback action) {
        return Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Navigator.of(sheetContext).pop();
              action();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 28, color: scheme.onSurface),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    style: Theme.of(sheetContext).textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 14),
                child: Text(
                  sheetContext.tr('发送'),
                  style: Theme.of(sheetContext).textTheme.titleSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              Row(
                children: <Widget>[
                  item(
                    Icons.photo_library_outlined,
                    sheetContext.tr('相册'),
                    onGallery,
                  ),
                  item(
                    Icons.photo_camera_outlined,
                    sheetContext.tr('拍摄'),
                    onCamera,
                  ),
                  item(
                    Icons.folder_open_outlined,
                    sheetContext.tr('文件'),
                    onFile,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _formatPickerDate(int epochMs) {
  if (epochMs <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final now = DateTime.now();
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
  if (date.year == now.year) return '${date.month}月${date.day}日';
  return '${date.year}年${date.month}月${date.day}日';
}

String _extensionOf(String name) {
  final idx = name.lastIndexOf('.');
  if (idx < 0 || idx == name.length - 1) return '';
  return name.substring(idx + 1).toLowerCase();
}

IconData chatFileIcon(String name, String mime) {
  final ext = _extensionOf(name);
  final m = mime.toLowerCase();
  if (ext == 'pdf' || m == 'application/pdf') {
    return Icons.picture_as_pdf_outlined;
  }
  if (ext == 'zip' ||
      ext == 'rar' ||
      ext == '7z' ||
      ext == 'tar' ||
      ext == 'gz' ||
      ext == 'tgz' ||
      m.contains('zip') ||
      m.contains('compressed') ||
      m.contains('tar')) {
    return Icons.folder_zip_outlined;
  }
  if (m.startsWith('audio/')) return Icons.audiotrack_outlined;
  if (m.startsWith('video/')) return Icons.movie_outlined;
  if (m.startsWith('image/') ||
      const <String>{
        'png',
        'jpg',
        'jpeg',
        'gif',
        'webp',
        'bmp',
        'avif',
        'heic',
      }.contains(ext)) {
    return Icons.image_outlined;
  }
  if (m.contains('word') ||
      m.startsWith('text/') ||
      const <String>{
        'doc',
        'docx',
        'xls',
        'xlsx',
        'ppt',
        'pptx',
        'txt',
        'md',
        'csv',
        'json',
        'xml',
        'html',
      }.contains(ext)) {
    return Icons.description_outlined;
  }
  return Icons.insert_drive_file_outlined;
}

Color chatFileTint(String name, String mime) {
  final ext = _extensionOf(name);
  final m = mime.toLowerCase();
  if (ext == 'pdf' || m == 'application/pdf') return const Color(0xFFE5484D);
  if (const <String>{'doc', 'docx'}.contains(ext) || m.contains('word')) {
    return const Color(0xFF3B82F6);
  }
  if (const <String>{'xls', 'xlsx', 'csv'}.contains(ext) ||
      m.contains('excel') ||
      m.contains('spreadsheet')) {
    return const Color(0xFF2E9E5B);
  }
  if (const <String>{'ppt', 'pptx'}.contains(ext) ||
      m.contains('presentation')) {
    return const Color(0xFFE07A2F);
  }
  if (const <String>{
        'zip',
        'rar',
        '7z',
        'tar',
        'gz',
        'tgz',
        'bz2',
        'xz',
      }.contains(ext) ||
      m.contains('zip') ||
      m.contains('compressed')) {
    return const Color(0xFFC98A1B);
  }
  if (m.startsWith('audio/') ||
      m.startsWith('video/') ||
      const <String>{
        'mp3',
        'wav',
        'flac',
        'aac',
        'ogg',
        'm4a',
        'mp4',
        'mov',
        'mkv',
        'avi',
        'webm',
      }.contains(ext)) {
    return const Color(0xFF8B5CF6);
  }
  if (m.startsWith('image/') ||
      const <String>{
        'png',
        'jpg',
        'jpeg',
        'gif',
        'webp',
        'bmp',
        'avif',
        'heic',
      }.contains(ext)) {
    return const Color(0xFF12A594);
  }
  return const Color(0xFF6B7280);
}

enum _LocalFileCategory {
  all('全部'),
  document('文档'),
  archive('压缩包'),
  media('音视频'),
  other('其他');

  const _LocalFileCategory(this.label);
  final String label;
}

_LocalFileCategory _categoryOf(LocalFileItem item) {
  final ext = _extensionOf(item.name);
  final m = item.mime.toLowerCase();
  if (const <String>{
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'ppt',
        'pptx',
        'txt',
        'md',
        'csv',
        'json',
        'xml',
        'html',
        'htm',
        'epub',
        'rtf',
      }.contains(ext) ||
      m == 'application/pdf' ||
      m.contains('word') ||
      m.contains('excel') ||
      m.contains('spreadsheet') ||
      m.contains('presentation') ||
      m.startsWith('text/')) {
    return _LocalFileCategory.document;
  }
  if (const <String>{
        'zip',
        'rar',
        '7z',
        'tar',
        'gz',
        'tgz',
        'bz2',
        'xz',
      }.contains(ext) ||
      m.contains('zip') ||
      m.contains('compressed') ||
      m.contains('tar')) {
    return _LocalFileCategory.archive;
  }
  if (const <String>{
        'mp3',
        'wav',
        'flac',
        'aac',
        'ogg',
        'm4a',
        'mp4',
        'mov',
        'mkv',
        'avi',
        'webm',
      }.contains(ext) ||
      m.startsWith('audio/') ||
      m.startsWith('video/')) {
    return _LocalFileCategory.media;
  }
  return _LocalFileCategory.other;
}

class ChatGalleryPage extends StatefulWidget {
  const ChatGalleryPage({super.key});

  @override
  State<ChatGalleryPage> createState() => _ChatGalleryPageState();
}

class _ChatGalleryPageState extends State<ChatGalleryPage> {
  List<GalleryImageItem>? _items;
  String? _error;
  GalleryImageItem? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await ChatMediaChannel.listImages();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = context.tr('读取相册失败'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _items;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: context.tr('关闭'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.tr('选择图片')),
        actions: <Widget>[
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(const GalleryPick.fallback()),
            child: Text(context.tr('系统相册')),
          ),
        ],
      ),
      body: items == null
          ? Center(
              child: _error != null
                  ? Text(_error!)
                  : const CircularProgressIndicator(),
            )
          : items.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.image_outlined, size: 44, color: scheme.outline),
                  const SizedBox(height: 10),
                  Text(
                    context.tr('相册里还没有照片'),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(const GalleryPick.fallback()),
                    child: Text(context.tr('打开系统相册')),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(2),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final selected = _selected?.uri == item.uri;
                return GestureDetector(
                  onTap: () => setState(() => _selected = item),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: item.thumbPath.isNotEmpty
                            ? Image.file(
                                File(item.thumbPath),
                                fit: BoxFit.cover,
                                cacheWidth: 360,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) => Container(
                                  color: scheme.surfaceContainerHigh,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.image_outlined,
                                    color: scheme.outline,
                                  ),
                                ),
                              )
                            : Container(
                                color: scheme.surfaceContainerHigh,
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.image_outlined,
                                  color: scheme.outline,
                                ),
                              ),
                      ),
                      if (selected)
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: scheme.primary, width: 3),
                          ),
                        ),
                      if (selected)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
      bottomNavigationBar: items != null && items.isNotEmpty
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed: _selected == null
                        ? null
                        : () =>
                              Navigator.of(context)
                                  .pop(GalleryPick.image(_selected!)),
                    child: Text(context.tr('发送')),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class ChatFilePickerPage extends StatefulWidget {
  const ChatFilePickerPage({super.key});

  @override
  State<ChatFilePickerPage> createState() => _ChatFilePickerPageState();
}

class _ChatFilePickerPageState extends State<ChatFilePickerPage> {
  List<LocalFileItem>? _items;
  LocalFileItem? _selected;
  _LocalFileCategory _category = _LocalFileCategory.all;
  bool? _allFilesAccess;

  @override
  void initState() {
    super.initState();
    _refreshAccess();
    _load();
  }

  Future<void> _refreshAccess() async {
    final ok = await ChatMediaChannel.canManageAllFiles();
    if (!mounted) return;
    setState(() => _allFilesAccess = ok);
  }

  Future<void> _load() async {
    try {
      final items = await ChatMediaChannel.listFiles();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _items = const <LocalFileItem>[]);
    }
    await _refreshAccess();
  }

  Future<void> _requestFileAccess() async {
    final ok = await ChatMediaChannel.requestAllFilesAccess();
    if (!mounted) return;
    setState(() {
      _allFilesAccess = ok;
      _items = null;
      _selected = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = _items;
    final filtered = items == null
        ? const <LocalFileItem>[]
        : items
              .where(
                (item) =>
                    _category == _LocalFileCategory.all ||
                    _categoryOf(item) == _category,
              )
              .toList(growable: false);
    final hairline = 1 / MediaQuery.devicePixelRatioOf(context);

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: context.tr('关闭'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.tr('选择文件')),
      ),
      body: Column(
        children: <Widget>[
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: _LocalFileCategory.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _LocalFileCategory.values[index];
                return ChoiceChip(
                  label: Text(context.tr(category.label)),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                );
              },
            ),
          ),
          if (_allFilesAccess == false)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsets.only(
                left: 12,
                right: 4,
                top: 2,
                bottom: 2,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      context.tr('系统限制：目前只能看到本应用保存的文件'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _requestFileAccess,
                    child: Text(context.tr('允许访问文件')),
                  ),
                ],
              ),
            ),
          Expanded(
            child: items == null
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.folder_open_outlined,
                          size: 44,
                          color: scheme.outline,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          items.isEmpty
                              ? context.tr('没有找到最近文件')
                              : context.tr('该分类下没有文件'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(context)
                                  .pop(const FilePick.browseAll()),
                          child: Text(context.tr('浏览全部文件…')),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      thickness: hairline,
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final tooLarge =
                          item.size > ChatFileRepository.maxFileSize;
                      final selected = _selected?.uri == item.uri;
                      final date = _formatPickerDate(item.date);
                      final subtitle = date.isEmpty
                          ? _formatFileSize(item.size)
                          : '${_formatFileSize(item.size)} · $date';
                      return InkWell(
                        onTap: () {
                          if (tooLarge) {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(context.tr('文件不能超过 20MB')),
                                ),
                              );
                            return;
                          }
                          setState(() => _selected = item);
                        },
                        child: Container(
                          color: selected
                              ? scheme.primaryContainer.withValues(alpha: 0.45)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  chatFileIcon(item.name, item.mime),
                                  size: 22,
                                  color: tooLarge
                                      ? scheme.outlineVariant
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: tooLarge
                                                ? scheme.onSurface.withValues(
                                                    alpha: 0.45,
                                                  )
                                                : scheme.onSurface,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: scheme.outline),
                                    ),
                                  ],
                                ),
                              ),
                              if (tooLarge)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    context.tr('超过 20MB'),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.error,
                                    ),
                                  ),
                                )
                              else if (selected)
                                Container(
                                  margin: const EdgeInsets.only(left: 8),
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.check,
                                    size: 14,
                                    color: scheme.onPrimary,
                                  ),
                                )
                              else
                                const SizedBox(width: 22),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                height: 46,
                width: double.infinity,
                child: FilledButton(
                  onPressed: _selected == null
                      ? null
                      : () =>
                            Navigator.of(context)
                                .pop(FilePick.item(_selected!)),
                  child: Text(context.tr('发送')),
                ),
              ),
              if (filtered.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(const FilePick.browseAll()),
                  child: Text(
                    context.tr('浏览全部文件…'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
