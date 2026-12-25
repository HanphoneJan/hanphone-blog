import '../../core/utils/json.dart';
import '../../core/i18n/l10n.dart';
import 'call.dart';

enum ChatConnectionState { disconnected, connecting, connected, error }

/// 公共聊天室消息：字段是 **snake_case**（user_id / from_ai）。
class PublicChatMessage {
  const PublicChatMessage({
    this.id = 0,
    this.userId,
    this.nickname = '匿名',
    this.avatar,
    this.content = '',
    this.fromAi = false,
    this.timestamp = '',
    this.tempId,
  });

  final int id;
  final int? userId;
  final String nickname;
  final String? avatar;
  final String content;
  final bool fromAi;
  final String timestamp;
  final String? tempId;

  DateTime? get time => DateTime.tryParse(timestamp)?.toLocal();

  bool isMine(int? myUserId) =>
      userId != null && myUserId != null && userId == myUserId;

  PublicChatMessage copyWith({
    String? content,
    String? tempId,
    bool clearTempId = false,
  }) {
    return PublicChatMessage(
      id: id,
      userId: userId,
      nickname: nickname,
      avatar: avatar,
      content: content ?? this.content,
      fromAi: fromAi,
      timestamp: timestamp,
      tempId: clearTempId ? null : (tempId ?? this.tempId),
    );
  }

  factory PublicChatMessage.fromJson(Map<String, dynamic> json) {
    return PublicChatMessage(
      id: asInt(json['id']),
      userId: json['user_id'] == null ? null : asInt(json['user_id']),
      nickname: asString(json['nickname']) ?? L10n.tr('匿名'),
      avatar: asString(json['avatar']),
      content: asString(json['content']) ?? '',
      fromAi: asBool(json['from_ai']),
      timestamp: asString(json['timestamp']) ?? '',
      tempId: asString(json['tempId']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'user_id': userId,
    'nickname': nickname,
    'avatar': avatar,
    'content': content,
    'from_ai': fromAi,
    'timestamp': timestamp,
    'tempId': tempId,
  };
}

/// 私信：字段是 **camelCase**（senderId / isRead）。
class PrivateChatMessage {
  const PrivateChatMessage({
    this.id = 0,
    this.senderId = 0,
    this.receiverId = 0,
    this.content = '',
    this.timestamp = '',
    this.isRead = false,
    this.toAi = false,
    this.fromAi = false,
    this.kind = 'text',
    this.meta,
  });

  final int id;
  final int senderId;
  final int receiverId;
  final String content;
  final String timestamp;
  final bool isRead;
  final bool toAi;
  final bool fromAi;
  final String kind;
  final CallMessageMeta? meta;

  bool get isCallRecord => kind == 'call';

  DateTime? get time => DateTime.tryParse(timestamp)?.toLocal();

  bool isMine(int? myUserId) => myUserId != null && senderId == myUserId;

  PrivateChatMessage copyWith({bool? isRead}) {
    return PrivateChatMessage(
      id: id,
      senderId: senderId,
      receiverId: receiverId,
      content: content,
      timestamp: timestamp,
      isRead: isRead ?? this.isRead,
      toAi: toAi,
      fromAi: fromAi,
      kind: kind,
      meta: meta,
    );
  }

  factory PrivateChatMessage.fromJson(Map<String, dynamic> json) {
    final rawMeta = asMap(json['meta']);
    return PrivateChatMessage(
      id: asInt(json['id']),
      senderId: asInt(json['senderId']),
      receiverId: asInt(json['receiverId']),
      content: asString(json['content']) ?? '',
      timestamp: asString(json['timestamp']) ?? '',
      isRead: asBool(json['isRead']),
      toAi: asBool(json['toAi']),
      fromAi: asBool(json['fromAi']),
      kind: (asString(json['kind']) ?? 'text').isEmpty
          ? 'text'
          : (asString(json['kind']) ?? 'text'),
      meta: rawMeta.isEmpty ? null : CallMessageMeta.fromJson(rawMeta),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'senderId': senderId,
    'receiverId': receiverId,
    'content': content,
    'timestamp': timestamp,
    'isRead': isRead,
    'toAi': toAi,
    'fromAi': fromAi,
    'kind': kind,
    if (meta != null) 'meta': meta!.toJson(),
  };
}

class ChatUser {
  const ChatUser({
    this.id = 0,
    this.username = '',
    this.nickname = '',
    this.avatar,
    this.isOnline = false,
    this.lastSeenAt,
  });

  final int id;
  final String username;
  final String nickname;
  final String? avatar;
  final bool isOnline;
  final int? lastSeenAt;

  String get displayName => nickname.isNotEmpty
      ? nickname
      : (username.isNotEmpty ? username : '#$id');

  ChatUser copyWith({bool? isOnline}) {
    return ChatUser(
      id: id,
      username: username,
      nickname: nickname,
      avatar: avatar,
      isOnline: isOnline ?? this.isOnline,
      lastSeenAt: lastSeenAt,
    );
  }

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    return ChatUser(
      id: asInt(json['id']),
      username: asString(json['username']) ?? '',
      nickname: asString(json['nickname']) ?? '',
      avatar: asString(json['avatar']),
      isOnline: asBool(json['isOnline'] ?? json['is_online']),
      lastSeenAt: json['lastSeenAt'] == null ? null : asInt(json['lastSeenAt']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'isOnline': isOnline,
    'lastSeenAt': lastSeenAt,
  };
}

/// 私信历史 REST 的返回。
class ChatMessagesResponse {
  const ChatMessagesResponse({this.success = false, this.messages = const []});

  final bool success;
  final List<PrivateChatMessage> messages;

  factory ChatMessagesResponse.fromJson(Map<String, dynamic> json) {
    return ChatMessagesResponse(
      success: asBool(json['success']),
      messages: asList(json['messages'], PrivateChatMessage.fromJson),
    );
  }
}

class ChatUsersResponse {
  const ChatUsersResponse({this.success = false, this.users = const []});

  final bool success;
  final List<ChatUser> users;

  factory ChatUsersResponse.fromJson(Map<String, dynamic> json) {
    return ChatUsersResponse(
      success: asBool(json['success']),
      users: asList(json['users'], ChatUser.fromJson),
    );
  }
}

class ChatUnreadResponse {
  const ChatUnreadResponse({this.success = false, this.unread = const {}});

  final bool success;
  final Map<int, int> unread;

  factory ChatUnreadResponse.fromJson(Map<String, dynamic> json) {
    final map = <int, int>{};
    final raw = json['unread'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final entry = asMap(item);
        map[asInt(entry['userId'])] = asInt(entry['count']);
      }
    }
    return ChatUnreadResponse(success: asBool(json['success']), unread: map);
  }
}

class ChatAdminResponse {
  const ChatAdminResponse({this.success = false, this.user});

  final bool success;
  final ChatUser? user;

  factory ChatAdminResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['user'];
    return ChatAdminResponse(
      success: asBool(json['success']),
      user: raw is Map ? ChatUser.fromJson(asMap(raw)) : null,
    );
  }
}
