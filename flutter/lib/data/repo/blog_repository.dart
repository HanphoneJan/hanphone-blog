import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cache_keys.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/cache/memory_cache.dart';
import '../../core/config.dart';
import '../../core/net/api_client_provider.dart';
import '../api/blog_api.dart';
import '../model/blog.dart';
import '../model/site_stats.dart';

final Provider<MemoryCache> memoryCacheProvider = Provider<MemoryCache>(
  (ref) => MemoryCache(),
);

final Provider<DiskCache> diskCacheProvider = Provider<DiskCache>(
  (ref) => DiskCache(),
);

final Provider<BlogApi> blogApiProvider = Provider<BlogApi>(
  (ref) => BlogApi(ref.watch(apiClientProvider)),
);

final Provider<BlogRepository> blogRepositoryProvider = Provider<BlogRepository>(
  (ref) => BlogRepository(
    api: ref.watch(blogApiProvider),
    memory: ref.watch(memoryCacheProvider),
  ),
);

class BlogRepository {
  BlogRepository({required this.api, required this.memory});

  final BlogApi api;
  final MemoryCache memory;

  Future<SiteStats> siteStats({bool force = false}) async {
    if (!force) {
      final cached = memory.get<SiteStats>(CacheKeys.siteStats);
      if (cached != null) return cached;
    }
    final fresh = await api.siteStats();
    memory.put(
      CacheKeys.siteStats,
      fresh,
      ttl: const Duration(minutes: 5),
    );
    return fresh;
  }

  Future<List<Blog>> latestBlogs({
    int page = 1,
    int size = AppConfig.pageSize,
    bool force = false,
  }) async {
    final key = CacheKeys.blogList(page, size);
    if (!force) {
      final cached = memory.get<List<Blog>>(key);
      if (cached != null) return cached;
    }
    final result = await api.blogs(page: page, size: size);
    memory.put(key, result.content, ttl: const Duration(minutes: 2));
    return result.content;
  }
}
