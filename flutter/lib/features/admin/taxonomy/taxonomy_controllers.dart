import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/admin_stats.dart';
import '../../../data/model/blog.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminTagsController, AdminListState<TagBlogCount>>
adminTagsProvider =
    NotifierProvider<AdminTagsController, AdminListState<TagBlogCount>>(
      AdminTagsController.new,
    );

class AdminTagsController extends AdminListController<TagBlogCount> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<TagBlogCount>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).tagsWithCount();
    return AdminPage<TagBlogCount>(items: items);
  }

  Future<void> save(int? id, String name) async {
    await ref.read(adminRepositoryProvider).saveTag(id, name.trim());
    await refresh();
  }

  Future<void> delete(TagBlogCount tag) async {
    await ref.read(adminRepositoryProvider).deleteTag(tag.id);
    removeWhere((item) => item.id == tag.id);
  }
}

final NotifierProvider<AdminTypesController, AdminListState<BlogType>>
adminTypesProvider =
    NotifierProvider<AdminTypesController, AdminListState<BlogType>>(
      AdminTypesController.new,
    );

class AdminTypesController extends AdminListController<BlogType> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<BlogType>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).fullTypes();
    return AdminPage<BlogType>(items: items);
  }

  Future<void> save(int? id, String name, String? picUrl) async {
    await ref.read(adminRepositoryProvider).saveType(id, name.trim(), picUrl);
    await refresh();
  }

  Future<void> delete(BlogType type) async {
    await ref.read(adminRepositoryProvider).deleteType(type.id);
    removeWhere((item) => item.id == type.id);
  }

  Future<String?> uploadImage(XFile file) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .uploadFile(file, namespace: 'blog/type');
    return result.ok ? result.url : null;
  }
}
