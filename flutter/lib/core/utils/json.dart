/// 后端 JSON 的宽松读取工具。
///
/// 约定（来自 android/HANDOVER.md）：日期字段可能是毫秒数、数字字符串、
/// ISO 字符串或显式 `null`；可空字段一律按可空处理，不能因为一个 null
/// 让整页数据解析失败。
library;

DateTime? parseApiDate(Object? value) {
  if (value == null) return null;
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final millis = int.tryParse(trimmed);
    if (millis != null) {
      return DateTime.fromMillisecondsSinceEpoch(millis);
    }
    return DateTime.tryParse(trimmed)?.toLocal();
  }
  return null;
}

String? asString(Object? value) {
  if (value == null) return null;
  return value is String ? value : value.toString();
}

int asInt(Object? value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double asDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? fallback;
  return fallback;
}

bool asBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return fallback;
}

Map<String, dynamic> asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return const <String, dynamic>{};
}

List<T> asList<T>(
  Object? value,
  T Function(Map<String, dynamic> json) decode,
) {
  if (value is! List) return <T>[];
  return value
      .whereType<Map<Object?, Object?>>()
      .map((item) => decode(asMap(item)))
      .toList(growable: false);
}
