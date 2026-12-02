import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/cache/cache_group.dart';
import 'package:hanphone_blog/core/cache/disk_cache.dart';
import 'package:hanphone_blog/core/cache/memory_cache.dart';

void main() {
  test('缓存 key 按功能正确归类', () {
    expect(CacheGroups.of('home.v1'), CacheGroup.home);
    expect(CacheGroups.of('site-stats.v1'), CacheGroup.home);
    expect(CacheGroups.of('visit-count.v1'), CacheGroup.home);
    expect(CacheGroups.of('blogs.1.10.v1'), CacheGroup.home);
    expect(CacheGroups.of('blog.12.v1'), CacheGroup.blog);
    expect(CacheGroups.of('essays.1.10.v1'), CacheGroup.essay);
    expect(CacheGroups.of('essay.12.v1'), CacheGroup.essay);
    expect(CacheGroups.of('essay.comments.12.v1'), CacheGroup.essay);
    expect(
      CacheGroups.of('doc.raw.v1.https://hanphone.cn/a.md'),
      CacheGroup.doc,
    );
    expect(CacheGroups.of('chat.public.v1'), CacheGroup.chat);
    expect(CacheGroups.of('projects.v1'), CacheGroup.project);
    expect(CacheGroups.of('hot.feed.all.30.v2'), CacheGroup.hot);
    expect(CacheGroups.of('something-else.v1'), CacheGroup.other);
  });

  test('磁盘缓存按功能统计、分项清理并兼容旧文件名', () async {
    final base = await Directory.systemTemp.createTemp('disk-cache-test-');
    addTearDown(() async {
      try {
        await base.delete(recursive: true);
      } catch (_) {}
    });
    final cache = DiskCache(directoryProvider: () async => base);

    await cache.write('home.v1', <String, Object>{'v': 1});
    await cache.write('blogs.1.10.v1', <String, Object>{'v': 2});
    await cache.write('blog.7.v1', <String, Object>{'v': 3});
    await cache.write('essay.3.v1', <String, Object>{'v': 4});
    await cache.write('doc.raw.v1.https://hanphone.cn/a.md', <String, Object>{
      'text': 'a',
    });
    await cache.write('chat.public.v1', <String, Object>{'v': 5});

    final stats = await cache.stats();
    expect(stats.fileCount, 6);
    expect(stats.totalBytes, greaterThan(0));
    expect(stats.bytesOf(CacheGroup.home), greaterThan(0));
    expect(stats.bytesOf(CacheGroup.blog), greaterThan(0));
    expect(stats.bytesOf(CacheGroup.essay), greaterThan(0));
    expect(stats.bytesOf(CacheGroup.doc), greaterThan(0));
    expect(stats.bytesOf(CacheGroup.chat), greaterThan(0));

    await cache.clearGroup(CacheGroup.blog);
    expect(await cache.read('blog.7.v1'), isNull);
    expect(await cache.read('home.v1'), isNotNull);
    final afterGroupClear = await cache.stats();
    expect(afterGroupClear.bytesOf(CacheGroup.blog), 0);
    expect(afterGroupClear.fileCount, 5);

    // 旧版没带分组前缀的 sha1 文件名仍可读取，并归入「其他」。
    const legacyKey = 'legacy-cache.v1';
    final legacyName = sha1.convert(utf8.encode(legacyKey)).toString();
    final legacyFile = File('${base.path}/cache/$legacyName.json');
    await legacyFile.writeAsString('{"legacy":true}');
    expect(await cache.read(legacyKey), <String, Object>{'legacy': true});
    expect((await cache.stats()).bytesOf(CacheGroup.other), greaterThan(0));

    await cache.write(legacyKey, <String, Object>{'fresh': true});
    expect(await legacyFile.exists(), isFalse);
    expect(await cache.read(legacyKey), <String, Object>{'fresh': true});

    await cache.clear();
    final cleared = await cache.stats();
    expect(cleared.totalBytes, 0);
    expect(cleared.fileCount, 0);
  });

  test('内存缓存可按功能统计与清理', () {
    final memory = MemoryCache()
      ..put('home.v1', 1)
      ..put('blog.1.v1', 2)
      ..put('essay.1.v1', 3)
      ..put('hot.overview.v2', 4);

    expect(
      memory.countWhere((key) => CacheGroups.of(key) == CacheGroup.blog),
      1,
    );
    memory.removeWhere((key) => CacheGroups.of(key) == CacheGroup.blog);
    expect(memory.get<int>('blog.1.v1'), isNull);
    expect(memory.length, 3);
    expect(memory.get<int>('home.v1'), 1);
  });
}
