import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/blog.dart';
import 'package:hanphone_blog/features/home/home_filter.dart';

Blog blog({
  required int id,
  int views = 0,
  bool recommend = false,
  int day = 1,
}) {
  return Blog(
    id: id,
    title: '文章 $id',
    views: views,
    recommend: recommend,
    createTime: DateTime(2026, 1, day),
  );
}

void main() {
  test('默认筛选判定', () {
    const filter = HomeFilter();
    expect(filter.isDefault, isTrue);
    expect(filter.hasActiveFilter, isFalse);
    expect(const HomeFilter(sort: 'mostViewed').hasActiveFilter, isTrue);
    expect(const HomeFilter(typeId: 1).hasActiveFilter, isTrue);
    expect(const HomeFilter(mode: 'archive').isArchive, isTrue);
  });

  test('相等性用于后台刷新防串页', () {
    expect(
      const HomeFilter(typeId: 2, sort: 'oldest'),
      const HomeFilter(typeId: 2, sort: 'oldest'),
    );
    expect(
      const HomeFilter(typeId: 2),
      isNot(const HomeFilter(typeId: 3)),
    );
  });

  test('排序规则', () {
    final items = <Blog>[
      blog(id: 1, views: 10, day: 1),
      blog(id: 2, views: 30, recommend: true, day: 3),
      blog(id: 3, views: 20, day: 2),
    ];

    expect(sortBlogs(items, 'newest').map((b) => b.id), <int>[2, 3, 1]);
    expect(sortBlogs(items, 'oldest').map((b) => b.id), <int>[1, 3, 2]);
    expect(sortBlogs(items, 'mostViewed').map((b) => b.id), <int>[2, 3, 1]);
    expect(sortBlogs(items, 'leastViewed').map((b) => b.id), <int>[1, 3, 2]);
    expect(sortBlogs(items, 'recommend').first.id, 2);
  });
}
