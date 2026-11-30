import '../../core/utils/json.dart';
import 'user.dart';

/// 文章评论。`parentComment` 被后端忽略，回复关系由 `parentId` 请求参数决定。
class Comment {
  const Comment({
    required this.id,
    this.userId,
    this.nickname = '匿名',
    this.avatar,
    this.content = '',
    this.createTime,
    this.adminComment = false,
  });

  final int id;
  final int? userId;
  final String nickname;
  final String? avatar;
  final String content;
  final DateTime? createTime;
  final bool adminComment;

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: asInt(json['id']),
      userId: json['userId'] == null ? null : asInt(json['userId']),
      nickname: asString(json['nickname']) ?? '匿名',
      avatar: asString(json['avatar']),
      content: asString(json['content']) ?? '',
      createTime: parseApiDate(json['createTime']),
      adminComment: asBool(json['adminComment']),
    );
  }
}

/// 随笔评论。`parentCommentId` 为楼层回复目标。
class EssayComment {
  const EssayComment({
    required this.id,
    this.user,
    this.content = '',
    this.createTime,
    this.adminComment = false,
    this.parentCommentId,
  });

  final int id;
  final User? user;
  final String content;
  final DateTime? createTime;
  final bool adminComment;
  final int? parentCommentId;

  factory EssayComment.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    return EssayComment(
      id: asInt(json['id']),
      user: rawUser is Map ? User.fromJson(asMap(rawUser)) : null,
      content: asString(json['content']) ?? '',
      createTime: parseApiDate(json['createTime']),
      adminComment: asBool(json['adminComment']),
      parentCommentId:
          json['parentCommentId'] == null ? null : asInt(json['parentCommentId']),
    );
  }
}
