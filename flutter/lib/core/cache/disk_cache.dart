import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/log.dart';

/// 磁盘 JSON 缓存：冷启动先读它，网络始终刷新。
///
/// key 会做 sha1 文件名，避免路径注入；写入使用临时文件 + rename。
class DiskCache {
  DiskCache({Future<Directory> Function()? directoryProvider})
      : _directoryProvider =
            directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;
  Directory? _directory;

  Future<Directory> _dir() async {
    final cached = _directory;
    if (cached != null) return cached;
    final base = await _directoryProvider();
    final dir = Directory('${base.path}/cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _directory = dir;
    return dir;
  }

  String _fileName(String key) => '${sha1.convert(utf8.encode(key))}.json';

  Future<File> _file(String key) async {
    final dir = await _dir();
    return File('${dir.path}/${_fileName(key)}');
  }

  Future<Object?> read(String key) async {
    try {
      final file = await _file(key);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (error, stackTrace) {
      AppLog.w('disk cache read failed: $key', error, stackTrace);
      return null;
    }
  }

  Future<void> write(String key, Object? value) async {
    if (value == null) return;
    try {
      final file = await _file(key);
      final temp = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await temp.writeAsString(jsonEncode(value), flush: true);
      await temp.rename(file.path);
    } catch (error, stackTrace) {
      AppLog.w('disk cache write failed: $key', error, stackTrace);
    }
  }

  Future<void> remove(String key) async {
    try {
      final file = await _file(key);
      if (await file.exists()) await file.delete();
    } catch (error) {
      AppLog.w('disk cache remove failed: $key $error');
    }
  }

  Future<void> clear() async {
    try {
      final dir = await _dir();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.json')) {
          await entity.delete();
        }
      }
    } catch (error) {
      AppLog.w('disk cache clear failed: $error');
    }
  }

  Future<int> sizeBytes() async {
    try {
      final dir = await _dir();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list()) {
        if (entity is File) total += await entity.length();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
