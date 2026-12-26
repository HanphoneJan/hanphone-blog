import '../../core/utils/json.dart';
import '../../core/i18n/l10n.dart';
import 'call.dart';

enum ChatConnectionState { disconnected, connecting, connected, error }

/// 本地乐观消息状态。
enum ChatSendState { sent, sending, failed }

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
    this.clientTempId,
    this.sendState = ChatSendState.sent,
  });

  final int id;
  final int? userId;
  final String nickname;
  final String? avatar;
  final String content;
  final bool fromAi;
  final String timestamp;

  /// 仅用于 AI 流式临时气泡。
  final String? tempId;

  /// 用户乐观消息与服务端回执匹配用；确认后保留以保证列表 key 稳定。
  final String? clientTempId;
  final ChatSendState sendState;
  bool get isPending => sendState == ChatSendState.sending;
  bool get isFailed => sendState == ChatSendState.failed;

  DateTime? get time => DateTime.tryParse(timestamp)?.toLocal();

  bool isMine(int? myUserId) =>
      userId != null && myUserId != null && userId == myUserId;

  PublicChatMessage copyWith({
    String? content,
    String? tempId,
    bool clearTempId = false,
    ChatSendState? sendState,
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
      clientTempId: clientTempId,
      sendState: sendState ?? this.sendState,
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

/// 私信附件消息的 `meta`（文件信息，camelCase）。
class FileMessageMeta {
  const FileMessageMeta({
    required this.fileId,
    required this.name,
    required this.size,
    this.mime = '',
    this.image = false,
    this.width,
    this.height,
  });

  final String fileId;
  final String name;
  final int size;
  final String mime;
  final bool image;
  final int? width;
  final int? height;

  factory FileMessageMeta.fromJson(Map<String, dynamic> json) {
    final rawWidth = json['width'];
    final rawHeight = json['height'];
    final width = rawWidth == null ? null : asInt(rawWidth);
    final height = rawHeight == null ? null : asInt(rawHeight);
    return FileMessageMeta(
      fileId: asString(json['fileId']) ?? '',
      name: asString(json['name']) ?? '',
      size: asInt(json['size']),
      mime: asString(json['mime']) ?? '',
      image: asBool(json['image']),
      width: width != null && width > 0 ? width : null,
      height: height != null && height > 0 ? height : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'fileId': fileId,
    'name': name,
    'size': size,
    'mime': mime,
    'image': image,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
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
    this.fileMeta,
    this.clientTempId,
    this.sendState = ChatSendState.sent,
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
  final FileMessageMeta? fileMeta;
  final String? clientTempId;
  final ChatSendState sendState;
  bool get isPending => sendState == ChatSendState.sending;
  bool get isFailed => sendState == ChatSendState.failed;

  bool get isCallRecord => kind == 'call';
  bool get isFileRecord => kind == 'file';

  DateTime? get time => DateTime.tryParse(timestamp)?.toLocal();

  bool isMine(int? myUserId) => myUserId != null && senderId == myUserId;

  PrivateChatMessage copyWith({
    bool? isRead,
    String? content,
    String? clientTempId,
    ChatSendState? sendState,
  }) {
    return PrivateChatMessage(
      id: id,
      senderId: senderId,
      receiverId: receiverId,
      content: content ?? this.content,
      timestamp: timestamp,
      isRead: isRead ?? this.isRead,
      toAi: toAi,
      fromAi: fromAi,
      kind: kind,
      meta: meta,
      fileMeta: fileMeta,
      clientTempId: clientTempId ?? this.clientTempId,
      sendState: sendState ?? this.sendState,
    );
  }

  factory PrivateChatMessage.fromJson(Map<String, dynamic> json) {
    final rawMeta = asMap(json['meta']);
    final rawKind = (asString(json['kind']) ?? 'text').trim();
    final kind = rawKind.isEmpty ? 'text' : rawKind;
    final fileId = asString(rawMeta['fileId'])?.trim() ?? '';
    final hasFileMeta = fileId.isNotEmpty;
    final fileMeta = hasFileMeta ? FileMessageMeta.fromJson(rawMeta) : null;
    // 通话记录保留 CallMessageMeta（媒体/状态/时长）；文件消息的 meta 不再
    // 误解析成没有 callId 的 CallMessageMeta；旧缓存缺 meta 时两者都为 null。
    final CallMessageMeta? meta;
    if (rawMeta.isEmpty || (hasFileMeta && kind != 'call')) {
      meta = null;
    } else {
      meta = CallMessageMeta.fromJson(rawMeta);
    }
    return PrivateChatMessage(
      id: asInt(json['id']),
      senderId: asInt(json['senderId']),
      receiverId: asInt(json['receiverId']),
      content: asString(json['content']) ?? '',
      timestamp: asString(json['timestamp']) ?? '',
      isRead: asBool(json['isRead']),
      toAi: asBool(json['toAi']),
      fromAi: asBool(json['fromAi']),
      kind: kind,
      meta: meta,
      fileMeta: fileMeta,
    );
  }

  Map<String, dynamic> toJson() {
    final metaJson = <String, dynamic>{
      if (meta != null) ...meta!.toJson(),
      if (fileMeta != null) ...fileMeta!.toJson(),
    };
    return <String, dynamic>{
      'id': id,
      'senderId': senderId,
      'receiverId': receiverId,
      'content': content,
      'timestamp': timestamp,
      'isRead': isRead,
      'toAi': toAi,
      'fromAi': fromAi,
      'kind': kind,
      if (metaJson.isNotEmpty) 'meta': metaJson,
    };
  }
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
