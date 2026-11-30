import '../../core/utils/json.dart';
import '../../data/model/blog.dart';
import '../../data/model/site_stats.dart';

/// 首页一次渲染所需的全部数据，可直接落盘。
class HomeData {
  const HomeData({
    required this.stats,
    required this.blogs,
    this.cachedAt,
  });

  final SiteStats stats;
  final List<Blog> blogs;
  final DateTime? cachedAt;

  factory HomeData.fromJson(Map<String, dynamic> json) {
    return HomeData(
      stats: SiteStats.fromJson(asMap(json['stats'])),
      blogs: asList(json['blogs'], Blog.fromJson),
      cachedAt: parseApiDate(json['cachedAt']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'stats': stats.toJson(),
        'blogs': blogs.map((blog) => blog.toJson()).toList(growable: false),
        'cachedAt': (cachedAt ?? DateTime.now()).millisecondsSinceEpoch,
      };
}
