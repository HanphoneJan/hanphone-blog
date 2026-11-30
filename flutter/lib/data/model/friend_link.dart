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
    this.type = 'friend',
    this.linkUrl,
    this.siteshot,
    this.rss,
    this.nickname,
  });

  final int id;
  final String name;
  final String description;
  final String url;
  final String? avatar;
  final String? color;
  final bool recommend;
  final String type;
  final String? linkUrl;
  final String? siteshot;
  final String? rss;
  final String? nickname;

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
      type: asString(json['type']) ?? 'friend',
      linkUrl: asString(json['linkUrl']),
      siteshot: asString(json['siteshot']),
      rss: asString(json['rss']),
      nickname: asString(json['nickname']),
    );
  }
}
