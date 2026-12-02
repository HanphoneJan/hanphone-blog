import '../../core/utils/json.dart';

/// 站内通知。`type`：BLOG_COMMENT / ESSAY_COMMENT；
/// `targetType`：BLOG / ESSAY；JSON 字段名就是 `read`。

import '../../core/i18n/l10n.dart';

class NotificationItem {
  const NotificationItem({
    required this.id,
    this.type = '',
    this.actorId,
    this.actorName,
    this.actorAvatar,
    this.targetType = '',
    this.targetId = 0,
    this.parentId,
    this.excerpt,
    this.url,
    this.read = false,
    this.createTime,
  });

  final int id;
  final String type;
  final int? actorId;
  final String? actorName;
  final String? actorAvatar;
  final String targetType;
  final int targetId;
  final int? parentId;
  final String? excerpt;
  final String? url;
  final bool read;
  final DateTime? createTime;

  String get title => switch (type) {
    'BLOG_COMMENT' => L10n.tr('评论了你的文章'),
    'ESSAY_COMMENT' => L10n.tr('评论了你的随笔'),
    _ => L10n.tr('新通知'),
  };

  NotificationItem copyWith({bool? read}) {
    return NotificationItem(
      id: id,
      type: type,
      actorId: actorId,
      actorName: actorName,
      actorAvatar: actorAvatar,
      targetType: targetType,
      targetId: targetId,
      parentId: parentId,
      excerpt: excerpt,
      url: url,
      read: read ?? this.read,
      createTime: createTime,
    );
  }

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: asInt(json['id']),
      type: asString(json['type']) ?? '',
      actorId: json['actorId'] == null ? null : asInt(json['actorId']),
      actorName: asString(json['actorName']),
      actorAvatar: asString(json['actorAvatar']),
      targetType: asString(json['targetType']) ?? '',
      targetId: asInt(json['targetId']),
      parentId: json['parentId'] == null ? null : asInt(json['parentId']),
      excerpt: asString(json['excerpt']),
      url: asString(json['url']),
      read: asBool(json['read']),
      createTime: parseApiDate(json['createTime']),
    );
  }
}

class NotificationPage {
  const NotificationPage({
    this.items = const <NotificationItem>[],
    this.page = 1,
    this.size = 20,
    this.total = 0,
    this.unread = 0,
  });

  final List<NotificationItem> items;
  final int page;
  final int size;
  final int total;
  final int unread;

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    return NotificationPage(
      items: asList(json['items'], NotificationItem.fromJson),
      page: asInt(json['page'], 1),
      size: asInt(json['size'], 20),
      total: asInt(json['total']),
      unread: asInt(json['unread']),
    );
  }
}
