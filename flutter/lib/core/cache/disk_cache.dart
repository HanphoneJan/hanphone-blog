import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/log.dart';
import 'cache_group.dart';

/// 磁盘 JSON 缓存：冷启动先读它，网络始终刷新。
///
/// 文件名带功能分组前缀（`home-<sha1>.json`），数据管理页可以按功能
/// 统计/清理；写入使用临时文件 + rename，旧版纯 sha1 文件名仍可读取。
class DiskCache {
  DiskCache({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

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

  String _hash(String key) => sha1.convert(utf8.encode(key)).toString();

  String _fileName(String key) =>
      '${CacheGroups.of(key).name}-${_hash(key)}.json';

  Future<File> _file(String key) async {
    final dir = await _dir();
    return File('${dir.path}/${_fileName(key)}');
  }

  /// 旧版本只有 sha1 文件名；读取/覆盖/删除时一并处理。
  Future<File> _legacyFile(String key) async {
    final dir = await _dir();
    return File('${dir.path}/${_hash(key)}.json');
  }

  Future<Object?> read(String key) async {
    try {
      final file = await _file(key);
      final target = await file.exists() ? file : await _legacyFile(key);
      if (!await target.exists()) return null;
      final raw = await target.readAsString();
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
      try {
        final legacy = await _legacyFile(key);
        if (await legacy.exists()) await legacy.delete();
      } catch (_) {
        // 旧文件清理失败不影响新缓存写入。
      }
    } catch (error, stackTrace) {
      AppLog.w('disk cache write failed: $key', error, stackTrace);
    }
  }

  Future<void> remove(String key) async {
    try {
      final file = await _file(key);
      if (await file.exists()) await file.delete();
      final legacy = await _legacyFile(key);
      if (await legacy.exists()) await legacy.delete();
    } catch (error) {
      AppLog.w('disk cache remove failed: $key $error');
    }
  }

  Future<void> clear() async {
    try {
      final dir = await _dir();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is File) await entity.delete();
      }
    } catch (error) {
      AppLog.w('disk cache clear failed: $error');
    }
  }

  /// 清除某一功能分组（含旧版遗留文件归入的 `other`）。
  Future<void> clearGroup(CacheGroup group) async {
    try {
      final dir = await _dir();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        if (_groupOfPath(entity) != group) continue;
        await entity.delete();
      }
    } catch (error) {
      AppLog.w('disk cache clear group failed: ${group.name} $error');
    }
  }

  /// 一次扫描得到总占用、文件数与各功能分组占用。
  Future<DiskCacheStats> stats() async {
    try {
      final dir = await _dir();
      if (!await dir.exists()) return DiskCacheStats.empty;
      final byGroup = <CacheGroup, int>{};
      var totalBytes = 0;
      var fileCount = 0;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final length = await entity.length();
        totalBytes += length;
        if (entity.path.endsWith('.json')) fileCount += 1;
        final group = _groupOfPath(entity);
        byGroup[group] = (byGroup[group] ?? 0) + length;
      }
      return DiskCacheStats(
        totalBytes: totalBytes,
        fileCount: fileCount,
        byGroup: byGroup,
      );
    } catch (error, stackTrace) {
      AppLog.w('disk cache stats failed', error, stackTrace);
      return DiskCacheStats.empty;
    }
  }

  Future<int> sizeBytes() async => (await stats()).totalBytes;

  CacheGroup _groupOfPath(File file) {
    final name = file.uri.pathSegments.isEmpty
        ? ''
        : file.uri.pathSegments.last;
    final dash = name.indexOf('-');
    if (dash > 0) {
      final prefix = name.substring(0, dash);
      for (final group in CacheGroup.values) {
        if (group.name == prefix) return group;
      }
    }
    return CacheGroup.other;
  }
}

class DiskCacheStats {
  const DiskCacheStats({
    required this.totalBytes,
    required this.fileCount,
    required this.byGroup,
  });

  static const DiskCacheStats empty = DiskCacheStats(
    totalBytes: 0,
    fileCount: 0,
    byGroup: <CacheGroup, int>{},
  );

  final int totalBytes;

  /// 非临时 JSON 文件数。
  final int fileCount;
  final Map<CacheGroup, int> byGroup;

  int bytesOf(CacheGroup group) => byGroup[group] ?? 0;
}
