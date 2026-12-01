import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/blog.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminBlogsController, AdminListState<Blog>>
adminBlogsProvider =
    NotifierProvider<AdminBlogsController, AdminListState<Blog>>(
      AdminBlogsController.new,
    );

class AdminBlogsController extends AdminListController<Blog> {
  @override
  bool get remoteSearch => true;

  @override
  Future<AdminPage<Blog>> fetchPage(int page, String keyword) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .blogs(page: page, pageSize: pageSize, title: keyword);
    return AdminPage<Blog>(
      items: result.content,
      page: page,
      totalPages: result.totalPages,
    );
  }

  Future<void> togglePublished(Blog blog) async {
    await ref.read(adminRepositoryProvider).toggleBlogPublished(blog);
    setItems(
      state.items
          .map(
            (item) => item.id == blog.id
                ? item.copyWith(published: !blog.published)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> toggleRecommend(Blog blog) async {
    await ref
        .read(adminRepositoryProvider)
        .recommendBlog(blog.id, !blog.recommend);
    setItems(
      state.items
          .map(
            (item) => item.id == blog.id
                ? item.copyWith(recommend: !blog.recommend)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> delete(Blog blog) async {
    await ref.read(adminRepositoryProvider).deleteBlog(blog.id);
    removeWhere((item) => item.id == blog.id);
  }
}
