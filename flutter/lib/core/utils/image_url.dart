import '../config.dart';

/// 图片 URL 归一化：对齐原生 `resolveImageUrl`。
///
/// 接口里存在 `&amp;` 形式的历史 URL，先解码 HTML 实体；绝对地址原样返回，
/// 相对路径拼文件服务域名（admin-file）。
String? resolveImageUrl(String? url) {
  final decoded = _decodeHtmlEntities(url)?.trim();
  if (decoded == null || decoded.isEmpty) return null;
  if (decoded.startsWith('http://') || decoded.startsWith('https://')) {
    return decoded;
  }
  return '${AppConfig.fileBase}$decoded';
}

String? _decodeHtmlEntities(String? value) {
  if (value == null) return null;
  return value
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&nbsp;', ' ');
}
