import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model/comment.dart';
import '../../data/model/essay.dart';
import '../../data/repo/essay_repository.dart';

class EssayFeed {
  const EssayFeed({
    required this.items,
    required this.page,
    required this.totalPages,
    this.loadingMore = false,
  });

  final List<Essay> items;
  final int page;
  final int totalPages;
  final bool loadingMore;

  bool get hasMore => page < totalPages;

  EssayFeed copyWith({
    List<Essay>? items,
    int? page,
    int? totalPages,
    bool? loadingMore,
  }) {
    return EssayFeed(
      items: items ?? this.items,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      loadingMore: loadingMore ?? this.loadingMore,
    );
  }
}

final AsyncNotifierProvider<EssayFeedController, EssayFeed> essayFeedProvider =
    AsyncNotifierProvider<EssayFeedController, EssayFeed>(
      EssayFeedController.new,
    );

class EssayFeedController extends AsyncNotifier<EssayFeed> {
  @override
  Future<EssayFeed> build() async {
    final page = await ref.read(essayRepositoryProvider).list();
    return EssayFeed(items: page.content, page: 1, totalPages: page.totalPages);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final page = await ref.read(essayRepositoryProvider).list(force: true);
      return EssayFeed(
        items: page.content,
        page: 1,
        totalPages: page.totalPages,
      );
    });
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.loadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final next = await ref
          .read(essayRepositoryProvider)
          .list(page: current.page + 1);
      state = AsyncData(
        EssayFeed(
          items: <Essay>[...current.items, ...next.content],
          page: current.page + 1,
          totalPages: next.totalPages,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }
}

class EssayDetailData {
  const EssayDetailData({required this.essay, required this.comments});

  final Essay essay;
  final List<EssayComment> comments;
}

final essayDetailProvider = FutureProvider.autoDispose
    .family<EssayDetailData, int>((ref, id) async {
      final repository = ref.watch(essayRepositoryProvider);
      final (essay, comments) = await (
        repository.detail(id),
        repository.comments(id),
      ).wait;
      return EssayDetailData(essay: essay, comments: comments);
    });

/// 随笔列表内嵌评论：只拉当前随笔的评论，离开列表自动释放。
final essayCommentsProvider = FutureProvider.autoDispose
    .family<List<EssayComment>, int>(
      (ref, id) => ref.watch(essayRepositoryProvider).comments(id),
    );
