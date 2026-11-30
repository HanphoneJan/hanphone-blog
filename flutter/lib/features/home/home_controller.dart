import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cache_keys.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/utils/json.dart';
import '../../core/utils/log.dart';
import '../../data/repo/blog_repository.dart';
import 'home_data.dart';

final AsyncNotifierProvider<HomeController, HomeData> homeControllerProvider =
    AsyncNotifierProvider<HomeController, HomeData>(HomeController.new);

class HomeController extends AsyncNotifier<HomeData> {
  @override
  Future<HomeData> build() async {
    final cache = ref.read(diskCacheProvider);
    final cached = await _readCache(cache);
    if (cached != null) {
      // 先给缓存秒显，再安静地刷新；失败保留旧数据。
      unawaited(_refreshSilently(cache));
      return cached;
    }
    return _fetch(cache);
  }

  Future<void> refresh() async {
    final cache = ref.read(diskCacheProvider);
    state = await AsyncValue.guard(() => _fetch(cache));
  }

  Future<HomeData> _fetch(DiskCache cache) async {
    final repository = ref.read(blogRepositoryProvider);
    final stats = await repository.siteStats();
    final blogs = await repository.latestBlogs();
    final data = HomeData(
      stats: stats,
      blogs: blogs,
      cachedAt: DateTime.now(),
    );
    await cache.write(CacheKeys.home, data.toJson());
    return data;
  }

  Future<HomeData?> _readCache(DiskCache cache) async {
    final raw = await cache.read(CacheKeys.home);
    if (raw is! Map) return null;
    try {
      return HomeData.fromJson(asMap(raw));
    } catch (error, stackTrace) {
      AppLog.w('home cache parse failed', error, stackTrace);
      return null;
    }
  }

  Future<void> _refreshSilently(DiskCache cache) async {
    try {
      final fresh = await _fetch(cache);
      state = AsyncData(fresh);
    } catch (error, stackTrace) {
      // 有缓存时网络失败不打扰用户。
      AppLog.w('home background refresh failed', error, stackTrace);
    }
  }
}
