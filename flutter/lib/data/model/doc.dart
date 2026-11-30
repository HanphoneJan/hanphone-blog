import '../../core/config.dart';
import '../../core/utils/json.dart';

/// 文库文件。
///
/// 实际数据里子目录放在 `docNamespace`（如 `blog/docs/寒枫的作品集`），
/// `filename` 只有文件名；URL = `{fileBase}/{namespace 各段}/{filename}`，逐段 URI 编码。
class Doc {
  const Doc({
    required this.docId,
    this.title = '',
    this.description = '',
    this.filename = '',
    this.fileType = '',
    this.docNamespace = '',
    this.viewCount = 0,
    this.recommend = false,
    this.createTime = '',
  });

  final String docId;
  final String title;
  final String description;
  final String filename;
  final String fileType;
  final String docNamespace;
  final int viewCount;
  final bool recommend;
  final String createTime;

  String get ext {
    final type = fileType.trim().toLowerCase();
    if (type.isNotEmpty) return type.startsWith('.') ? type : '.$type';
    final index = filename.lastIndexOf('.');
    return index < 0 ? '' : filename.substring(index).toLowerCase();
  }

  bool get isMarkdown => ext == '.md';

  bool get isHtml => ext == '.html' || ext == '.htm';

  String get typeLabel => switch (ext) {
        '.md' => 'MD',
        '.html' || '.htm' => 'HTML',
        '.pdf' => 'PDF',
        '.docx' || '.doc' => 'Word',
        _ => '文件',
      };

  String get displayName {
    if (title.isNotEmpty) return title;
    final index = filename.lastIndexOf('.');
    return index < 0 ? filename : filename.substring(0, index);
  }

  /// 相对 `blog/docs` 的目录层级；顶层文件返回空列表。
  List<String> get folderSegments {
    final parts = docNamespace
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2 && parts[0] == 'blog' && parts[1] == 'docs') {
      return parts.skip(2).toList(growable: false);
    }
    return const <String>[];
  }

  String get fileUrl => buildDocFileUrl(docNamespace, filename);

  factory Doc.fromJson(Map<String, dynamic> json) {
    return Doc(
      docId: asString(json['docId']) ?? '',
      title: asString(json['title']) ?? '',
      description: asString(json['description']) ?? '',
      filename: asString(json['filename']) ?? '',
      fileType: asString(json['fileType']) ?? '',
      docNamespace: asString(json['docNamespace']) ?? '',
      viewCount: asInt(json['viewCount']),
      recommend: asBool(json['recommend']),
      createTime: asString(json['createTime']) ?? '',
    );
  }
}

/// 与 web / Android 的 `buildDocFileUrl` 一致：只取 filename 的最后一段。
String buildDocFileUrl(String docNamespace, String filename) {
  final namespace = docNamespace.trim().isEmpty ? 'blog/docs' : docNamespace;
  final actual = filename.split('/').last;
  final segments = <String>[
    ...namespace.split('/'),
    actual,
  ].where((segment) => segment.isNotEmpty);
  return '${AppConfig.fileBase}/${segments.map(Uri.encodeComponent).join('/')}';
}
