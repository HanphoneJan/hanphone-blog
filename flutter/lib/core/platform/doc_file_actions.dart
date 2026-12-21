import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 文库文件类型 → MIME（与 Android 原生端一致）
String docMimeType(String type) {
  final t = type.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
  return switch (t) {
    'pdf' => 'application/pdf',
    'html' || 'htm' => 'text/html',
    'md' || 'markdown' => 'text/markdown',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'doc' => 'application/msword',
    'txt' => 'text/plain',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    _ => 'application/octet-stream',
  };
}

String sanitizeDocFileName(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .trim()
      .replaceAll(RegExp(r'^\.+|\.+$'), '');
  return cleaned.isEmpty ? 'document' : cleaned;
}

const MethodChannel _docsChannel = MethodChannel('hanphone/docs');

Future<File> cacheDocFile(String fileName, Uint8List bytes) async {
  final tempDir = await getTemporaryDirectory();
  final dir = Directory('${tempDir.path}/docs');
  if (!await dir.exists()) await dir.create(recursive: true);
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

/// 保存到本机：
/// - Android：MediaStore 的公共「下载」目录；
/// - 桌面：系统保存对话框（用户选位置）；
/// - iOS：应用文档目录。
/// 返回空字符串表示用户取消保存。
Future<String> saveDocFile({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  if (Platform.isAndroid) {
    final file = await cacheDocFile(fileName, bytes);
    final saved = await _docsChannel.invokeMethod<String>('saveToDownloads', {
      'path': file.path,
      'fileName': fileName,
      'mime': mimeType,
    });
    return saved ?? '';
  }

  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    final ext = fileName.contains('.') ? fileName.split('.').last : null;
    final typeGroup = ext == null
        ? null
        : XTypeGroup(label: ext.toUpperCase(), extensions: <String>[ext]);
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: typeGroup == null ? const <XTypeGroup>[] : <XTypeGroup>[typeGroup],
    );
    if (location == null) return '';
    await File(location.path).writeAsBytes(bytes, flush: true);
    return location.path;
  }

  final docs = await getApplicationDocumentsDirectory();
  final file = File('${docs.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// 用其他应用打开：先落到缓存目录，再交系统选择器 / 默认程序。
Future<void> openDocWithOtherApp({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final file = await cacheDocFile(fileName, bytes);

  if (Platform.isAndroid) {
    await _docsChannel.invokeMethod<dynamic>('openWith', {
      'path': file.path,
      'mime': mimeType,
      'title': fileName,
    });
    return;
  }
  if (Platform.isIOS) {
    throw UnsupportedError('iOS 请使用分享面板打开文件');
  }

  final ProcessResult result;
  if (Platform.isMacOS) {
    result = await Process.run('open', <String>[file.path]);
  } else if (Platform.isWindows) {
    result = await Process.run(
      'cmd',
      <String>['/c', 'start', '', file.path],
      runInShell: true,
    );
  } else {
    result = await Process.run('xdg-open', <String>[file.path]);
  }
  if (result.exitCode != 0) {
    final err = (result.stderr ?? '').toString().trim();
    throw Exception(err.isEmpty ? '无法启动默认应用' : err);
  }
}
