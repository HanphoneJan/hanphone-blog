import 'dart:convert';

/// 解析 JWT payload（不校验签名，只用于读 `exp`）。
Map<String, dynamic>? decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length < 2) return null;
  try {
    final normalized = base64Url.normalize(parts[1]);
    final decoded = utf8.decode(base64Url.decode(normalized));
    final json = jsonDecode(decoded);
    return json is Map<String, dynamic> ? json : null;
  } catch (_) {
    return null;
  }
}

/// 无法解析的 token 一律按已过期处理（启动时宁可多刷一次）。
bool isTokenExpired(
  String token, {
  Duration leeway = Duration.zero,
  DateTime? now,
}) {
  final payload = decodeJwtPayload(token);
  final exp = payload?['exp'];
  if (exp is! num) return true;
  final expiresAt = DateTime.fromMillisecondsSinceEpoch(
    (exp * 1000).toInt(),
  );
  return expiresAt.isBefore((now ?? DateTime.now()).add(leeway));
}
