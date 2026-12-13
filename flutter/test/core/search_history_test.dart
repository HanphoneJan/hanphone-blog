import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/search/search_history_store.dart';

void main() {
  late Directory base;
  late SearchHistoryStore store;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('search-history-test-');
    store = SearchHistoryStore(directoryProvider: () async => base);
    await store.load();
  });

  tearDown(() async {
    store.words.dispose();
    try {
      await base.delete(recursive: true);
    } catch (_) {}
  });

  test('去重、最近优先、最多 10 条', () async {
    for (var index = 0; index < 12; index++) {
      await store.add('词$index');
    }
    expect(store.words.value.length, 10);
    expect(store.words.value.first, '词11');
    expect(store.words.value.last, '词2');
    expect(store.words.value, isNot(contains('词0')));

    // 重复词移到最前，且只保留一份；首尾空白会被去掉。
    await store.add('词5');
    expect(store.words.value.first, '词5');
    expect(store.words.value.where((word) => word == '词5').length, 1);

    await store.add('  词5  ');
    expect(store.words.value.first, '词5');
    expect(store.words.value.where((word) => word == '词5').length, 1);

    await store.add('   ');
    expect(store.words.value.length, 10);
  });

  test('写入应用支持目录根部的 search-history.json，可重新读取', () async {
    final file = File('${base.path}/search-history.json');
    expect(file.existsSync(), isFalse);

    await store.add('flutter');
    await store.add('dart');

    expect(file.existsSync(), isTrue);
    expect(jsonDecode(await file.readAsString()), <String>['dart', 'flutter']);
    // 搜索记录不放在 cache/ 下：清理缓存不该清掉它。
    expect(Directory('${base.path}/cache').existsSync(), isFalse);

    final reloaded = SearchHistoryStore(directoryProvider: () async => base);
    addTearDown(reloaded.words.dispose);
    await reloaded.load();
    expect(reloaded.words.value, <String>['dart', 'flutter']);
  });

  test('remove 删除单条，clear 清空并落盘', () async {
    await store.add('a');
    await store.add('b');
    await store.add('c');

    await store.remove('b');
    expect(store.words.value, <String>['c', 'a']);

    await store.remove('missing');
    expect(store.words.value, <String>['c', 'a']);

    await store.clear();
    expect(store.words.value, isEmpty);

    final reloaded = SearchHistoryStore(directoryProvider: () async => base);
    addTearDown(reloaded.words.dispose);
    await reloaded.load();
    expect(reloaded.words.value, isEmpty);
  });
}
