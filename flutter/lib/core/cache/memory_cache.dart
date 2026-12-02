/// 进程级内存缓存：返回秒显、防重复请求。
class MemoryCache {
  final Map<String, _CacheEntry> _entries = <String, _CacheEntry>{};

  T? get<T>(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.isExpired) {
      _entries.remove(key);
      return null;
    }
    final value = entry.value;
    return value is T ? value as T : null;
  }

  void put(String key, Object? value, {Duration? ttl}) {
    if (value == null) {
      _entries.remove(key);
      return;
    }
    _entries[key] = _CacheEntry(
      value: value,
      expiresAt: ttl == null ? null : DateTime.now().add(ttl),
    );
  }

  void remove(String key) => _entries.remove(key);

  void clear() => _entries.clear();

  /// 按 key 清理（数据管理按功能分组清理时使用）。
  void removeWhere(bool Function(String key) test) {
    _entries.removeWhere((key, value) => test(key));
  }

  int countWhere(bool Function(String key) test) =>
      _entries.keys.where(test).length;

  Iterable<String> get keys => _entries.keys;

  int get length => _entries.length;
}

class _CacheEntry {
  const _CacheEntry({required this.value, this.expiresAt});

  final Object value;
  final DateTime? expiresAt;

  bool get isExpired {
    final expires = expiresAt;
    return expires != null && expires.isBefore(DateTime.now());
  }
}
