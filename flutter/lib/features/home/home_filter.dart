import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../data/model/blog.dart';

/// 首页筛选条件。`mode`：latest / archive；`sort` 与 Web / Android 对齐。
class HomeFilter {
  const HomeFilter({
    this.mode = 'latest',
    this.sort = 'newest',
    this.typeId,
    this.tagId,
    this.year,
  });

  final String mode;
  final String sort;
  final int? typeId;
  final int? tagId;
  final String? year;

  bool get isArchive => mode == 'archive';

  bool get isDefault =>
      mode == 'latest' &&
      sort == 'newest' &&
      typeId == null &&
      tagId == null &&
      year == null;

  /// 顶部筛选 chips / 漏斗高亮只跟分类、标签、年份有关（对齐原生 hasFilter；不含视图与排序）。
  bool get hasContentFilter => typeId != null || tagId != null || year != null;

  bool get hasActiveFilter =>
      mode != 'latest' ||
      sort != 'newest' ||
      typeId != null ||
      tagId != null ||
      year != null;

  String get sortLabel => switch (sort) {
    'oldest' => L10n.tr('最早'),
    'recommend' => L10n.tr('推荐'),
    'mostViewed' => L10n.tr('最多阅读'),
    'leastViewed' => L10n.tr('最少阅读'),
    _ => L10n.tr('最新'),
  };

  @override
  bool operator ==(Object other) {
    return other is HomeFilter &&
        other.mode == mode &&
        other.sort == sort &&
        other.typeId == typeId &&
        other.tagId == tagId &&
        other.year == year;
  }

  @override
  int get hashCode => Object.hash(mode, sort, typeId, tagId, year);
}

final NotifierProvider<HomeFilterController, HomeFilter> homeFilterProvider =
    NotifierProvider<HomeFilterController, HomeFilter>(
      HomeFilterController.new,
    );

class HomeFilterController extends Notifier<HomeFilter> {
  @override
  HomeFilter build() => const HomeFilter();

  void update(HomeFilter filter) => state = filter;

  /// 只清空分类/标签/年份，保留当前视图与排序（对齐原生 clearFilter）。
  void clear() => state = HomeFilter(mode: state.mode, sort: state.sort);

  void clearMode() {
    state = HomeFilter(
      sort: state.sort,
      typeId: state.typeId,
      tagId: state.tagId,
    );
  }

  void clearType() {
    state = HomeFilter(
      mode: state.mode,
      sort: state.sort,
      tagId: state.tagId,
      year: state.year,
    );
  }

  void clearTag() {
    state = HomeFilter(
      mode: state.mode,
      sort: state.sort,
      typeId: state.typeId,
      year: state.year,
    );
  }

  void clearYear() {
    state = HomeFilter(
      mode: state.mode,
      sort: state.sort,
      typeId: state.typeId,
      tagId: state.tagId,
    );
  }

  void resetSort() {
    state = HomeFilter(
      mode: state.mode,
      typeId: state.typeId,
      tagId: state.tagId,
      year: state.year,
    );
  }
}

List<Blog> sortBlogs(List<Blog> blogs, String sort) {
  final list = List<Blog>.of(blogs);
  int time(Blog blog) => blog.createTime?.millisecondsSinceEpoch ?? 0;
  switch (sort) {
    case 'oldest':
      list.sort((a, b) => time(a).compareTo(time(b)));
    case 'recommend':
      list.sort((a, b) {
        if (a.recommend != b.recommend) return a.recommend ? -1 : 1;
        return time(b).compareTo(time(a));
      });
    case 'mostViewed':
      list.sort((a, b) => b.views.compareTo(a.views));
    case 'leastViewed':
      list.sort((a, b) => a.views.compareTo(b.views));
    default:
      list.sort((a, b) => time(b).compareTo(time(a)));
  }
  return list;
}
