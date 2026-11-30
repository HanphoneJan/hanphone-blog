import '../../core/utils/json.dart';
import '../../data/model/blog.dart';
import '../../data/model/essay.dart';
import '../../data/model/site_stats.dart';

/// 首页一次渲染所需的全部数据，可直接落盘。
class HomeData {
  const HomeData({
    required this.stats,
    required this.blogs,
    this.recentEssays = const <Essay>[],
    this.archive = const <String, List<Blog>>{},
    this.types = const <BlogType>[],
    this.tags = const <Tag>[],
    this.page = 1,
    this.totalPages = 1,
    this.loadingMore = false,
    this.cachedAt,
  });

  final SiteStats stats;
  final List<Blog> blogs;
  final List<Essay> recentEssays;
  final Map<String, List<Blog>> archive;
  final List<BlogType> types;
  final List<Tag> tags;
  final int page;
  final int totalPages;
  final bool loadingMore;
  final DateTime? cachedAt;

  bool get hasMore => page < totalPages;

  HomeData copyWith({
    List<Blog>? blogs,
    int? page,
    int? totalPages,
    bool? loadingMore,
  }) {
    return HomeData(
      stats: stats,
      blogs: blogs ?? this.blogs,
      recentEssays: recentEssays,
      archive: archive,
      types: types,
      tags: tags,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      loadingMore: loadingMore ?? this.loadingMore,
      cachedAt: cachedAt,
    );
  }

  factory HomeData.fromJson(Map<String, dynamic> json) {
    final rawArchive = asMap(json['archive']);
    return HomeData(
      stats: SiteStats.fromJson(asMap(json['stats'])),
      blogs: asList(json['blogs'], Blog.fromJson),
      recentEssays: asList(json['recentEssays'], Essay.fromJson),
      archive: rawArchive.map(
        (year, blogs) => MapEntry(year, asList(blogs, Blog.fromJson)),
      ),
      types: asList(json['types'], BlogType.fromJson),
      tags: asList(json['tags'], Tag.fromJson),
      page: asInt(json['page'], 1),
      totalPages: asInt(json['totalPages'], 1),
      cachedAt: parseApiDate(json['cachedAt']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'stats': stats.toJson(),
        'blogs': blogs.map((blog) => blog.toJson()).toList(growable: false),
        'recentEssays':
            recentEssays.map((essay) => essay.toJson()).toList(growable: false),
        'archive': archive.map(
          (year, blogs) => MapEntry(
            year,
            blogs.map((blog) => blog.toJson()).toList(growable: false),
          ),
        ),
        'types': types.map((type) => type.toJson()).toList(growable: false),
        'tags': tags.map((tag) => tag.toJson()).toList(growable: false),
        'page': page,
        'totalPages': totalPages,
        'cachedAt': (cachedAt ?? DateTime.now()).millisecondsSinceEpoch,
      };
}
