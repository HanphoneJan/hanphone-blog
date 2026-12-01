import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/project.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminProjectsController, AdminListState<Project>>
adminProjectsProvider =
    NotifierProvider<AdminProjectsController, AdminListState<Project>>(
      AdminProjectsController.new,
    );

class AdminProjectsController extends AdminListController<Project> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<Project>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).projects();
    return AdminPage<Project>(items: items);
  }

  Future<void> save(Project project) async {
    await ref.read(adminRepositoryProvider).saveProject(project);
    await refresh();
  }

  Future<void> delete(Project project) async {
    await ref.read(adminRepositoryProvider).deleteProject(project.id);
    removeWhere((item) => item.id == project.id);
  }

  Future<void> togglePublished(Project project) async {
    await ref
        .read(adminRepositoryProvider)
        .publishProject(project.id, project.published != true);
    setItems(
      state.items
          .map(
            (item) => item.id == project.id
                ? item.copyWith(published: project.published != true)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> toggleRecommend(Project project) async {
    await ref
        .read(adminRepositoryProvider)
        .recommendProject(project.id, !project.recommend);
    setItems(
      state.items
          .map(
            (item) => item.id == project.id
                ? item.copyWith(recommend: !project.recommend)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<String?> uploadImage(XFile file) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .uploadFile(file, namespace: 'blog/project');
    return result.ok ? result.url : null;
  }
}
