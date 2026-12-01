import '../../core/utils/json.dart';

class McpKeySummary {
  const McpKeySummary({
    this.id = 0,
    this.name = '',
    this.prefix = '',
    this.active = false,
    this.createTime,
    this.updateTime,
    this.lastUsedAt,
  });

  final int id;
  final String name;
  final String prefix;
  final bool active;
  final DateTime? createTime;
  final DateTime? updateTime;
  final DateTime? lastUsedAt;

  factory McpKeySummary.fromJson(Map<String, dynamic> json) {
    return McpKeySummary(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      prefix: asString(json['prefix']) ?? '',
      active: asBool(json['active']),
      createTime: parseApiDate(json['createTime']),
      updateTime: parseApiDate(json['updateTime']),
      lastUsedAt: parseApiDate(json['lastUsedAt']),
    );
  }

  McpKeySummary copyWith({bool? active}) => McpKeySummary(
    id: id,
    name: name,
    prefix: prefix,
    active: active ?? this.active,
    createTime: createTime,
    updateTime: updateTime,
    lastUsedAt: lastUsedAt,
  );
}

class McpKeyCreated {
  const McpKeyCreated({
    this.id = 0,
    this.name = '',
    this.prefix = '',
    this.key,
    this.active = true,
  });

  final int id;
  final String name;
  final String prefix;
  final String? key;
  final bool active;

  factory McpKeyCreated.fromJson(Map<String, dynamic> json) {
    return McpKeyCreated(
      id: asInt(json['id']),
      name: asString(json['name']) ?? '',
      prefix: asString(json['prefix']) ?? '',
      key: asString(json['key']),
      active: asBool(json['active'], true),
    );
  }
}
