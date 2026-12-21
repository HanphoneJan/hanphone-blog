import '../../core/config.dart';
import '../../core/utils/json.dart';

/// 文库文件。
///
/// 实际数据里子目录放在 `docNamespace`（如 `blog/docs/寒枫的作品集`），
/// `filename` 只有文件名；URL = `{fileBase}/{namespace 各段}/{filename}`，逐段 URI 编码。

import '../../core/i18n/l10n.dart';

class Doc {
  const Doc({
    this.id = 0,
    required this.docId,
    this.title = '',
    this.description = '',
    this.filename = '',
    this.fileType = '',
    this.docNamespace = '',
    this.viewCount = 0,
    this.recommend = false,
    this.published,
    this.createTime = '',
    this.updateTime,
  });

  /// 数据库主键（管理端更新需要）。
  final int id;
  final String docId;
  final String title;
  final String description;
  final String filename;
  final String fileType;
  final String docNamespace;
  final int viewCount;
  final bool recommend;
  final bool? published;
  final String createTime;
  final String? updateTime;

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
    _ => L10n.tr('文件'),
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
      id: asInt(json['id']),
      docId: asString(json['docId']) ?? '',
      title: asString(json['title']) ?? '',
      description: asString(json['description']) ?? '',
      filename: asString(json['filename']) ?? '',
      fileType: asString(json['fileType']) ?? '',
      docNamespace: asString(json['docNamespace']) ?? '',
      viewCount: asInt(json['viewCount']),
      recommend: asBool(json['recommend']),
      published: json.containsKey('published')
          ? asBool(json['published'])
          : null,
      createTime: asString(json['createTime']) ?? '',
      updateTime: asString(json['updateTime']),
    );
  }

  Doc copyWith({
    int? id,
    String? docId,
    String? title,
    String? description,
    String? filename,
    String? fileType,
    String? docNamespace,
    int? viewCount,
    bool? recommend,
    bool? published,
    String? createTime,
    String? updateTime,
  }) {
    return Doc(
      id: id ?? this.id,
      docId: docId ?? this.docId,
      title: title ?? this.title,
      description: description ?? this.description,
      filename: filename ?? this.filename,
      fileType: fileType ?? this.fileType,
      docNamespace: docNamespace ?? this.docNamespace,
      viewCount: viewCount ?? this.viewCount,
      recommend: recommend ?? this.recommend,
      published: published ?? this.published,
      createTime: createTime ?? this.createTime,
      updateTime: updateTime ?? this.updateTime,
    );
  }
}

/// 服务端统一渲染的文库内容（docx/md/html 为清洗后的 HTML；pdf 时 html 为空）。
class DocRender {
  const DocRender({
    this.docId = '',
    this.title = '',
    this.type = '',
    this.html = '',
    this.version = '',
  });

  final String docId;
  final String title;
  final String type;
  final String html;
  final String version;

  factory DocRender.fromJson(Map<String, dynamic> json) {
    return DocRender(
      docId: asString(json['docId']) ?? '',
      title: asString(json['title']) ?? '',
      type: asString(json['type']) ?? '',
      html: asString(json['html']) ?? '',
      version: asString(json['version']) ?? '',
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
