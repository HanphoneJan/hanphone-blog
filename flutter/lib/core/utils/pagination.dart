/// 分页参数归一。
///
/// 后端的页码基准并不统一（见 android/HANDOVER.md）：
/// - `/blogs` 用 `pagenum`，1 起始；
/// - `/types/{id}`、`/tags/{id}` 用 Spring `page`，0 起始；
/// - `/essays`、`/messages` 用 `page`，1 起始。
///
/// 仓库层对外统一 1 起始，出站前再按接口转换。
abstract final class ApiPaging {
  static Map<String, Object?> blogList({required int page, required int size}) {
    return <String, Object?>{'pagenum': page, 'pagesize': size};
  }

  /// Spring Data Pageable（0 起始）。
  static Map<String, Object?> springPage({required int page, required int size}) {
    return <String, Object?>{'page': page - 1, 'size': size};
  }

  /// 1 起始的 `page` / `size`。
  static Map<String, Object?> oneBasedPage({
    required int page,
    required int size,
  }) {
    return <String, Object?>{'page': page, 'size': size};
  }

  /// 随笔列表参数名是 `pageSize`（不是 `size`），且 1 起始。
  static Map<String, Object?> essayList({
    required int page,
    required int size,
  }) {
    return <String, Object?>{'page': page, 'pageSize': size};
  }
}
