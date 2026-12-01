import '../../core/utils/json.dart';
import 'user.dart';

/// 随笔附件。`urlType` 实际是大写 `IMAGE` / `VIDEO` / `TEXT` / `OTHER`。
class EssayFileUrl {
  const EssayFileUrl({
    this.id = 0,
    this.url,
    this.urlType,
    this.width,
    this.height,
    this.thumbPath,
  });

  final int id;
  final String? url;
  final String? urlType;
  final int? width;
  final int? height;
  final String? thumbPath;

  bool get isVideo => (urlType ?? '').toLowerCase() == 'video';

  bool get isImage => !isVideo;

  /// 列表 / 九宫格用缩略图，老数据回退原图。
  String get displayUrl {
    final thumb = thumbPath;
    if (thumb != null && thumb.isNotEmpty) return thumb;
    return url ?? '';
  }

  /// 详情大图始终用原图。
  String get originalUrl => url ?? '';

  factory EssayFileUrl.fromJson(Map<String, dynamic> json) {
    return EssayFileUrl(
      id: asInt(json['id']),
      url: asString(json['url']),
      urlType: asString(json['urlType']),
      width: json['width'] == null ? null : asInt(json['width']),
      height: json['height'] == null ? null : asInt(json['height']),
      thumbPath: asString(json['thumbPath']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'url': url,
    'urlType': urlType,
    'width': width,
    'height': height,
    'thumbPath': thumbPath,
  };
}

/// 随笔（朋友圈式）。
class Essay {
  const Essay({
    required this.id,
    this.title = '',
    this.content = '',
    this.image,
    this.likes = 0,
    this.liked = false,
    this.recommend = false,
    this.published,
    this.createTime,
    this.user,
    this.files = const <EssayFileUrl>[],
  });

  final int id;
  final String title;
  final String content;
  final String? image;
  final int likes;
  final bool liked;
  final bool recommend;

  /// 管理端列表会返回；公开接口可能没有该字段（null）。
  final bool? published;
  final DateTime? createTime;
  final User? user;
  final List<EssayFileUrl> files;

  List<EssayFileUrl> get images =>
      files.where((file) => file.isImage).toList(growable: false);

  factory Essay.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    return Essay(
      id: asInt(json['id']),
      title: asString(json['title']) ?? '',
      content: asString(json['content']) ?? '',
      image: asString(json['image']),
      likes: asInt(json['likes']),
      liked: asBool(json['liked']),
      recommend: asBool(json['recommend']),
      published: json.containsKey('published')
          ? asBool(json['published'])
          : null,
      createTime: parseApiDate(json['createTime']),
      user: rawUser is Map ? User.fromJson(asMap(rawUser)) : null,
      files: asList(json['essayFileUrls'], EssayFileUrl.fromJson),
    );
  }

  Essay copyWith({
    int? id,
    String? title,
    String? content,
    String? image,
    int? likes,
    bool? liked,
    bool? recommend,
    bool? published,
    DateTime? createTime,
    User? user,
    List<EssayFileUrl>? files,
  }) {
    return Essay(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      image: image ?? this.image,
      likes: likes ?? this.likes,
      liked: liked ?? this.liked,
      recommend: recommend ?? this.recommend,
      published: published ?? this.published,
      createTime: createTime ?? this.createTime,
      user: user ?? this.user,
      files: files ?? this.files,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'content': content,
    'image': image,
    'likes': likes,
    'liked': liked,
    'recommend': recommend,
    'published': published,
    'createTime': createTime?.millisecondsSinceEpoch,
    'user': user?.toJson(),
    'essayFileUrls': files.map((file) => file.toJson()).toList(growable: false),
  };
}
