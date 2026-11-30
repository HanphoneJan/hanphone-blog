import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/repo/account_repository.dart';

final AsyncNotifierProvider<BookmarkStore, Set<String>> bookmarkStoreProvider =
    AsyncNotifierProvider<BookmarkStore, Set<String>>(BookmarkStore.new);

/// 全局收藏态：登录后拉一次全集，切换乐观更新、失败回滚。
class BookmarkStore extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final session = ref.watch(authControllerProvider);
    if (session?.user == null) return <String>{};
    return _load();
  }

  Future<Set<String>> _load() async {
    try {
      final items = await ref.read(accountRepositoryProvider).bookmarks();
      return items.map((item) => item.id).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  bool contains(String type, String key) {
    return state.value?.contains('$type:$key') ?? false;
  }

  Future<void> refresh() async {
    state = const AsyncLoading<Set<String>>();
    state = await AsyncValue.guard(_load);
  }

  Future<void> toggle(String type, String key) async {
    final current = state.value;
    if (current == null) return;
    final id = '$type:$key';
    final wasBookmarked = current.contains(id);
    final next = Set<String>.of(current);
    if (wasBookmarked) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = AsyncData<Set<String>>(next);
    try {
      final repository = ref.read(accountRepositoryProvider);
      if (wasBookmarked) {
        await repository.removeBookmark(type, key);
      } else {
        await repository.addBookmark(type, key);
      }
    } catch (_) {
      if (ref.mounted) state = AsyncData<Set<String>>(current);
      rethrow;
    }
  }
}
