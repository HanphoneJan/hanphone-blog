import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repo/explore_repository.dart';


/// 「猜你想搜」进程内缓存（词表，6 小时）。
///
/// `/search/hot` 服务端只要 3ms，但从手机经 CDN 单程实测 1.5–2s；
/// 每次进搜索页都等它，观感就是「猜你想搜要延迟一下才出现」。
/// 这里只做进程级缓存（App 启动时首页预取一次），不落盘：热词随时会变，
/// 过期旧词比空着更糟。
class SearchSuggestCache {
  static const Duration ttl = Duration(hours: 6);

  static List<String> _words = const <String>[];
  static DateTime? _fetchedAt;

  static List<String> get words => _words;

  static bool get isFresh =>
      _words.isNotEmpty &&
      _fetchedAt != null &&
      DateTime.now().difference(_fetchedAt!) < ttl;

  static void put(List<String> words) {
    final clean = words
        .map((word) => word.trim())
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
    if (clean.isEmpty) return;
    _words = clean;
    _fetchedAt = DateTime.now();
  }

  /// 清空（测试或退出站点时用）。
  static void clear() {
    _words = const <String>[];
    _fetchedAt = null;
  }
}

/// 猜你想搜：热搜 → 热门标签 → 空（三段兜底在仓库里）。
///
/// 先用进程缓存（有就立刻出），没有才请求；首页启动时预取一次，6 小时有效。
/// 放在 core 层而不是搜索页，是为了让首页也能预取（feature 之间不互相 import）。
final searchHotProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  if (SearchSuggestCache.isFresh) return SearchSuggestCache.words;
  final words = await ref.watch(searchRepositoryProvider).suggestKeywords();
  SearchSuggestCache.put(words);
  return SearchSuggestCache.isFresh ? SearchSuggestCache.words : words;
});
