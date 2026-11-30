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
    const key = 'hot.overview.v1';
    if (!force) {
      final cached = memory.get<HotOverview>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotOverview();
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<HotFeedItem>> feed(String? category, {bool force = false}) async {
    final key = 'hot.feed.${category ?? 'all'}.v1';
    if (!force) {
      final cached = memory.get<List<HotFeedItem>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotFeed(category: category);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<ModelLeaderboard> leaderboard(
    String modality, {
    bool force = false,
    bool normalized = true,
  }) async {
    final key = 'hot.leaderboard.$modality.v1';
    if (!force) {
      final cached = memory.get<ModelLeaderboard>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotLeaderboard(modality, normalized: normalized);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<LeaderboardTrend> trend(String modality, {bool force = false}) async {
    final key = 'hot.trend.$modality.v1';
    if (!force) {
      final cached = memory.get<LeaderboardTrend>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.hotLeaderboardTrend(modality);
    memory.put(key, fresh, ttl: _ttl);
    return fresh;
  }

  Future<List<ModelBenchmarkRow>> models(
    String query, {
    bool normalized = true,
  }) =>
      api.hotModels(
        q: query.isEmpty ? null : query,
        normalized: normalized,
      );

  Future<ModelCompare> compare(List<String> keys, {bool normalized = true}) =>
      api.hotCompare(keys, normalized: normalized);

  Future<List<Vendor>> vendors() => api.hotVendors();
}
