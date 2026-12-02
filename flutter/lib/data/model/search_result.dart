import '../../core/utils/json.dart';

/// 全局搜索结果。`contentType`：BLOG / ESSAY / DOC / PROJECT。

import '../../core/i18n/l10n.dart';

class SearchResultItem {
  const SearchResultItem({
    this.id = 0,
    this.title = '',
    this.description,
    this.contentType = '',
    this.url,
    this.external = false,
    this.score = 0,
    this.updateTime,
    this.snippet,
  });

  final int id;
  final String title;
  final String? description;
  final String contentType;
  final String? url;
  final bool external;
  final int score;
  final String? updateTime;

  /// 服务端已去 HTML 的纯文本摘要（可为 null）。
  final String? snippet;

  String get typeLabel => switch (contentType.toUpperCase()) {
    'BLOG' => L10n.tr('博客'),
    'ESSAY' => L10n.tr('随笔'),
    'PROJECT' => L10n.tr('项目'),
    'DOC' => L10n.tr('文档'),
    _ => contentType,
  };

  factory SearchResultItem.fromJson(Map<String, dynamic> json) {
    return SearchResultItem(
      id: asInt(json['id']),
      title: asString(json['title']) ?? '',
      description: asString(json['description']),
      contentType: asString(json['contentType']) ?? '',
      url: asString(json['url']),
      external: asBool(json['external']),
      score: asInt(json['score']),
      updateTime: asString(json['updateTime']),
      snippet: asString(json['snippet']),
    );
  }
}
