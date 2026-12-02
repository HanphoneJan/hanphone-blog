import '../../core/utils/json.dart';
import 'user.dart';

/// 文章评论。`parentComment` 被后端忽略，回复关系由 `parentId` 请求参数决定。

import '../../core/i18n/l10n.dart';

class Comment {
  const Comment({
    required this.id,
    this.userId,
    this.nickname = '匿名',
    this.avatar,
    this.content = '',
    this.createTime,
    this.adminComment = false,
    this.blogTitle,
  });

  final int id;
  final int? userId;
  final String nickname;
  final String? avatar;
  final String content;
  final DateTime? createTime;
  final bool adminComment;

  /// 管理端评论列表会内嵌 `blog.title`。
  final String? blogTitle;

  factory Comment.fromJson(Map<String, dynamic> json) {
    final rawBlog = json['blog'];
    return Comment(
      id: asInt(json['id']),
      userId: json['userId'] == null ? null : asInt(json['userId']),
      nickname: asString(json['nickname']) ?? L10n.tr('匿名'),
      avatar: asString(json['avatar']),
      content: asString(json['content']) ?? '',
      createTime: parseApiDate(json['createTime']),
      adminComment: asBool(json['adminComment']),
      blogTitle: rawBlog is Map ? asString(asMap(rawBlog)['title']) : null,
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
      parentCommentId: json['parentCommentId'] == null
          ? null
          : asInt(json['parentCommentId']),
    );
  }
}
