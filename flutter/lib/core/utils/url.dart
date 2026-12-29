import '../generated/app_domains.dart';

/// 把后端返回的相对路径 / 无 scheme 地址补全为可打开的 http(s) URL。
///
/// 原生 `SearchScreen.kt` / `ProjectsScreen.kt` 的兜底逻辑：
/// - 已是 http(s) 原样返回；
/// - 以 `/` 开头拼站点域名；
/// - 其余无 scheme 的地址补 `https://`。
bool isHttpUrl(String raw) {
  final input = raw.trim();
  if (input.isEmpty) return false;
  final lower = input.toLowerCase();
  if (lower.startsWith('javascript:') || lower.startsWith('data:')) {
    return false;
  }
  final uri = Uri.tryParse(input);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

String normalizeHttpUrl(String raw, {String siteBase = AppDomains.site}) {
  final input = raw.trim();
  if (input.isEmpty) return input;
  final lower = input.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return input;
  }
  if (input.startsWith('/')) {
    return '$siteBase$input';
  }
  return 'https://$input';
}
