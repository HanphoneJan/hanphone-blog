import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/blog_api.dart';
import '../model/friend_link.dart';
import '../model/message.dart';
import 'blog_repository.dart';

final Provider<CommunityRepository> communityRepositoryProvider =
    Provider<CommunityRepository>(
  (ref) => CommunityRepository(ref.watch(blogApiProvider)),
);

class CommunityRepository {
  const CommunityRepository(this.api);

  final BlogApi api;

  Future<List<Message>> messages() => api.messages();

  Future<Message> postMessage({
    required String nickname,
    required String content,
    String avatar = '',
    int? parentId,
  }) {
    return api.postMessage(
      nickname: nickname,
      content: content,
      avatar: avatar,
      parentId: parentId,
    );
  }

  Future<List<FriendLink>> friendLinks() => api.friendLinks();

  Future<FriendLink> applyFriendLink({
    required String name,
    required String url,
    required String description,
    String? avatar,
    String? applyText,
  }) {
    return api.applyFriendLink(
      name: name,
      url: url,
      description: description,
      avatar: avatar,
      applyText: applyText,
    );
  }
}
