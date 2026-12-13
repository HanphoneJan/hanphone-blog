import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/log.dart';

/// 本机搜索记录：去重、最近优先、最多 [maxEntries] 条。
///
/// 文件固定写入 `getApplicationSupportDirectory()/search-history.json`。
/// **不要**放进 `cache/` 目录：清理缓存不应该顺手清掉用户的搜索记录。
class SearchHistoryStore {
  SearchHistoryStore({
    Future<Directory> Function()? directoryProvider,
    this.maxEntries = 10,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  /// 全局单例；页面通过 [words] 监听变化。
  static final SearchHistoryStore instance = SearchHistoryStore();

  final Future<Directory> Function() _directoryProvider;
  final int maxEntries;

  /// 当前记录（最新在前）。列表不可变，替换整个值以触发监听。
  final ValueNotifier<List<String>> words = ValueNotifier<List<String>>(
    const <String>[],
  );

  File? _file;
  Future<void>? _loading;
  Future<void> _writeChain = Future<void>.value();

  Future<File> _historyFile() async {
    final cached = _file;
    if (cached != null) return cached;
    final base = await _directoryProvider();
    return _file = File('${base.path}/search-history.json');
  }

  /// 从磁盘读取一次；重复调用复用同一个 Future。
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final file = await _historyFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      // 读取期间可能已经有新记录（用户刚提交搜索），合并时保持「新记录在前」。
      words.value = _normalized(<String>[
        ...words.value,
        ...decoded.whereType<String>(),
      ]);
    } catch (error, stackTrace) {
      AppLog.w('search history load failed', error, stackTrace);
    }
  }

  /// 记录一次搜索：同一个词去重后移到最前，超过上限丢弃最旧的。
  Future<void> add(String word) {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    words.value = _normalized(<String>[trimmed, ...words.value]);
    return _persist();
  }

  Future<void> remove(String word) {
    final trimmed = word.trim();
    if (!words.value.contains(trimmed)) return Future<void>.value();
    words.value = List<String>.unmodifiable(
      words.value.where((item) => item != trimmed),
    );
    return _persist();
  }

  Future<void> clear() {
    words.value = const <String>[];
    return _persist();
  }

  List<String> _normalized(Iterable<String> input) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in input) {
      final trimmed = item.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      result.add(trimmed);
      if (result.length >= maxEntries) break;
    }
    return List<String>.unmodifiable(result);
  }

  Future<void> _persist() {
    final snapshot = List<String>.of(words.value);
    _writeChain = _writeChain.then((_) => _writeNow(snapshot));
    return _writeChain;
  }

  Future<void> _writeNow(List<String> snapshot) async {
    try {
      final file = await _historyFile();
      await file.writeAsString(jsonEncode(snapshot), flush: true);
    } catch (error, stackTrace) {
      AppLog.w('search history save failed', error, stackTrace);
    }
  }
}
