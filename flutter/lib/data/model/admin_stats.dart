import '../../core/utils/json.dart';

/// 后台概览的四个总量指标。
class AdminStats {
  const AdminStats({
    this.blogCount = 0,
    this.viewCount = 0,
    this.commentCount = 0,
    this.likeCount = 0,
  });

  final int blogCount;
  final int viewCount;
  final int commentCount;
  final int likeCount;

  factory AdminStats.fromJson(Map<String, dynamic> json) {
    return AdminStats(
      blogCount: asInt(json['blogCount']),
      viewCount: asInt(json['viewCount']),
      commentCount: asInt(json['commentCount']),
      likeCount: asInt(json['likeCount']),
    );
  }
}

/// 月度数据点。后端返回 `"2024-01,12"`，在仓库层切分。
class AdminMonthly {
  const AdminMonthly({required this.label, required this.value});

  final String label;
  final int value;
}

/// 标签 + 关联文章数。
class TagBlogCount {
  const TagBlogCount({required this.id, this.name = '', this.blogsNumber = 0});

  final int id;
  final String name;
  final int blogsNumber;

  factory TagBlogCount.fromJson(Map<String, dynamic> json) {
    return TagBlogCount(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      blogsNumber: asInt(json['blogsNumber']),
    );
  }
}

/// 分类分布。后端 Type 带完整 blogs，这里只保留 id 用于计数。
class AdminTypeStat {
  const AdminTypeStat({
    required this.id,
    this.name = '',
    this.picUrl,
    this.blogIds = const <int>[],
  });

  final int id;
  final String name;
  final String? picUrl;
  final List<int> blogIds;

  int get blogCount => blogIds.length;

  factory AdminTypeStat.fromJson(Map<String, dynamic> json) {
    return AdminTypeStat(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      picUrl: asString(json['pic_url']),
      blogIds: asList<Map<String, dynamic>>(
        json['blogs'],
        (blog) => blog,
      ).map((blog) => asInt(blog['id'])).toList(growable: false),
    );
  }
}
