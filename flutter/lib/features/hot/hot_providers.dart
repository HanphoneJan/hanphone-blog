import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model/hot.dart';
import '../../data/repo/hot_repository.dart';

/// 热点流三个固定分类（顺序即「全部」时的分组顺序）。
const List<String> hotFeedCategories = <String>['github', 'hf', 'ai-news'];

/// 分类兜底展示名（与 web / Android 的 FEED_LABELS 一致）。
const Map<String, String> hotFeedLabels = <String, String>{
  'github': 'GitHub 热门',
  'hf': 'Hugging Face 趋势',
  'ai-news': 'AI 要闻',
};

/// 榜单模态（顺序与原生一致）。
const List<String> hotModalities = <String>[
  'text',
  'coding',
  'agent',
  'embedding',
  'image',
  'video',
  'speech',
];

const Map<String, String> hotModalityLabels = <String, String>{
  'text': '文本',
  'coding': '代码',
  'agent': '智能体',
  'embedding': 'Embedding',
  'image': '生图',
  'video': '生视频',
  'speech': '语音',
};

final NotifierProvider<NormalizedController, bool> normalizedProvider =
    NotifierProvider<NormalizedController, bool>(NormalizedController.new);

class NormalizedController extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool value) => state = value;
}

/// 下拉刷新计数器：每次 +1，所有热点 provider 监听它并带 force 重新请求，
/// 避免内存缓存（5 分钟 TTL）把旧数据又返回一遍。
final NotifierProvider<HotRefreshTick, int> hotRefreshTickProvider =
    NotifierProvider<HotRefreshTick, int>(HotRefreshTick.new);

class HotRefreshTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// 单个请求失败不影响其它分类 / 模态：并行请求时逐项兜住异常。
Future<({T? value, Object? error})> _settle<T>(Future<T> future) async {
  try {
    return (value: await future, error: null);
  } catch (error) {
    return (value: null, error: error);
  }
}

final FutureProvider<HotOverview> hotOverviewProvider =
    FutureProvider.autoDispose<HotOverview>((ref) {
      final force = ref.watch(hotRefreshTickProvider) > 0;
      return ref.watch(hotRepositoryProvider).overview(force: force);
    });

final FutureProvider<List<HotSourceStatus>> hotSourcesProvider =
    FutureProvider.autoDispose<List<HotSourceStatus>>((ref) {
      final force = ref.watch(hotRefreshTickProvider) > 0;
      return ref.watch(hotRepositoryProvider).sources(force: force);
    });

final FutureProvider<List<BenchmarkMeta>> hotBenchmarksProvider =
    FutureProvider.autoDispose<List<BenchmarkMeta>>((ref) {
      final force = ref.watch(hotRefreshTickProvider) > 0;
      return ref.watch(hotRepositoryProvider).benchmarks(force: force);
    });

final FutureProvider<List<Vendor>> hotVendorsProvider =
    FutureProvider.autoDispose<List<Vendor>>((ref) {
      final force = ref.watch(hotRefreshTickProvider) > 0;
      final normalized = ref.watch(normalizedProvider);
      return ref
          .watch(hotRepositoryProvider)
          .vendors(normalized: normalized, force: force);
    });

/// 三个分类各 30 条并行拉取；「全部」与分类切换都在本地过滤，不再重复请求。
final FutureProvider<Map<String, List<HotFeedItem>>> hotFeedsProvider =
    FutureProvider.autoDispose<Map<String, List<HotFeedItem>>>((ref) async {
      final repo = ref.watch(hotRepositoryProvider);
      final force = ref.watch(hotRefreshTickProvider) > 0;
      final results = await Future.wait(
        hotFeedCategories.map(
          (category) => _settle(repo.feed(category, limit: 30, force: force)),
        ),
      );
      final map = <String, List<HotFeedItem>>{};
      Object? failure;
      for (var index = 0; index < results.length; index++) {
        final result = results[index];
        if (result.value != null) {
          map[hotFeedCategories[index]] = result.value!;
        } else {
          failure ??= result.error;
        }
      }
      if (map.isEmpty && failure != null) throw failure;
      return map;
    });

