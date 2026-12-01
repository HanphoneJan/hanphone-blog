import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/essay.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminEssaysController, AdminListState<Essay>>
adminEssaysProvider =
    NotifierProvider<AdminEssaysController, AdminListState<Essay>>(
      AdminEssaysController.new,
    );

class AdminEssaysController extends AdminListController<Essay> {
  @override
  Future<AdminPage<Essay>> fetchPage(int page, String keyword) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .essays(page: page, pageSize: pageSize);
    return AdminPage<Essay>(
      items: result.content,
      page: page,
      totalPages: result.totalPages,
    );
  }

  Future<void> togglePublished(Essay essay) async {
    await ref
        .read(adminRepositoryProvider)
        .publishEssay(essay.id, essay.published != true);
    setItems(
      state.items
          .map(
            (item) => item.id == essay.id
                ? item.copyWith(published: essay.published != true)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> toggleRecommend(Essay essay) async {
    await ref
        .read(adminRepositoryProvider)
        .recommendEssay(essay.id, !essay.recommend);
    setItems(
      state.items
          .map(
            (item) => item.id == essay.id
                ? item.copyWith(recommend: !essay.recommend)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> delete(Essay essay) async {
    await ref.read(adminRepositoryProvider).deleteEssay(essay.id);
    removeWhere((item) => item.id == essay.id);
  }
}
