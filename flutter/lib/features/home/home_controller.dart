import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cache_keys.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/utils/json.dart';
import '../../core/utils/log.dart';
import '../../data/model/blog.dart';
import '../../data/model/essay.dart';
import '../../data/repo/blog_repository.dart';
import '../../data/repo/essay_repository.dart';
import 'home_data.dart';
import 'home_filter.dart';

final AsyncNotifierProvider<HomeController, HomeData> homeControllerProvider =
    AsyncNotifierProvider<HomeController, HomeData>(HomeController.new);

class HomeController extends AsyncNotifier<HomeData> {
  @override
  Future<HomeData> build() async {
    final filter = ref.watch(homeFilterProvider);
    final cache = ref.read(diskCacheProvider);
    if (filter.isDefault) {
      final cached = await _readCache(cache);
      if (cached != null) {
        // 先给缓存秒显，再安静地刷新；失败保留旧数据。
        unawaited(_refreshSilently(cache, filter));
        return cached;
      }
    }
    return _fetch(cache, filter);
  }

  Future<void> refresh() async {
    final filter = ref.read(homeFilterProvider);
    final cache = ref.read(diskCacheProvider);
    state = await AsyncValue.guard(() => _fetch(cache, filter));
  }

  Future<void> loadMore() async {
    final filter = ref.read(homeFilterProvider);
    final current = state.value;
    if (current == null ||
        current.loadingMore ||
        filter.isArchive ||
        !current.hasMore) {
      return;
    }
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final next = await ref.read(blogRepositoryProvider).blogPage(
            page: current.page + 1,
            typeId: filter.typeId,
            tagId: filter.tagId,
          );
      state = AsyncData(
        current.copyWith(
          blogs: sortBlogs(
            <Blog>[...current.blogs, ...next.content],
            filter.sort,
          ),
          page: current.page + 1,
          totalPages: next.totalPages,
          loadingMore: false,
        ),
      );
    } catch (error, stackTrace) {
      AppLog.w('load more failed', error, stackTrace);
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }

  Future<HomeData> _fetch(DiskCache cache, HomeFilter filter) async {
    final repository = ref.read(blogRepositoryProvider);
    final essayRepository = ref.read(essayRepositoryProvider);

    final statsFuture = repository.siteStats();
    final typesFuture = repository.types();
    final tagsFuture = repository.tags();
    final essaysFuture = essayRepository
        .list(page: 1, size: 4)
        .then((page) => page.content)
        .catchError((Object _) => const <Essay>[]);
    final archiveFuture = repository.archive();

    final stats = await statsFuture;
    final types = await typesFuture;
    final tags = await tagsFuture;
    final recentEssays = await essaysFuture;

    var blogs = const <Blog>[];
    Map<String, List<Blog>> archive = const <String, List<Blog>>{};
    var page = 1;
    var totalPages = 1;

    archive = await archiveFuture;
    if (filter.isArchive) {
      final years = archive.keys.toList()..sort((a, b) => b.compareTo(a));
      final year = filter.year ?? (years.isEmpty ? null : years.first);
      blogs = sortBlogs(archive[year] ?? const <Blog>[], filter.sort);
    } else {
      final result = await repository.blogPage(
        page: 1,
        typeId: filter.typeId,
        tagId: filter.tagId,
      );
      blogs = sortBlogs(result.content, filter.sort);
      page = result.number + 1;
      totalPages = result.totalPages;
    }

    final data = HomeData(
      stats: stats,
      blogs: blogs,
      recentEssays: recentEssays,
      archive: archive,
      types: types,
      tags: tags,
      page: page,
      totalPages: totalPages,
      cachedAt: DateTime.now(),
    );
    if (filter.isDefault) {
      await cache.write(CacheKeys.home, data.toJson());
    }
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

  Future<void> _refreshSilently(DiskCache cache, HomeFilter filter) async {
    try {
      final fresh = await _fetch(cache, filter);
      if (!ref.mounted) return;
      if (ref.read(homeFilterProvider) != filter) return;
      state = AsyncData(fresh);
    } catch (error, stackTrace) {
      // 有缓存时网络失败不打扰用户。
      AppLog.w('home background refresh failed', error, stackTrace);
    }
  }
}
