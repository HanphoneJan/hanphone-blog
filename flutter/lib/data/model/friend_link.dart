import '../../core/utils/json.dart';

class FriendLink {
  const FriendLink({
    required this.id,
    this.name = '',
    this.description = '',
    this.url = '',
    this.avatar,
    this.color,
    this.recommend = false,
    this.published,
    this.type = 'friend',
    this.linkUrl,
    this.siteshot,
    this.rss,
    this.nickname,
    this.applyText,
  });

  final int id;
  final String name;
  final String description;
  final String url;
  final String? avatar;
  final String? color;
  final bool recommend;
  final bool? published;
  final String type;
  final String? linkUrl;
  final String? siteshot;
  final String? rss;
  final String? nickname;

  /// 申请原文；管理端编辑时不要回传，省略即可保留。
  final String? applyText;

  String get targetUrl =>
      (linkUrl != null && linkUrl!.isNotEmpty) ? linkUrl! : url;

  factory FriendLink.fromJson(Map<String, dynamic> json) {
    return FriendLink(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      description: asString(json['description']) ?? '',
      url: asString(json['url']) ?? '',
      avatar: asString(json['avatar']),
      color: asString(json['color']),
      recommend: asBool(json['recommend']),
      published: json.containsKey('published')
          ? asBool(json['published'])
          : null,
      type: asString(json['type']) ?? 'friend',
      linkUrl: asString(json['linkUrl']),
      siteshot: asString(json['siteshot']),
      rss: asString(json['rss']),
      nickname: asString(json['nickname']),
      applyText: asString(json['applyText']),
    );
  }

  FriendLink copyWith({
    int? id,
    String? name,
    String? description,
    String? url,
    String? avatar,
    String? color,
    bool? recommend,
    bool? published,
    String? type,
    String? linkUrl,
    String? siteshot,
    String? rss,
    String? nickname,
    String? applyText,
  }) {
    return FriendLink(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      url: url ?? this.url,
      avatar: avatar ?? this.avatar,
      color: color ?? this.color,
      recommend: recommend ?? this.recommend,
      published: published ?? this.published,
      type: type ?? this.type,
      linkUrl: linkUrl ?? this.linkUrl,
      siteshot: siteshot ?? this.siteshot,
      rss: rss ?? this.rss,
      nickname: nickname ?? this.nickname,
      applyText: applyText ?? this.applyText,
    );
  }
}
