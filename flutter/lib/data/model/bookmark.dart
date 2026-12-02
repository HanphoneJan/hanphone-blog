import '../../core/utils/json.dart';

/// 收藏条目。BLOG/ESSAY 的 key 是数值 id 字符串，DOC 的 key 是 docId。

import '../../core/i18n/l10n.dart';

class BookmarkItem {
  const BookmarkItem({
    this.type = '',
    this.key = '',
    this.title = '',
    this.subtitle,
    this.cover,
    this.url,
    this.createdAt,
  });

  final String type;
  final String key;
  final String title;
  final String? subtitle;
  final String? cover;
  final String? url;
  final DateTime? createdAt;

  String get id => '$type:$key';

  String get typeLabel => switch (type) {
    'BLOG' => L10n.tr('博客'),
    'ESSAY' => L10n.tr('随笔'),
    'DOC' => L10n.tr('文档'),
    _ => type,
  };

  factory BookmarkItem.fromJson(Map<String, dynamic> json) {
    return BookmarkItem(
      type: asString(json['type']) ?? '',
      key: asString(json['key']) ?? '',
      title: asString(json['title']) ?? '',
      subtitle: asString(json['subtitle']),
      cover: asString(json['cover']),
      url: asString(json['url']),
      createdAt: parseApiDate(json['createdAt']),
    );
  }
}
