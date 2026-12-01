import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/memory_cache.dart';
import '../api/blog_api.dart';
import '../model/hot.dart';
import 'blog_repository.dart';

final Provider<HotRepository> hotRepositoryProvider = Provider<HotRepository>(
  (ref) => HotRepository(
    api: ref.watch(blogApiProvider),
    memory: ref.watch(memoryCacheProvider),
  ),
);

class HotRepository {
  HotRepository({required this.api, required this.memory});

  final BlogApi api;
  final MemoryCache memory;

  static const Duration _ttl = Duration(minutes: 5);

  Future<HotOverview> overview({bool force = false}) async {
    const key = 'hot.overview.v2';
    if (!force) {
      final cached = memory.get<HotOverview>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotOverview();
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<HotFeedItem>> feed(
    String? category, {
    int limit = 30,
    bool force = false,
  }) async {
    final key = 'hot.feed.${category ?? 'all'}.$limit.v2';
    if (!force) {
      final cached = memory.get<List<HotFeedItem>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotFeed(category: category, limit: limit);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<HotSourceStatus>> sources({bool force = false}) async {
    const key = 'hot.sources.v2';
    if (!force) {
      final cached = memory.get<List<HotSourceStatus>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotSources();
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<BenchmarkMeta>> benchmarks({bool force = false}) async {
    const key = 'hot.benchmarks.v2';
    if (!force) {
      final cached = memory.get<List<BenchmarkMeta>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotBenchmarks();
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<Vendor>> vendors({
    bool normalized = true,
    bool force = false,
  }) async {
    final key = 'hot.vendors.v2.norm$normalized';
    if (!force) {
      final cached = memory.get<List<Vendor>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotVendors(normalized: normalized);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<ModelLeaderboard> leaderboard(
    String modality, {
    bool normalized = true,
    bool force = false,
  }) async {
    // 归一开关影响厂商名与行内后缀，缓存 key 必须带 normalized，
    // 否则切换「名称归一」会命中旧 key 显示未刷新的数据。
    final key = 'hot.leaderboard.$modality.v2.norm$normalized';
    if (!force) {
      final cached = memory.get<ModelLeaderboard>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotLeaderboard(modality, normalized: normalized);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<LeaderboardTrend> trend(
    String modality, {
    int days = 30,
    int top = 5,
    bool force = false,
  }) async {
    final key = 'hot.trend.$modality.$days.$top.v2';
    if (!force) {
      final cached = memory.get<LeaderboardTrend>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotLeaderboardTrend(modality, days: days, top: top);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<ModelBenchmarkRow>> models(
    String query, {
    String? vendor,
    String sort = 'newest',
    int limit = 30,
    bool normalized = true,
  }) => api.hotModels(
    q: query.isEmpty ? null : query,
    vendor: vendor,
    sort: sort,
    limit: limit,
    normalized: normalized,
  );

  Future<ModelCompare> compare(List<String> keys, {bool normalized = true}) =>
      api.hotCompare(keys, normalized: normalized);
}
