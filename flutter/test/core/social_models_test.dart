import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/bookmark.dart';
import 'package:hanphone_blog/data/model/login_session.dart';
import 'package:hanphone_blog/data/model/notification.dart';

void main() {
  test('通知：可空字段为 null 时不崩', () {
    final item = NotificationItem.fromJson(<String, dynamic>{
      'id': 7,
      'type': 'BLOG_COMMENT',
      'actorId': null,
      'actorName': null,
      'actorAvatar': null,
      'targetType': 'BLOG',
      'targetId': 12,
      'parentId': null,
      'excerpt': null,
      'url': null,
      'read': true,
      'createTime': null,
    });
    expect(item.id, 7);
    expect(item.actorName, isNull);
    expect(item.excerpt, isNull);
    expect(item.read, isTrue);
    expect(item.title, '评论了你的文章');
    expect(item.copyWith(read: false).read, isFalse);
  });

  test('通知分页解析 unread', () {
    final page = NotificationPage.fromJson(<String, dynamic>{
      'items': <Object?>[
        <String, dynamic>{'id': 1, 'targetType': 'ESSAY', 'targetId': 2},
      ],
      'page': 2,
      'size': 20,
      'total': 21,
      'unread': 3,
    });
    expect(page.items, hasLength(1));
    expect(page.page, 2);
    expect(page.unread, 3);
  });

  test('登录设备解析', () {
    final session = LoginSession.fromJson(<String, dynamic>{
      'sid': 's1',
      'deviceName': 'Linux',
      'ip': '1.2.3.4',
      'active': true,
      'current': true,
      'createdAt': 1735689600000,
    });
    expect(session.title, 'Linux');
    expect(session.active, isTrue);
    expect(session.current, isTrue);
    expect(session.createdAt?.millisecondsSinceEpoch, 1735689600000);
  });

  test('收藏 id / 类型标签', () {
    const item = BookmarkItem(type: 'DOC', key: 'notes.md', title: '笔记');
    expect(item.id, 'DOC:notes.md');
    expect(item.typeLabel, '文档');
  });
}
