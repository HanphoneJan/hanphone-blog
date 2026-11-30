import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/features/home/home_data.dart';

void main() {
  test('首页缓存可往返序列化', () {
    final source = <String, dynamic>{
      'stats': <String, dynamic>{
        'blogCount': 128,
        'essayCount': 42,
        'projectCount': 7,
        'messageCount': 9,
        'docCount': 3,
      },
      'blogs': <Object?>[
        <String, dynamic>{
          'id': 1,
          'title': '第一篇',
          'description': '摘要',
          'views': 10,
          'recommend': true,
          'createTime': 1735689600000,
          'type': <String, dynamic>{
            'id': 2,
            'name': '技术',
            'pic_url': 'https://example.com/cover.jpg',
          },
          'tags': <Object?>[
            <String, dynamic>{'id': 1, 'name': 'Flutter'},
          ],
        },
        <String, dynamic>{'id': 2, 'title': '第二篇'},
      ],
      'cachedAt': 1735689600000,
    };

    final data = HomeData.fromJson(source);
    expect(data.stats.blogCount, 128);
    expect(data.blogs, hasLength(2));
    expect(data.blogs.first.title, '第一篇');
    expect(data.blogs.first.recommend, isTrue);
    expect(data.blogs.first.type?.name, '技术');
    expect(data.blogs.first.coverUrl, 'https://example.com/cover.jpg');
    expect(data.blogs.first.tags.single.name, 'Flutter');
    expect(data.cachedAt, isNotNull);

    final roundTrip = HomeData.fromJson(data.toJson());
    expect(roundTrip.blogs, hasLength(2));
    expect(roundTrip.blogs.first.createTime?.millisecondsSinceEpoch,
        1735689600000);
    expect(roundTrip.stats.docCount, 3);
  });
}
