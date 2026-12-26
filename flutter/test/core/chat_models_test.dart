import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/chat.dart';

void main() {
  test('公共聊天消息是 snake_case', () {
    final message = PublicChatMessage.fromJson(<String, dynamic>{
      'id': 1,
      'user_id': 7,
      'nickname': '寒枫',
      'avatar': 'https://example.com/a.png',
      'content': '你好',
      'from_ai': true,
      'timestamp': '2026-12-01T10:00:00Z',
    });
    expect(message.userId, 7);
    expect(message.fromAi, isTrue);
    expect(message.isMine(7), isTrue);
    expect(message.isMine(8), isFalse);
    expect(message.time, isNotNull);
    expect(message.toJson()['user_id'], 7);
  });

  test('私信是 camelCase，且可标记已读', () {
    final message = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 2,
      'senderId': 1000,
      'receiverId': 7,
      'content': '在吗',
      'timestamp': '2026-12-01T10:00:00Z',
      'isRead': false,
      'toAi': false,
      'fromAi': false,
    });
    expect(message.senderId, 1000);
    expect(message.isMine(1000), isTrue);
    expect(message.isRead, isFalse);
    expect(message.copyWith(isRead: true).isRead, isTrue);
    expect(message.toJson()['senderId'], 1000);
  });

  test('聊天用户与未读响应', () {
    final user = ChatUser.fromJson(<String, dynamic>{
      'id': 7,
      'username': 'hanphone',
      'nickname': '寒枫',
      'isOnline': true,
      'lastSeenAt': 1735689600000,
    });
    expect(user.displayName, '寒枫');
    expect(user.isOnline, isTrue);
    expect(user.copyWith(isOnline: false).isOnline, isFalse);

    final unread = ChatUnreadResponse.fromJson(<String, dynamic>{
      'success': true,
      'unread': <Object?>[
        <String, dynamic>{'userId': 7, 'count': 2},
        <String, dynamic>{'userId': 8, 'count': 1},
      ],
    });
    expect(unread.unread, <int, int>{7: 2, 8: 1});
  });

  test('私信历史响应', () {
    final response = ChatMessagesResponse.fromJson(<String, dynamic>{
      'success': true,
      'messages': <Object?>[
        <String, dynamic>{'id': 1, 'senderId': 1, 'receiverId': 2},
      ],
    });
    expect(response.success, isTrue);
    expect(response.messages, hasLength(1));
  });

  test('文件消息解析 kind / fileMeta 并往返', () {
    final message = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 11,
      'senderId': 7,
      'receiverId': 1000,
      'content': '[图片]',
      'timestamp': '2026-12-01T10:00:00Z',
      'isRead': false,
      'toAi': false,
      'fromAi': false,
      'kind': 'file',
      'meta': <String, dynamic>{
        'fileId': 'f_123',
        'name': 'photo.png',
        'size': 2048,
        'mime': 'image/png',
        'image': true,
        'width': 800,
        'height': 600,
      },
    });
    expect(message.isFileRecord, isTrue);
    expect(message.isCallRecord, isFalse);
    expect(message.meta, isNull);
    expect(message.fileMeta?.fileId, 'f_123');
    expect(message.fileMeta?.name, 'photo.png');
    expect(message.fileMeta?.size, 2048);
    expect(message.fileMeta?.mime, 'image/png');
    expect(message.fileMeta?.image, isTrue);
    expect(message.fileMeta?.width, 800);
    expect(message.fileMeta?.height, 600);

    final json = message.toJson();
    expect(json['kind'], 'file');
    final meta = json['meta'] as Map<String, dynamic>;
    expect(meta['fileId'], 'f_123');
    expect(meta['width'], 800);
    expect(meta.containsKey('durationSec'), isFalse);

    final parsed = PrivateChatMessage.fromJson(json);
    expect(parsed.fileMeta?.fileId, 'f_123');
    expect(parsed.fileMeta?.width, 800);
    expect(parsed.copyWith(isRead: true).fileMeta?.fileId, 'f_123');
  });

  test('非图片文件消息与旧缓存兼容', () {
    final pdf = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 12,
      'senderId': 1000,
      'receiverId': 7,
      'content': '[文件] report.pdf',
      'timestamp': '2026-12-01T10:00:00Z',
      'kind': 'file',
      'meta': <String, dynamic>{
        'fileId': 'f_456',
        'name': 'report.pdf',
        'size': 4096,
        'mime': 'application/pdf',
        'image': false,
      },
    });
    expect(pdf.fileMeta?.image, isFalse);
    expect(pdf.fileMeta?.width, isNull);
    expect(pdf.fileMeta?.height, isNull);
    final pdfJson = pdf.toJson();
    final pdfMeta = pdfJson['meta'] as Map<String, dynamic>;
    expect(pdfMeta.containsKey('width'), isFalse);
    final pdfRoundTrip = PrivateChatMessage.fromJson(pdfJson);
    expect(pdfRoundTrip.fileMeta?.name, 'report.pdf');

    // 旧缓存：kind=file 但没有 meta / fileId，不崩且仍显示占位文本。
    final legacy = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 13,
      'senderId': 7,
      'receiverId': 1000,
      'content': '[文件] old.txt',
      'timestamp': '2026-12-01T10:00:00Z',
      'kind': 'file',
    });
    expect(legacy.isFileRecord, isTrue);
    expect(legacy.fileMeta, isNull);
    expect(legacy.meta, isNull);
    expect(legacy.content, '[文件] old.txt');
    expect(legacy.toJson().containsKey('meta'), isFalse);

    // kind=file 但 meta 没有 fileId（旧缓存缺文件字段）。
    final legacyMeta = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 14,
      'senderId': 7,
      'receiverId': 1000,
      'content': '[文件] old.txt',
      'timestamp': '2026-12-01T10:00:00Z',
      'kind': 'file',
      'meta': <String, dynamic>{'foo': 'bar'},
    });
    expect(legacyMeta.fileMeta, isNull);
    expect(legacyMeta.content, '[文件] old.txt');
  });
}
