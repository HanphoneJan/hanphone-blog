import '../../core/utils/json.dart';

import '../../core/i18n/l10n.dart';

class Message {
  const Message({
    required this.id,
    this.nickname = '匿名',
    this.avatar,
    this.content = '',
    this.createTime,
    this.adminMessage = false,
    this.parentMessage,
  });

  final int id;
  final String nickname;
  final String? avatar;
  final String content;
  final DateTime? createTime;
  final bool adminMessage;
  final Message? parentMessage;

  factory Message.fromJson(Map<String, dynamic> json) {
    final rawParent = json['parentMessage'];
    return Message(
      id: asInt(json['id']),
      nickname: asString(json['nickname']) ?? L10n.tr('匿名'),
      avatar: asString(json['avatar']),
      content: asString(json['content']) ?? '',
      createTime: parseApiDate(json['createTime']),
      adminMessage: asBool(json['adminMessage']),
      parentMessage: rawParent is Map
          ? Message.fromJson(asMap(rawParent))
          : null,
    );
  }
}
