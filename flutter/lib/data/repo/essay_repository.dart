import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cache_keys.dart';
import '../../core/cache/memory_cache.dart';
import '../api/blog_api.dart';
import '../model/comment.dart';
import '../model/essay.dart';
import '../model/page_result.dart';
import 'blog_repository.dart';

final Provider<EssayRepository> essayRepositoryProvider =
    Provider<EssayRepository>(
  (ref) => EssayRepository(
    api: ref.watch(blogApiProvider),
    memory: ref.watch(memoryCacheProvider),
  ),
);

class EssayRepository {
  EssayRepository({required this.api, required this.memory});

  final BlogApi api;
  final MemoryCache memory;

  Future<PageResult<Essay>> list({
    int page = 1,
    int size = 10,
    bool force = false,
  }) async {
    final key = CacheKeys.essayList(page, size);
    if (!force) {
      final cached = memory.get<PageResult<Essay>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.essays(page: page, size: size);
    memory.put(key, fresh, ttl: const Duration(minutes: 2));
    return fresh;
  }

  Future<Essay> detail(int id, {bool force = false}) async {
    final key = CacheKeys.essayDetail(id);
    if (!force) {
      final cached = memory.get<Essay>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.essay(id);
    memory.put(key, fresh, ttl: const Duration(minutes: 2));
    return fresh;
  }

  Future<List<EssayComment>> comments(int essayId, {bool force = false}) async {
    final key = 'essay.comments.$essayId.v1';
    if (!force) {
      final cached = memory.get<List<EssayComment>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.essayComments(essayId);
    memory.put(key, fresh, ttl: const Duration(seconds: 30));
    return fresh;
  }

  Future<EssayComment> postComment({
    required int essayId,
    required int userId,
    required String content,
    int? parentCommentId,
  }) async {
    final comment = await api.postEssayComment(
      essayId: essayId,
      userId: userId,
      content: content,
      parentCommentId: parentCommentId,
    );
    memory.remove('essay.comments.$essayId.v1');
    return comment;
  }

  Future<void> like({
    required int essayId,
    required int userId,
    required bool isLike,
  }) async {
    await api.likeEssay(essayId: essayId, userId: userId, isLike: isLike);
    memory.remove(CacheKeys.essayDetail(essayId));
  }
}
