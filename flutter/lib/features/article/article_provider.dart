import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/model/blog.dart';
import '../../data/model/comment.dart';
import '../../data/repo/blog_repository.dart';

class ArticleData {
  const ArticleData({
    required this.blog,
    required this.comments,
    required this.related,
    required this.bookmarked,
  });

  final Blog blog;
  final List<Comment> comments;
  final List<Blog> related;
  final bool bookmarked;
}

final articleProvider =
    FutureProvider.autoDispose.family<ArticleData, int>((ref, id) async {
  final repository = ref.watch(blogRepositoryProvider);
  final session = ref.watch(authControllerProvider);

  Future<List<Blog>> loadRelated() async {
    try {
      return await repository.related(id);
    } catch (_) {
      return const <Blog>[];
    }
  }

  Future<bool> loadBookmark() async {
    if (session?.user == null) return false;
    try {
      final status = await repository.bookmarkStatus('BLOG', '$id');
      return status.bookmarked;
    } catch (_) {
      return false;
    }
  }

  final (blog, comments, related, bookmarked) = await (
    repository.blogDetail(id),
    repository.comments(id),
    loadRelated(),
    loadBookmark(),
  ).wait;

  return ArticleData(
    blog: blog,
    comments: comments,
    related: related,
    bookmarked: bookmarked,
  );
});
