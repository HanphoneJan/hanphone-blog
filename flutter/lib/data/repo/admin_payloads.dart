import '../model/blog.dart';
import '../model/doc.dart';
import '../model/essay.dart';
import '../model/friend_link.dart';
import '../model/person_info.dart';
import '../model/project.dart';

/// 后台写接口的 payload 纯函数，便于单测。
///
/// 规则（来自原生 AdminRepo.kt / 后端实现）：
/// - 博客更新必须回传全部 boolean 和完整 tags；新建不带 id；
/// - 清空封面/简介要传空字符串（null 会被忽略）；
/// - 随笔保存不读 published/recommend；
/// - 友链同时回传 url / linkUrl，更新不传 applyText；
/// - PersonInfo 的可选字段传空字符串（库为 NOT NULL）。

Map<String, Object?> blogPayload(Blog blog, {bool includeId = true}) {
  return <String, Object?>{
    if (includeId) 'id': blog.id,
    'title': blog.title,
    'content': blog.content,
    // 空串用于清空封面/简介；后端对空封面会回退分类图。
    'description': blog.description ?? '',
    'firstPicture': blog.firstPicture ?? '',
    'flag': blog.flag,
    'commentabled': blog.commentabled,
    'shareStatement': blog.shareStatement,
    'published': blog.published,
    'recommend': blog.recommend,
    'type': blog.type == null ? null : <String, Object?>{'id': blog.type!.id},
    'tags': blog.tags
        .map((tag) => <String, Object?>{'id': tag.id})
        .toList(growable: false),
    'user': blog.user == null ? null : <String, Object?>{'id': blog.user!.id},
  };
}

Map<String, Object?> essayPayload({
  int? id,
  required String title,
  required String content,
  required int userId,
  required List<EssayFileUrl> files,
}) {
  return <String, Object?>{
    'id': ?id,
    'title': title,
    'content': content,
    'user_id': userId,
    'essayFileUrls': files
        .map(
          (file) => <String, Object?>{
            'url': file.url,
            'urlType': file.urlType ?? 'OTHER',
            'width': file.width,
            'height': file.height,
            'thumbPath': file.thumbPath,
          },
        )
        .toList(growable: false),
  };
}

Map<String, Object?> friendLinkPayload(FriendLink link) {
  return <String, Object?>{
    if (link.id > 0) 'id': link.id,
    'type': link.type,
    'name': link.name,
    'description': link.description,
    'url': link.url,
    'linkUrl': (link.linkUrl != null && link.linkUrl!.isNotEmpty)
        ? link.linkUrl
        : link.url,
    'avatar': link.avatar ?? '',
    'color': link.color ?? '',
    'siteshot': link.siteshot ?? '',
    'rss': link.rss ?? '',
    'nickname': link.nickname ?? '',
    'recommend': link.recommend,
    'published': link.published == true,
    // 注意：不传 applyText；后端 update 忽略 null，原文会保留。
  };
}

Map<String, Object?> projectPayload(Project project) {
  return <String, Object?>{
    if (project.id > 0) 'id': project.id,
    'title': project.title,
    'content': project.content,
    'pic_url': project.picUrl ?? '',
    'url': project.url ?? '',
    'techs': project.techs,
    'type': project.type,
    'recommend': project.recommend,
    'published': project.published == true,
  };
}

Map<String, Object?> docPayload(Doc doc) {
  return <String, Object?>{
    if (doc.id > 0) 'id': doc.id,
    'docId': doc.docId,
    'title': doc.title,
    'description': doc.description,
    'filename': doc.filename,
    'fileType': doc.fileType,
    'docNamespace': doc.docNamespace.trim().isEmpty
        ? 'blog/docs'
        : doc.docNamespace.trim(),
    'recommend': doc.recommend,
    'published': doc.published == true,
  };
}

Map<String, Object?> personInfoPayload(PersonInfo item) {
  return <String, Object?>{
    if (item.id != null) 'id': item.id,
    'category': item.category,
    'name': item.name ?? '',
    'description': item.description ?? '',
    'pic_url': item.picUrl ?? '',
    'url': item.url ?? '',
    'icon_src': item.iconSrc ?? '',
    'rank': item.rank ?? 0,
  };
}

Map<String, String> summarySettingsPayload({
  required String baseUrl,
  required String model,
  required String headers,
  String? apiKey,
  bool? enabled,
}) {
  return <String, String>{
    'baseUrl': baseUrl.trim(),
    'model': model.trim(),
    'headers': headers.trim(),
    if (apiKey != null && apiKey.trim().isNotEmpty) 'apiKey': apiKey.trim(),
    if (enabled != null) 'enabled': enabled ? 'true' : 'false',
  };
}
