import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model/hot.dart';
import '../../data/repo/hot_repository.dart';

final NotifierProvider<NormalizedController, bool> normalizedProvider =
    NotifierProvider<NormalizedController, bool>(NormalizedController.new);

class NormalizedController extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool value) => state = value;
}

final FutureProvider<HotOverview> hotOverviewProvider =
    FutureProvider.autoDispose<HotOverview>(
  (ref) => ref.watch(hotRepositoryProvider).overview(),
);

final hotFeedProvider =
    FutureProvider.autoDispose.family<List<HotFeedItem>, String>(
  (ref, category) =>
      ref.watch(hotRepositoryProvider).feed(category.isEmpty ? null : category),
);

final hotLeaderboardProvider =
    FutureProvider.autoDispose.family<ModelLeaderboard, String>((ref, modality) {
  final normalized = ref.watch(normalizedProvider);
  return ref
      .watch(hotRepositoryProvider)
      .leaderboard(modality, normalized: normalized);
});

final hotTrendProvider =
    FutureProvider.autoDispose.family<LeaderboardTrend, String>(
  (ref, modality) => ref.watch(hotRepositoryProvider).trend(modality),
);

/// family 的 key 用逗号拼接的 modelKey（List 是引用相等，不能直接做 key）。
final hotCompareProvider =
    FutureProvider.autoDispose.family<ModelCompare, String>((ref, keysCsv) {
  final keys = keysCsv.split(',').where((key) => key.isNotEmpty).toList();
  final normalized = ref.watch(normalizedProvider);
  return ref.watch(hotRepositoryProvider).compare(keys, normalized: normalized);
});

final hotModelSearchProvider =
    FutureProvider.autoDispose.family<List<ModelBenchmarkRow>, String>(
  (ref, query) {
    final normalized = ref.watch(normalizedProvider);
    return ref.watch(hotRepositoryProvider).models(
          query,
          normalized: normalized,
        );
  },
);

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
    final matches = rows
        .where((row) => row.vendorLabel.toLowerCase() == vendor.toLowerCase())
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
    final index =
        next.indexWhere((item) => item.modelKey == model.modelKey);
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
