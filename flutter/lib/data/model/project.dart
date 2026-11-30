import '../../core/utils/json.dart';

/// 项目。type：1 完整项目 / 2 工具箱 / 3 小游戏 / 4 小练习。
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
  });

  final int id;
  final String title;
  final String content;
  final String? picUrl;
  final String? url;
  final String techs;
  final int type;
  final bool recommend;

  String get typeLabel => switch (type) {
        1 => '完整项目',
        2 => '工具箱',
        3 => '小游戏',
        4 => '小练习',
        _ => '其他',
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
    );
  }
}
