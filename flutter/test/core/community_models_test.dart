import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/friend_link.dart';
import 'package:hanphone_blog/data/model/hot.dart';
import 'package:hanphone_blog/data/model/message.dart';

void main() {
  group('热点', () {
    test('总览与条目可空字段', () {
      final overview = HotOverview.fromJson(<String, dynamic>{
        'updatedAt': '2026-12-01T00:00:00Z',
        'sourceTotal': 10,
        'sourceHealthy': 9,
        'itemTotal': 100,
        'categories': <Object?>[
          <String, dynamic>{'key': 'github', 'label': 'GitHub', 'count': 20},
        ],
        'topItems': <Object?>[
          <String, dynamic>{
            'sourceKey': 'github',
            'title': 'Title',
            'titleZh': '中文标题',
            'summaryZh': null,
            'url': 'https://example.com',
            'score': 12.5,
            'rank': 1,
            'publishedAt': null,
          },
        ],
      });
      expect(overview.sourceHealthy, 9);
      expect(overview.categories.single.label, 'GitHub');
      expect(overview.topItems.single.displayTitle, '中文标题');
      expect(overview.topItems.single.score, 12.5);
      expect(overview.updatedAt, isNotNull);
    });

    test('榜单行 scores 与空值', () {
      final row = ModelBenchmarkRow.fromJson(<String, dynamic>{
        'modelKey': 'gpt-x',
        'displayName': 'GPT-X',
        'vendor': null,
        'scores': <String, dynamic>{'aa': 60.5, 'swe': 40},
        'inputPrice': 1.5,
        'outputPrice': null,
        'contextWindow': 128000,
      });
      expect(row.vendorLabel, '未知厂商');
      expect(row.scores['aa'], 60.5);
      expect(row.scores['swe'], 40.0);
      expect(row.outputPrice, isNull);
      expect(row.contextWindow, 128000);
    });

    test('对比与趋势解析', () {
      final compare = ModelCompare.fromJson(<String, dynamic>{
        'models': <Object?>[
          <String, dynamic>{'modelKey': 'a', 'displayName': 'A'},
        ],
        'benchmarks': <Object?>[
          <String, dynamic>{
            'key': 'aa',
            'name': 'AA',
            'higherIsBetter': true,
            'unit': '分',
          },
        ],
      });
      expect(compare.models, hasLength(1));
      expect(compare.benchmarks.single.unit, '分');

      final trend = LeaderboardTrend.fromJson(<String, dynamic>{
        'modality': 'text',
        'series': <Object?>[
          <String, dynamic>{
            'key': 'a',
            'label': 'A',
            'points': <Object?>[
              <String, dynamic>{'date': '2026-11-01', 'score': 1.0},
            ],
          },
        ],
      });
      expect(trend.series.single.points.single.score, 1.0);
    });
  });

  test('留言的父子关系', () {
    final message = Message.fromJson(<String, dynamic>{
      'id': 2,
      'nickname': '匿名用户',
      'content': '回复内容',
      'parentMessage': <String, dynamic>{
        'id': 1,
        'nickname': '原楼主',
        'content': '原留言',
      },
    });
    expect(message.id, 2);
    expect(message.parentMessage?.nickname, '原楼主');
    expect(message.parentMessage?.parentMessage, isNull);
  });

  test('友链跳转地址优先 linkUrl', () {
    const link = FriendLink(id: 1, url: 'https://a.com', linkUrl: 'https://b.com');
    expect(link.targetUrl, 'https://b.com');
    const fallback = FriendLink(id: 2, url: 'https://a.com');
    expect(fallback.targetUrl, 'https://a.com');
  });
}
