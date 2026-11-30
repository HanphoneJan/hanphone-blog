/// 去掉 Markdown 顶部的 `--- frontmatter ---`（对齐 web / Android 的 parseFrontmatter）。
String stripFrontmatter(String text) {
  final match = RegExp(r'^---\r?\n[\s\S]*?\r?\n---\r?\n?').firstMatch(text);
  if (match == null) return text;
  return text.substring(match.end);
}

/// 按需截断长文本，保留换行。
String ellipsize(String text, int maxChars) {
  final normalized = text.trim();
  if (normalized.length <= maxChars) return normalized;
  return '${normalized.substring(0, maxChars)}…';
}
