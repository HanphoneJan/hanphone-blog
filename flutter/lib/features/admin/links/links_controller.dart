import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/model/friend_link.dart';
import '../../../data/repo/admin_repository.dart';
import '../list_controller.dart';

final NotifierProvider<AdminLinksController, AdminListState<FriendLink>>
adminLinksProvider =
    NotifierProvider<AdminLinksController, AdminListState<FriendLink>>(
      AdminLinksController.new,
    );

class AdminLinksController extends AdminListController<FriendLink> {
  @override
  bool get paged => false;

  @override
  Future<AdminPage<FriendLink>> fetchPage(int page, String keyword) async {
    final items = await ref.read(adminRepositoryProvider).friendLinks();
    return AdminPage<FriendLink>(items: items);
  }

  Future<void> save(FriendLink link) async {
    await ref.read(adminRepositoryProvider).saveFriendLink(link);
    await refresh();
  }

  Future<void> delete(FriendLink link) async {
    await ref.read(adminRepositoryProvider).deleteFriendLink(link.id);
    removeWhere((item) => item.id == link.id);
  }

  Future<void> togglePublished(FriendLink link) async {
    await ref
        .read(adminRepositoryProvider)
        .publishFriendLink(link.id, link.published != true);
    setItems(
      state.items
          .map(
            (item) => item.id == link.id
                ? item.copyWith(published: link.published != true)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<void> toggleRecommend(FriendLink link) async {
    await ref
        .read(adminRepositoryProvider)
        .recommendFriendLink(link.id, !link.recommend);
    setItems(
      state.items
          .map(
            (item) => item.id == link.id
                ? item.copyWith(recommend: !link.recommend)
                : item,
          )
          .toList(growable: false),
    );
  }

  Future<String?> uploadImage(XFile file, {required bool avatar}) async {
    final result = await ref
        .read(adminRepositoryProvider)
        .uploadFile(file, namespace: 'blog/friendlink');
    return result.ok ? result.url : null;
  }
}
