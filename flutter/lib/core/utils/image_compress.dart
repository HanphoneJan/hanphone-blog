import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// 上传前压缩图片：长边 1600、JPEG 0.85；小于 2MB 的图片原样返回。
///
/// 纯 Dart `image` 在 isolate 中执行，桌面与移动端一致。视频/文件不处理。
Future<XFile> compressForUpload(XFile file) async {
  if (!_isImage(file)) return file;
  try {
    final length = await file.length();
    if (length <= 2 * 1024 * 1024) return file;
    final bytes = await file.readAsBytes();
    final compressed = await compute(_compressImage, bytes);
    if (compressed == null || compressed.isEmpty) return file;
    final base = file.name.contains('.')
        ? file.name.substring(0, file.name.lastIndexOf('.'))
        : file.name;
    final path =
        '${Directory.systemTemp.path}/hanphone_${DateTime.now().microsecondsSinceEpoch}_$base.jpg';
    final output = File(path);
    await output.writeAsBytes(compressed, flush: true);
    return XFile(path, name: '$base.jpg', mimeType: 'image/jpeg');
  } catch (_) {
    // 压缩失败不阻断上传，直传原图。
    return file;
  }
}

bool _isImage(XFile file) {
  final mime = (file.mimeType ?? '').toLowerCase();
  if (mime.startsWith('image/')) return true;
  final name = file.name.toLowerCase();
  return name.endsWith('.jpg') ||
      name.endsWith('.jpeg') ||
      name.endsWith('.png') ||
      name.endsWith('.webp') ||
      name.endsWith('.bmp') ||
      name.endsWith('.gif');
}

Uint8List? _compressImage(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);
  const maxEdge = 1600;
  if (image.width > maxEdge || image.height > maxEdge) {
    if (image.width >= image.height) {
      image = img.copyResize(image, width: maxEdge);
    } else {
      image = img.copyResize(image, height: maxEdge);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}
