import '../../core/utils/json.dart';
import 'user.dart';

/// 分类。后端字段是 `pic_url`（下划线）。
class BlogType {
  const BlogType({required this.id, this.name = '', this.picUrl, this.color});

  final int id;
  final String name;
  final String? picUrl;
  final String? color;

  factory BlogType.fromJson(Map<String, dynamic> json) {
    return BlogType(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      picUrl: asString(json['pic_url']),
      color: asString(json['color']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'pic_url': picUrl,
    'color': color,
  };
}

class Tag {
  const Tag({required this.id, this.name = ''});

  final int id;
  final String name;

  factory Tag.fromJson(Map<String, dynamic> json) {
    return Tag(id: asInt(json['id']), name: asString(json['name']) ?? '');
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'name': name};
}

/// 文章。列表与详情共用；详情额外带 `content`。
class Blog {
  const Blog({
    required this.id,
    this.title = '',
    this.content = '',
    this.firstPicture,
    this.description,
    this.views = 0,
    this.likes = 0,
    this.liked = false,
    this.recommend = false,
    this.createTime,
    this.type,
    this.tags = const <Tag>[],
    this.user,
  });

  final int id;
  final String title;
  final String content;
  final String? firstPicture;
  final String? description;
  final int views;
  final int likes;
  final bool liked;
  final bool recommend;
  final DateTime? createTime;
  final BlogType? type;
  final List<Tag> tags;

  /// 作者（详情接口返回，含 nickname/avatar）。
  final User? user;

  /// 封面：优先文章封面，其次分类图（与 Web / Android 一致）。
  String get coverUrl {
    final picture = firstPicture;
    if (picture != null && picture.isNotEmpty) return picture;
    return type?.picUrl ?? '';
  }

  factory Blog.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'];
    return Blog(
      id: asInt(json['id']),
      title: asString(json['title']) ?? '',
      content: asString(json['content']) ?? '',
      firstPicture: asString(json['firstPicture']),
      description: asString(json['description']),
      views: asInt(json['views']),
      likes: asInt(json['likes']),
      liked: asBool(json['liked']),
      recommend: asBool(json['recommend']),
      createTime: parseApiDate(json['createTime']),
      type: rawType is Map ? BlogType.fromJson(asMap(rawType)) : null,
      tags: asList(json['tags'], Tag.fromJson),
      user: json['user'] is Map ? User.fromJson(asMap(json['user'])) : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'content': content,
    'firstPicture': firstPicture,
    'description': description,
    'views': views,
    'likes': likes,
    'liked': liked,
    'recommend': recommend,
    'createTime': createTime?.millisecondsSinceEpoch,
    'type': type?.toJson(),
    'tags': tags.map((tag) => tag.toJson()).toList(growable: false),
    'user': user?.toJson(),
  };
}
