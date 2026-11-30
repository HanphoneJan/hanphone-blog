import '../../core/utils/json.dart';

/// Spring Data `Page` 的响应形状：`content` / `totalElements` / `totalPages` / `number`。
class PageResult<T> {
  const PageResult({
    this.content = const [],
    this.totalElements = 0,
    this.totalPages = 0,
    this.number = 0,
  });

  final List<T> content;
  final int totalElements;
  final int totalPages;

  /// 服务端返回的页码（`/types`、`/tags` 为 0 起始）。
  final int number;

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> json) decode,
  ) {
    return PageResult<T>(
      content: asList(json['content'], decode),
      totalElements: asInt(json['totalElements']),
      totalPages: asInt(json['totalPages']),
      number: asInt(json['number']),
    );
  }

  bool get isEmpty => content.isEmpty;
}
