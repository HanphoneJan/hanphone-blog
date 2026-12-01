import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/doc.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminDocsController, AdminListState<Doc>>
adminDocsProvider = NotifierProvider<AdminDocsController, AdminListState<Doc>>(
  AdminDocsController.new,
);

class AdminDocsController extends AdminListController<Doc> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<Doc>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).docs();
    return AdminPage<Doc>(items: items);
  }

  Future<void> save(Doc doc) async {
    await ref.read(adminRepositoryProvider).saveDoc(doc);
    await refresh();
  }

  Future<void> delete(Doc doc) async {
    await ref.read(adminRepositoryProvider).deleteDoc(doc.id);
    removeWhere((item) => item.id == doc.id);
  }

  Future<void> togglePublished(Doc doc) async {
    await ref
        .read(adminRepositoryProvider)
        .publishDoc(doc.id, doc.published != true);
    setItems(
      state.items
          .map(
            (item) => item.id == doc.id
                ? item.copyWith(published: doc.published != true)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> toggleRecommend(Doc doc) async {
    await ref
        .read(adminRepositoryProvider)
        .recommendDoc(doc.id, !doc.recommend);
    setItems(
      state.items
          .map(
            (item) => item.id == doc.id
                ? item.copyWith(recommend: !doc.recommend)
                : item,
          )
          .toList(growable: false),
    );
  }
}
