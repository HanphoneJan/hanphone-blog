import 'dart:convert';

/// 友链申请原文解析结果；只填能识别的字段。
class ParsedApplyText {
  const ParsedApplyText({
    this.name,
    this.url,
    this.linkUrl,
    this.description,
    this.avatar,
    this.siteshot,
    this.rss,
    this.nickname,
    this.color,
  });

  final String? name;
  final String? url;
  final String? linkUrl;
  final String? description;
  final String? avatar;
  final String? siteshot;
  final String? rss;
  final String? nickname;
  final String? color;

  bool get isEmpty =>
      name == null &&
      url == null &&
      linkUrl == null &&
      description == null &&
      avatar == null &&
      siteshot == null &&
      rss == null &&
      nickname == null &&
      color == null;
}

const List<(String, List<String>)> _keywords = <(String, List<String>)>[
  (
    'name',
    <String>[
      '名称',
      '站点名',
      '标题',
      '网站名',
      '站点',
      '名字',
      'name',
      'title',
      'sitename',
      'blogname',
    ],
  ),
  (
    'url',
    <String>['链接', '网址', '地址', '网站', 'url', 'site', 'link', 'href', 'homepage'],
  ),
  (
    'description',
    <String>[
      '描述',
      '简介',
      '说明',
      '介绍',
      '签名',
      'descr',
      'description',
      'desc',
      'bio',
      'motto',
    ],
  ),
  (
    'avatar',
    <String>['头像', '图标', 'logo', '头像地址', '图标地址', 'avatar', 'icon', 'favicon'],
  ),
  (
    'siteshot',
    <String>[
      '截图',
      '预览',
      '预览图',
      '站点截图',
      '网站截图',
      '封面图',
      'siteshot',
      'screenshot',
      'cover',
    ],
  ),
  ('rss', <String>['rss', '订阅', 'feed', 'atom', 'xml']),
  (
    'nickname',
    <String>['昵称', '站长', '作者', '名字', '网名', 'nickname', 'author', 'blogger'],
  ),
  ('color', <String>['颜色', '主题色', '装饰色', '配色', 'color', 'theme', 'accent']),
  ('linkUrl', <String>['回访链接', '回访地址', '回访网址', '回访', 'backlink', 'link_url']),
];

final RegExp _urlRegex = RegExp(
  r'''https?://[^\s"'<>\n,，]+''',
  caseSensitive: false,
);

ParsedApplyText parseApplyText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const ParsedApplyText();
  final fromJson = _tryJson(text);
  if (fromJson != null) return fromJson;
  final values = <String, String>{};
  _parseLines(text, values);
  if (!values.containsKey('url')) {
    final match = _urlRegex.firstMatch(text);
    if (match != null) values.putIfAbsent('url', () => match.group(0)!.trim());
  }
  return _build(values);
}

ParsedApplyText? _tryJson(String text) {
  if (!text.startsWith('{') && !text.startsWith('[')) return null;
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map) return null;
    final values = <String, String>{};
    for (final entry in decoded.entries) {
      final key = entry.key.toString().toLowerCase();
      final value = entry.value?.toString().trim() ?? '';
      if (value.isEmpty) continue;
      final field = _fieldForKey(key);
      if (field != null) values.putIfAbsent(field, () => value);
    }
    return values.isEmpty ? null : _build(values);
  } catch (_) {
    return null;
  }
}

String? _fieldForKey(String key) {
  for (final pair in _keywords) {
    for (final keyword in pair.$2) {
      if (key == keyword.toLowerCase() || key.contains(keyword.toLowerCase())) {
        return pair.$1;
      }
    }
  }
  return null;
}

void _parseLines(String text, Map<String, String> values) {
  for (final line in text.split(RegExp(r'[\r\n]+'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    final colon = trimmed.indexOf(RegExp(r'[:：]'));
    if (colon <= 0) continue;
    final label = trimmed.substring(0, colon).trim().toLowerCase();
    var value = trimmed.substring(colon + 1).trim();
    value = value
        .replaceFirst(RegExp("^[\\s\"']+"), '')
        .replaceFirst(RegExp("[\\s\"']+\$"), '');
    if (value.isEmpty) continue;
    final field = _fieldForKey(label);
    if (field != null) values.putIfAbsent(field, () => value);
  }
}

ParsedApplyText _build(Map<String, String> values) {
  return ParsedApplyText(
    name: values['name'],
    url: values['url'],
    linkUrl: values['linkUrl'],
    description: values['description'],
    avatar: values['avatar'],
    siteshot: values['siteshot'],
    rss: values['rss'],
    nickname: values['nickname'],
    color: values['color'],
  );
}
