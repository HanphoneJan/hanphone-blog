/// 语义化版本比较（忽略 `-` / `+` 后缀）。
int compareVersions(String a, String b) {
  List<int> parse(String value) {
    final core = value.split('-').first.split('+').first;
    final parts = core.split('.');
    final result = <int>[];
    for (var index = 0; index < 3; index++) {
      result.add(
        index < parts.length ? (int.tryParse(parts[index]) ?? 0) : 0,
      );
    }
    return result;
  }

  final left = parse(a);
  final right = parse(b);
  for (var index = 0; index < 3; index++) {
    if (left[index] != right[index]) {
      return left[index].compareTo(right[index]);
    }
  }
  return 0;
}

bool isNewerVersion(String candidate, String current) =>
    compareVersions(candidate, current) > 0;
