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
    this.flag = '原创',
    this.commentabled = true,
    this.published = false,
    this.recommend = false,
    this.shareStatement = false,
    this.appreciation = 0,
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

  /// 原创 / 转载 / 翻译。
  final String flag;
  final bool commentabled;
  final bool published;
  final bool recommend;
  final bool shareStatement;
  final int appreciation;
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
      flag: asString(json['flag']) ?? '原创',
      commentabled: asBool(json['commentabled'], true),
      published: asBool(json['published']),
      recommend: asBool(json['recommend']),
      shareStatement: asBool(json['shareStatement']),
      appreciation: asInt(json['appreciation']),
      createTime: parseApiDate(json['createTime']),
      type: rawType is Map ? BlogType.fromJson(asMap(rawType)) : null,
      tags: asList(json['tags'], Tag.fromJson),
      user: json['user'] is Map ? User.fromJson(asMap(json['user'])) : null,
    );
  }

  Blog copyWith({
    int? id,
    String? title,
    String? content,
    String? firstPicture,
    String? description,
    int? views,
    int? likes,
    bool? liked,
    String? flag,
    bool? commentabled,
    bool? published,
    bool? recommend,
    bool? shareStatement,
    int? appreciation,
    DateTime? createTime,
    BlogType? type,
    List<Tag>? tags,
    User? user,
  }) {
    return Blog(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      firstPicture: firstPicture ?? this.firstPicture,
      description: description ?? this.description,
      views: views ?? this.views,
      likes: likes ?? this.likes,
      liked: liked ?? this.liked,
      flag: flag ?? this.flag,
      commentabled: commentabled ?? this.commentabled,
      published: published ?? this.published,
      recommend: recommend ?? this.recommend,
      shareStatement: shareStatement ?? this.shareStatement,
      appreciation: appreciation ?? this.appreciation,
      createTime: createTime ?? this.createTime,
      type: type ?? this.type,
      tags: tags ?? this.tags,
      user: user ?? this.user,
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
    'flag': flag,
    'commentabled': commentabled,
    'published': published,
    'recommend': recommend,
    'shareStatement': shareStatement,
    'appreciation': appreciation,
    'createTime': createTime?.millisecondsSinceEpoch,
    'type': type?.toJson(),
    'tags': tags.map((tag) => tag.toJson()).toList(growable: false),
    'user': user?.toJson(),
  };
}
