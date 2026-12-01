import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cache_keys.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/cache/memory_cache.dart';
import '../../core/config.dart';
import '../../core/net/api_client_provider.dart';
import '../api/blog_api.dart';
import '../model/blog.dart';
import '../model/bookmark_status.dart';
import '../model/comment.dart';
import '../model/page_result.dart';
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

final Provider<BlogRepository> blogRepositoryProvider =
    Provider<BlogRepository>(
      (ref) => BlogRepository(
        api: ref.watch(blogApiProvider),
        memory: ref.watch(memoryCacheProvider),
      ),
    );

final FutureProvider<SiteStats> siteStatsProvider = FutureProvider<SiteStats>(
  (ref) => ref.watch(blogRepositoryProvider).siteStats(),
);

final FutureProvider<int> visitCountProvider = FutureProvider<int>(
  (ref) => ref.watch(blogRepositoryProvider).visitCount(),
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
    memory.put(CacheKeys.siteStats, fresh, ttl: const Duration(minutes: 5));
    return fresh;
  }

  Future<int> visitCount() async {
    final cached = memory.get<int>(CacheKeys.visitCount);
    if (cached != null) return cached;
    final fresh = await api.visitCount();
    memory.put(CacheKeys.visitCount, fresh, ttl: const Duration(minutes: 5));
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

  Future<PageResult<Blog>> blogPage({
    int page = 1,
    int size = AppConfig.pageSize,
    int? typeId,
    int? tagId,
  }) async {
    if (tagId != null) return api.blogsByTag(tagId, page: page, size: size);
    if (typeId != null) return api.blogsByType(typeId, page: page, size: size);
    return api.blogs(page: page, size: size);
  }

  Future<Blog> blogDetail(int id, {bool force = false}) async {
    final key = CacheKeys.blogDetail(id);
    if (!force) {
      final cached = memory.get<Blog>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.blog(id);
    memory.put(key, fresh, ttl: const Duration(minutes: 2));
    return fresh;
  }

  Future<List<Comment>> comments(int blogId, {bool force = false}) async {
    final key = 'comments.$blogId.v1';
    if (!force) {
      final cached = memory.get<List<Comment>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.comments(blogId);
    memory.put(key, fresh, ttl: const Duration(seconds: 30));
    return fresh;
  }

  Future<List<Blog>> related(int id) async {
    try {
      final random = await api.randomBlogs(excludeId: id, size: 3);
      final filtered = random
          .where((blog) => blog.id != id && blog.title.isNotEmpty)
          .take(3)
          .toList(growable: false);
      if (filtered.isNotEmpty) return filtered;
    } catch (_) {
      // 回退到推荐列表。
    }
    try {
      final recommended = await api.recommendBlogs();
      return recommended
          .where((blog) => blog.id != id && blog.title.isNotEmpty)
          .take(3)
          .toList(growable: false);
    } catch (_) {
      return const <Blog>[];
    }
  }

  Future<List<BlogType>> types({bool force = false}) async {
    const key = 'blog.types.v1';
    if (!force) {
      final cached = memory.get<List<BlogType>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.types();
    memory.put(key, fresh, ttl: const Duration(minutes: 10));
    return fresh;
  }

  Future<List<Tag>> tags({bool force = false}) async {
    const key = 'blog.tags.v1';
    if (!force) {
      final cached = memory.get<List<Tag>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.tags();
    memory.put(key, fresh, ttl: const Duration(minutes: 10));
    return fresh;
  }

  Future<Map<String, List<Blog>>> archive({bool force = false}) async {
    const key = 'blog.archive.v1';
    if (!force) {
      final cached = memory.get<Map<String, List<Blog>>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.archive();
    memory.put(key, fresh, ttl: const Duration(minutes: 10));
    return fresh;
  }

  Future<Comment> postComment({
    required int blogId,
    required int userId,
    required String content,
    int? parentId,
  }) async {
    final comment = await api.postComment(
      blogId: blogId,
      userId: userId,
      content: content,
      parentId: parentId,
    );
    memory.remove('comments.$blogId.v1');
    return comment;
  }

  Future<void> likeBlog({
    required int blogId,
    required int userId,
    required bool isLike,
  }) async {
    await api.likeBlog(blogId: blogId, userId: userId, isLike: isLike);
    memory.remove(CacheKeys.blogDetail(blogId));
  }

  Future<BookmarkStatus> bookmarkStatus(String type, String key) =>
      api.bookmarkStatus(type, key);

  Future<BookmarkStatus> toggleBookmark(
    String type,
    String key, {
    required bool currentlyBookmarked,
  }) {
    return currentlyBookmarked
        ? api.removeBookmark(type, key)
        : api.addBookmark(type, key);
  }
}
