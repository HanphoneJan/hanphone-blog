import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/admin_insight.dart';
import 'package:hanphone_blog/data/model/admin_stats.dart';
import 'package:hanphone_blog/data/model/admin_visitor.dart';
import 'package:hanphone_blog/data/model/blog.dart';
import 'package:hanphone_blog/data/model/doc.dart';
import 'package:hanphone_blog/data/model/essay.dart';
import 'package:hanphone_blog/data/model/file_entry.dart';
import 'package:hanphone_blog/data/model/friend_link.dart';
import 'package:hanphone_blog/data/model/person_info.dart';
import 'package:hanphone_blog/data/model/project.dart';

void main() {
  test('Blog 解析后台字段', () {
    final blog = Blog.fromJson(<String, dynamic>{
      'id': 1,
      'title': 't',
      'flag': '转载',
      'commentabled': false,
      'published': true,
      'recommend': true,
      'shareStatement': true,
      'appreciation': 2,
      'tags': <dynamic>[
        <String, dynamic>{'id': 3, 'name': 'Dart'},
      ],
    });
    expect(blog.flag, '转载');
    expect(blog.commentabled, isFalse);
    expect(blog.published, isTrue);
    expect(blog.recommend, isTrue);
    expect(blog.shareStatement, isTrue);
    expect(blog.appreciation, 2);
    expect(blog.tags.single.id, 3);
  });

  test('Essay / Doc / FriendLink / Project 解析发布状态', () {
    expect(
      Essay.fromJson(<String, dynamic>{'id': 1, 'published': true}).published,
      isTrue,
    );
    final doc = Doc.fromJson(<String, dynamic>{
      'id': 9,
      'docId': 'doc-1',
      'published': false,
      'viewCount': 12,
    });
    expect(doc.id, 9);
    expect(doc.published, isFalse);
    expect(doc.viewCount, 12);
    final link = FriendLink.fromJson(<String, dynamic>{
      'id': 2,
      'published': true,
      'applyText': '原文',
    });
    expect(link.published, isTrue);
    expect(link.applyText, '原文');
    expect(
      Project.fromJson(<String, dynamic>{'id': 1, 'published': true}).published,
      isTrue,
    );
  });

  test('后台概览 / 分类统计 / 访客分页解析', () {
    final stat = AdminTypeStat.fromJson(<String, dynamic>{
      'id': 1,
      'name': 'Flutter',
      'pic_url': 'https://a/b.jpg',
      'blogs': <dynamic>[
        <String, dynamic>{'id': 10},
        <String, dynamic>{'id': 11},
      ],
    });
    expect(stat.blogCount, 2);
    expect(stat.picUrl, 'https://a/b.jpg');

    final page = AdminVisitorPage.fromJson(<String, dynamic>{
      'content': <dynamic>[
        <String, dynamic>{
          'id': 1,
          'ip': '1.2.3.4',
          'visitCount': 3,
          'lastVisitTime': '2026-01-02T03:04:05',
        },
      ],
      'totalElements': 21,
      'totalPages': 2,
    });
    expect(page.content.single.ip, '1.2.3.4');
    expect(page.content.single.visitCount, 3);
    expect(page.content.single.lastVisitTime, isNotNull);
    expect(page.totalElements, 21);
  });

  test('admin-file 与个人中心/密钥解析', () {
    final entry = FileEntry.fromJson(<String, dynamic>{
      'name': 'blog',
      'isDirectory': true,
      'type': 'namespace',
      'mtime': '2026-01-02T03:04:05.000Z',
    });
    expect(entry.isDirectory, isTrue);
    expect(entry.mtime, isNotNull);

    final person = PersonInfo.fromJson(<String, dynamic>{
      'id': 1,
      'category': 'skill',
      'name': null,
      'rank': null,
      'pic_url': 'https://a/b.jpg',
    });
    expect(person.name, isNull);
    expect(person.rank, isNull);
    expect(person.picUrl, 'https://a/b.jpg');

    final summary = AdminSummarySettings.fromJson(<String, dynamic>{
      'toggleEnabled': true,
      'configured': true,
      'hasApiKey': true,
    });
    expect(summary.configured, isTrue);
    expect(summary.hasApiKey, isTrue);
    expect(const AdminCollectRunsPage().totalPages, 0);
  });
}
