import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model/blog.dart';
import '../../data/model/comment.dart';
import '../../data/repo/blog_repository.dart';

class ArticleData {
  const ArticleData({
    required this.blog,
    required this.comments,
    required this.related,
  });

  final Blog blog;
  final List<Comment> comments;
  final List<Blog> related;
}

final articleProvider =
    FutureProvider.autoDispose.family<ArticleData, int>((ref, id) async {
  final repository = ref.watch(blogRepositoryProvider);

  Future<List<Blog>> loadRelated() async {
    try {
      return await repository.related(id);
    } catch (_) {
      return const <Blog>[];
    }
  }

  final (blog, comments, related) = await (
    repository.blogDetail(id),
    repository.comments(id),
    loadRelated(),
  ).wait;

  return ArticleData(
    blog: blog,
    comments: comments,
    related: related,
  );
});
