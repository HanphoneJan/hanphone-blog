import '../../core/utils/json.dart';

/// 项目。type：1 完整项目 / 2 工具箱 / 3 小游戏 / 4 小练习。

import '../../core/i18n/l10n.dart';

class Project {
  const Project({
    required this.id,
    this.title = '',
    this.content = '',
    this.picUrl,
    this.url,
    this.techs = '',
    this.type = 0,
    this.recommend = false,
    this.published,
  });

  final int id;
  final String title;
  final String content;
  final String? picUrl;
  final String? url;
  final String techs;
  final int type;
  final bool recommend;
  final bool? published;

  String get typeLabel => switch (type) {
    1 => L10n.tr('完整项目'),
    2 => L10n.tr('工具箱'),
    3 => L10n.tr('小游戏'),
    4 => L10n.tr('小练习'),
    _ => L10n.tr('其他'),
  };

  List<String> get techList => techs
      .split(RegExp('[,，]'))
      .map((tech) => tech.trim())
      .where((tech) => tech.isNotEmpty)
      .toList(growable: false);

  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      id: asInt(json['id']),
      title: asString(json['title']) ?? '',
      content: asString(json['content']) ?? '',
      picUrl: asString(json['pic_url']),
      url: asString(json['url']),
      techs: asString(json['techs']) ?? '',
      type: asInt(json['type']),
      recommend: asBool(json['recommend']),
      published: json.containsKey('published')
          ? asBool(json['published'])
          : null,
    );
  }

  Project copyWith({
    int? id,
    String? title,
    String? content,
    String? picUrl,
    String? url,
    String? techs,
    int? type,
    bool? recommend,
    bool? published,
  }) {
    return Project(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      picUrl: picUrl ?? this.picUrl,
      url: url ?? this.url,
      techs: techs ?? this.techs,
      type: type ?? this.type,
      recommend: recommend ?? this.recommend,
      published: published ?? this.published,
    );
  }
}
