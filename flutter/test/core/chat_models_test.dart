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
}
