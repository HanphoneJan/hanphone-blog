import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../data/model/user.dart';
import '../../../data/repo/admin_repository.dart';
import '../../../data/repo/file_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminUsersController, AdminListState<User>>
adminUsersProvider =
    NotifierProvider<AdminUsersController, AdminListState<User>>(
      AdminUsersController.new,
    );

class AdminUsersController extends AdminListController<User> {
  @override
  bool get paged => false;

  int? get selfId => ref.read(authControllerProvider)?.user?.id;

  bool isProtected(User user) => user.id == 1 || user.id == selfId;

  @override
  Future<AdminPage<User>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).users();
    return AdminPage<User>(items: items);
  }

  Future<bool> saveProfile(
    User user, {
    required String nickname,
    required String email,
    required String avatar,
  }) async {
    final updated = await ref.read(adminRepositoryProvider).saveUser(
      <String, Object?>{
        'id': user.id,
        'nickname': nickname.trim(),
        'email': email.trim(),
        'avatar': avatar.trim(),
      },
    );
    if (user.id == selfId) {
      await ref.read(authControllerProvider.notifier).updateUser(updated);
    }
    setItems(
      state.items
          .map((item) => item.id == user.id ? updated : item)
          .toList(growable: false),
    );
    return true;
  }

  Future<void> setAdmin(User user, bool admin) async {
    if (isProtected(user)) return;
    final type = admin ? '1' : '0';
    await ref.read(adminRepositoryProvider).saveUser(<String, Object?>{
      'id': user.id,
      'type': type,
    });
    setItems(
      state.items
          .map(
            (item) => item.id == user.id
                ? User(
                    id: item.id,
                    nickname: item.nickname,
                    username: item.username,
                    avatar: item.avatar,
                    type: type,
                    email: item.email,
                  )
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> resetPassword(User user, String password) async {
    await ref
        .read(adminRepositoryProvider)
        .resetUserPassword(user.id, password);
  }

  Future<void> delete(User user) async {
    if (isProtected(user)) return;
    await ref.read(adminRepositoryProvider).deleteUser(user.id);
    removeWhere((item) => item.id == user.id);
  }

  Future<void> uploadAvatar(
    XFile file,
    void Function(String url) onDone,
  ) async {
    final url = await ref.read(fileRepositoryProvider).uploadAvatar(file);
    onDone(url);
  }
}
