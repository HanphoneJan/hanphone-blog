import '../../core/utils/json.dart';

/// 关于页展示条目。`category` = skill / hobby / work / evaluation。
class PersonInfo {
  const PersonInfo({
    this.id,
    this.category = '',
    this.name,
    this.description,
    this.picUrl,
    this.url,
    this.iconSrc,
    this.rank,
  });

  final int? id;
  final String category;
  final String? name;
  final String? description;
  final String? picUrl;
  final String? url;
  final String? iconSrc;
  final int? rank;

  factory PersonInfo.fromJson(Map<String, dynamic> json) {
    return PersonInfo(
      id: json['id'] == null ? null : asInt(json['id']),
      category: asString(json['category']) ?? '',
      name: asString(json['name']),
      description: asString(json['description']),
      picUrl: asString(json['pic_url']),
      url: asString(json['url']),
      iconSrc: asString(json['icon_src']),
      rank: json['rank'] == null ? null : asInt(json['rank']),
    );
  }

  PersonInfo copyWith({
    int? id,
    String? category,
    String? name,
    String? description,
    String? picUrl,
    String? url,
    String? iconSrc,
    int? rank,
  }) {
    return PersonInfo(
      id: id ?? this.id,
      category: category ?? this.category,
      name: name ?? this.name,
      description: description ?? this.description,
      picUrl: picUrl ?? this.picUrl,
      url: url ?? this.url,
      iconSrc: iconSrc ?? this.iconSrc,
      rank: rank ?? this.rank,
    );
  }
}
