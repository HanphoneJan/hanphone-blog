import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/comment.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminCommentsController, AdminListState<Comment>>
adminCommentsProvider =
    NotifierProvider<AdminCommentsController, AdminListState<Comment>>(
      AdminCommentsController.new,
    );

class AdminCommentsController extends AdminListController<Comment> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<Comment>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).comments();
    return AdminPage<Comment>(items: items);
  }

  Future<void> delete(Comment comment) async {
    await ref.read(adminRepositoryProvider).deleteComment(comment.id);
    removeWhere((item) => item.id == comment.id);
  }
}