/// 七个模态并行拉取（与原生一致）：榜单切换/对比选择器都直接用这一份 map。
final FutureProvider<Map<String, ModelLeaderboard>> hotLeaderboardsProvider =
    FutureProvider.autoDispose<Map<String, ModelLeaderboard>>((ref) async {
      final repo = ref.watch(hotRepositoryProvider);
      final force = ref.watch(hotRefreshTickProvider) > 0;
      final normalized = ref.watch(normalizedProvider);
      final results = await Future.wait(
        hotModalities.map(
          (modality) => _settle(
            repo.leaderboard(modality, normalized: normalized, force: force),
          ),
        ),
      );
      final map = <String, ModelLeaderboard>{};
      Object? failure;
      for (var index = 0; index < results.length; index++) {
        final result = results[index];
        if (result.value != null) {
          map[hotModalities[index]] = result.value!;
        } else {
          failure ??= result.error;
        }
      }
      if (map.isEmpty && failure != null) throw failure;
      return map;
    });

final hotTrendProvider = FutureProvider.autoDispose
    .family<LeaderboardTrend, String>((ref, modality) {
      final force = ref.watch(hotRefreshTickProvider) > 0;
      return ref
          .watch(hotRepositoryProvider)
          .trend(modality, days: 30, top: 5, force: force);
    });

/// family 的 key 用逗号拼接的 modelKey（List 是引用相等，不能直接做 key）。
final hotCompareProvider = FutureProvider.autoDispose
    .family<ModelCompare, String>((ref, keysCsv) {
      final keys = keysCsv
          .split(',')
          .where((key) => key.isNotEmpty)
          .toList(growable: false);
      final normalized = ref.watch(normalizedProvider);
      return ref
          .watch(hotRepositoryProvider)
          .compare(keys, normalized: normalized);
    });

typedef ModelSearchArgs = ({String query, String sort});

final hotModelSearchProvider = FutureProvider.autoDispose
    .family<List<ModelBenchmarkRow>, ModelSearchArgs>((ref, args) {
      final normalized = ref.watch(normalizedProvider);
      return ref
          .watch(hotRepositoryProvider)
          .models(
            args.query,
            sort: args.sort,
            limit: 30,
            normalized: normalized,
          );
    });

typedef VendorModelsArgs = ({String vendor, String sort});

final hotVendorModelsProvider = FutureProvider.autoDispose
    .family<List<ModelBenchmarkRow>, VendorModelsArgs>((ref, args) {
      final normalized = ref.watch(normalizedProvider);
      return ref
          .watch(hotRepositoryProvider)
          .models(
            '',
            vendor: args.vendor,
            sort: args.sort,
            limit: 100,
            normalized: normalized,
          );
    });

final NotifierProvider<CompareSelection, List<ModelBenchmarkRow>>
compareSelectionProvider =
    NotifierProvider<CompareSelection, List<ModelBenchmarkRow>>(
      CompareSelection.new,
    );

/// 对比页默认预选：文本榜里各代表厂商排名最高的模型（最多 6 个）。
List<ModelBenchmarkRow> representativeModels(List<ModelBenchmarkRow> rows) {
  const vendors = <String>[
    'DeepSeek',
    'Z.ai',
    'Kimi',
    'Anthropic',
    'OpenAI',
    'Google',
  ];
  final picks = <ModelBenchmarkRow>[];
  final seen = <String>{};
  for (final vendor in vendors) {
    final matches =
        rows
            .where(
              (row) => row.vendorLabel.toLowerCase() == vendor.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => (a.rank ?? 9999).compareTo(b.rank ?? 9999));
    if (matches.isEmpty) continue;
    final model = matches.first;
    if (seen.add(model.modelKey)) picks.add(model);
    if (picks.length >= CompareSelection.maxCount) break;
  }
  return picks;
}

class CompareSelection extends Notifier<List<ModelBenchmarkRow>> {
  static const int maxCount = 6;

  @override
  List<ModelBenchmarkRow> build() => const <ModelBenchmarkRow>[];

  bool contains(String modelKey) =>
      state.any((model) => model.modelKey == modelKey);

  void toggle(ModelBenchmarkRow model) {
    final next = List<ModelBenchmarkRow>.of(state);
    final index = next.indexWhere((item) => item.modelKey == model.modelKey);
    if (index >= 0) {
      next.removeAt(index);
    } else {
      if (next.length >= maxCount) return;
      next.add(model);
    }
    state = next;
  }

  void remove(String modelKey) {
    state = state
        .where((model) => model.modelKey != modelKey)
        .toList(growable: false);
  }

  void clear() => state = const <ModelBenchmarkRow>[];
}
