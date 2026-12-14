import 'package:dio/dio.dart';

import '../../core/net/api_client.dart';
import '../../core/net/api_exception.dart';
import '../../core/net/api_result.dart';
import '../../core/utils/json.dart';
import '../model/admin_insight.dart';
import '../model/admin_stats.dart';
import '../model/admin_visitor.dart';
import '../model/blog.dart';
import '../model/comment.dart';
import '../model/doc.dart';
import '../model/essay.dart';
import '../model/friend_link.dart';
import '../model/mcp_key.dart';
import '../model/page_result.dart';
import '../model/person_info.dart';
import '../model/project.dart';
import '../model/user.dart';

/// 后台管理接口（`/admin/**`）。`Token` 头由 `ApiClient.blog` 自动注入。
class AdminApi {
  const AdminApi(this._client);

  final ApiClient _client;

  Dio get _dio => _client.blog;

  // ===== 概览 =====
  Future<int> blogCount() async {
    final response = await _dio.get<dynamic>('admin/getBlogCount');
    return unwrapResult<int>(response, (data) => asInt(data));
  }

  Future<int> viewCount() async {
    final response = await _dio.get<dynamic>('admin/getViewCount');
    return unwrapResult<int>(response, (data) => asInt(data));
  }

  Future<int> commentCount() async {
    final response = await _dio.get<dynamic>('admin/getCommentCount');
    return unwrapResult<int>(response, (data) => asInt(data));
  }

  Future<int> likeCount() async {
    final response = await _dio.get<dynamic>('admin/getBlogLikes');
    return unwrapResult<int>(response, (data) => asInt(data));
  }

  Future<List<String>> monthly(String kind) async {
    final path = switch (kind) {
      'blogs' => 'admin/getBlogCountByMonth',
      'comments' => 'admin/getCommentCountByMonth',
      'likes' => 'admin/getLikesByMonth',
      'visits' => 'admin/getVisitCountByMonth',
      _ => 'admin/getViewCountByMonth',
    };
    final response = await _dio.get<dynamic>(path);
    return unwrapResult<List<String>>(response, _stringList);
  }

  Future<List<TagBlogCount>> tagsWithCount() async {
    final response = await _dio.get<dynamic>(
      'admin/getFullTagListAndBlogNumber',
    );
    return unwrapResult<List<TagBlogCount>>(
      response,
      (data) => asList(data, TagBlogCount.fromJson),
    );
  }

  Future<List<Tag>> fullTags() async {
    final response = await _dio.get<dynamic>('admin/getFullTagList');
    return unwrapResult<List<Tag>>(
      response,
      (data) => asList(data, Tag.fromJson),
    );
  }

  Future<List<AdminTypeStat>> typeStats() async {
    final response = await _dio.get<dynamic>('admin/getFullTypeList');
    return unwrapResult<List<AdminTypeStat>>(
      response,
      (data) => asList(data, AdminTypeStat.fromJson),
    );
  }

  Future<List<BlogType>> fullTypes() async {
    final response = await _dio.get<dynamic>('admin/getFullTypeList');
    return unwrapResult<List<BlogType>>(
      response,
      (data) => asList(data, BlogType.fromJson),
    );
  }

  // ===== 访客 =====
  Future<AdminVisitorOverview> visitorOverview() async {
    final response = await _dio.get<dynamic>('admin/visitor/overview');
    return unwrapResult<AdminVisitorOverview>(
      response,
      (data) => AdminVisitorOverview.fromJson(asMap(data)),
    );
  }

  Future<List<AdminVisitorArea>> visitorAreas() async {
    final response = await _dio.get<dynamic>('admin/visitor/area-list');
    return unwrapResult<List<AdminVisitorArea>>(
      response,
      (data) => asList(data, AdminVisitorArea.fromJson),
    );
  }

  Future<AdminVisitorPage> visitorIps({
    String? keyword,
    String sortBy = 'lastVisitTime',
    String order = 'desc',
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get<dynamic>(
      'admin/visitor/ip-list',
      queryParameters: <String, Object?>{
        'keyword': ?((keyword ?? '').trim().isEmpty ? null : keyword),
        'sortBy': sortBy,
        'order': order,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return unwrapResult<AdminVisitorPage>(
      response,
      (data) => AdminVisitorPage.fromJson(asMap(data)),
    );
  }

  Future<void> clearVisitors() async {
    final response = await _dio.post<dynamic>('admin/visitor/clear');
    requireAdminOk(response, fallbackMessage: '清理失败');
  }

  // ===== 评论 =====
  Future<List<Comment>> comments() async {
    final response = await _dio.get<dynamic>('admin/getCommentList');
    return unwrapResult<List<Comment>>(
      response,
      (data) => asList(data, Comment.fromJson),
    );
  }

  Future<void> deleteComment(int id) async {
    final response = await _dio.delete<dynamic>('comments/$id');
    requireAdminOk(response, fallbackMessage: '删除评论失败');
  }

  // ===== 随笔 =====
  Future<PageResult<Essay>> essays({int page = 1, int pageSize = 10}) async {
    final response = await _dio.get<dynamic>(
      'admin/essays',
      queryParameters: <String, Object?>{'page': page, 'pageSize': pageSize},
    );
    return unwrapResult<PageResult<Essay>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Essay.fromJson),
    );
  }

  Future<Essay> saveEssay(Map<String, Object?> body) async {
    final response = await _dio.post<dynamic>(
      'admin/essay',
      data: <String, Object?>{'essay': body},
    );
    return unwrapResult<Essay>(
      response,
      (data) => Essay.fromJson(asMap(data)),
      fallbackMessage: '保存随笔失败',
    );
  }

  Future<void> publishEssay(int id, bool published) async {
    final response = await _dio.post<dynamic>(
      'admin/essays/published',
      data: <String, Object?>{'essayId': id, 'published': published},
    );
    requireAdminOk(response, fallbackMessage: '发布失败');
  }

  Future<void> recommendEssay(int id, bool recommend) async {
    final response = await _dio.post<dynamic>(
      'admin/essays/recommend',
      data: <String, Object?>{'essayId': id, 'recommend': recommend},
    );
    requireAdminOk(response, fallbackMessage: '推荐失败');
  }

  Future<void> deleteEssay(int id) async {
    final response = await _dio.delete<dynamic>(
      'admin/essay/$id',
      queryParameters: <String, Object?>{'syncDeleteImage': true},
    );
    requireAdminOk(response, fallbackMessage: '删除随笔失败');
  }

  // ===== 博客 =====
  Future<PageResult<Blog>> blogs({
    int page = 1,
    int pageSize = 10,
    String title = '',
  }) async {
    final response = await _dio.post<dynamic>(
      'admin/getBlogList',
      data: <String, Object?>{
        'pagenum': page,
        'pagesize': pageSize,
        'title': title.trim().isEmpty ? null : title.trim(),
      },
    );
    return unwrapResult<PageResult<Blog>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Blog.fromJson),
    );
  }

  Future<void> saveBlog(Map<String, Object?> blog) async {
    final response = await _dio.post<dynamic>(
      'admin/blogs',
      data: <String, Object?>{'blog': blog},
    );
    requireAdminOk(response, fallbackMessage: '保存博客失败');
  }

  Future<void> recommendBlog(int id, bool recommend) async {
    final response = await _dio.post<dynamic>(
      'admin/blogs/recommend',
      data: <String, Object?>{'blogId': id, 'recommend': recommend},
    );
    requireAdminOk(response, fallbackMessage: '推荐失败');
  }

  Future<void> deleteBlog(int id) async {
    final response = await _dio.delete<dynamic>(
      'admin/blogs/$id',
      queryParameters: <String, Object?>{'syncDeleteImage': true},
    );
    requireAdminOk(response, fallbackMessage: '删除博客失败');
  }

  // ===== 标签 / 分类 =====
  Future<Tag> saveTag(int? id, String name) async {
    final response = await _dio.post<dynamic>(
      'admin/tags',
      data: <String, Object?>{
        'tag': <String, Object?>{'id': ?id, 'name': name},
      },
    );
    return unwrapResult<Tag>(
      response,
      (data) => Tag.fromJson(asMap(data)),
      fallbackMessage: '保存标签失败',
    );
  }

  Future<void> deleteTag(int id) async {
    final response = await _dio.delete<dynamic>('admin/tags/$id');
    requireAdminOk(response, fallbackMessage: '删除标签失败');
  }

  Future<BlogType> saveType(int? id, String name, String? picUrl) async {
    final response = await _dio.post<dynamic>(
      'admin/types',
      data: <String, Object?>{
        'type': <String, Object?>{
          'id': ?id,
          'name': name,
          'pic_url': picUrl ?? '',
        },
      },
    );
    return unwrapResult<BlogType>(
      response,
      (data) => BlogType.fromJson(asMap(data)),
      fallbackMessage: '保存分类失败',
    );
  }

  Future<void> deleteType(int id) async {
    final response = await _dio.delete<dynamic>(
      'admin/types/$id',
      queryParameters: <String, Object?>{'syncDeleteImage': true},
    );
    requireAdminOk(response, fallbackMessage: '删除分类失败');
  }

  // ===== 友链 =====
  Future<List<FriendLink>> friendLinks() async {
    final response = await _dio.get<dynamic>('admin/friendLinks');
    return unwrapResult<List<FriendLink>>(
      response,
      (data) => asList(data, FriendLink.fromJson),
    );
  }

  Future<void> saveFriendLink(Map<String, Object?> body) async {
    final response = await _dio.post<dynamic>(
      'admin/friendLink',
      data: <String, Object?>{'friendLink': body},
    );
    requireAdminOk(response, fallbackMessage: '保存友链失败');
  }

  Future<void> deleteFriendLink(int id) async {
    final response = await _dio.delete<dynamic>('admin/friendLink/$id');
    requireAdminOk(response, fallbackMessage: '删除友链失败');
  }

  Future<void> recommendFriendLink(int id, bool recommend) async {
    final response = await _dio.post<dynamic>(
      'admin/friendLinks/recommend',
      data: <String, Object?>{'friendLinkId': id, 'recommend': recommend},
    );
    requireAdminOk(response, fallbackMessage: '推荐失败');
  }

  Future<void> publishFriendLink(int id, bool published) async {
    final response = await _dio.post<dynamic>(
      'admin/friendLinks/published',
      data: <String, Object?>{'friendLinkId': id, 'published': published},
    );
    requireAdminOk(response, fallbackMessage: '上线失败');
  }

  // ===== 项目 =====
  Future<List<Project>> projects() async {
    final response = await _dio.get<dynamic>('admin/projects');
    return unwrapResult<List<Project>>(
      response,
      (data) => asList(data, Project.fromJson),
    );
  }

  Future<void> saveProject(Map<String, Object?> body) async {
    final response = await _dio.post<dynamic>(
      'admin/project',
      data: <String, Object?>{'project': body},
    );
    requireAdminOk(response, fallbackMessage: '保存项目失败');
  }

  Future<void> deleteProject(int id) async {
    final response = await _dio.delete<dynamic>(
      'admin/project/$id',
      queryParameters: <String, Object?>{'syncDeleteImage': true},
    );
    requireAdminOk(response, fallbackMessage: '删除项目失败');
  }

  Future<void> recommendProject(int id, bool recommend) async {
    final response = await _dio.post<dynamic>(
      'admin/projects/recommend',
      data: <String, Object?>{'projectId': id, 'recommend': recommend},
    );
    requireAdminOk(response, fallbackMessage: '推荐失败');
  }

  Future<void> publishProject(int id, bool published) async {
    final response = await _dio.post<dynamic>(
      'admin/projects/published',
      data: <String, Object?>{'projectId': id, 'published': published},
    );
    requireAdminOk(response, fallbackMessage: '发布失败');
  }

  // ===== 文库 =====
  Future<List<Doc>> docs() async {
    final response = await _dio.get<dynamic>('admin/docs');
    return unwrapResult<List<Doc>>(
      response,
      (data) => asList(data, Doc.fromJson),
    );
  }

  Future<Doc> doc(int id) async {
    final response = await _dio.get<dynamic>('admin/docs/$id');
    return unwrapResult<Doc>(
      response,
      (data) => Doc.fromJson(asMap(data)),
      fallbackMessage: '加载文库文件失败',
    );
  }

  Future<void> saveDoc(Map<String, Object?> body) async {
    final response = await _dio.post<dynamic>(
      'admin/doc',
      data: <String, Object?>{'doc': body},
    );
    requireAdminOk(response, fallbackMessage: '保存文库文件失败');
  }

  Future<void> deleteDoc(int id) async {
    final response = await _dio.delete<dynamic>('admin/doc/$id');
    requireAdminOk(response, fallbackMessage: '删除文库文件失败');
  }

  Future<void> recommendDoc(int id, bool recommend) async {
    final response = await _dio.post<dynamic>(
      'admin/docs/recommend',
      data: <String, Object?>{'docId': id, 'recommend': recommend},
    );
    requireAdminOk(response, fallbackMessage: '推荐失败');
  }

  Future<void> publishDoc(int id, bool published) async {
    final response = await _dio.post<dynamic>(
      'admin/docs/published',
      data: <String, Object?>{'docId': id, 'published': published},
    );
    requireAdminOk(response, fallbackMessage: '发布失败');
  }

  // ===== 用户 =====
  Future<List<User>> users() async {
    final response = await _dio.get<dynamic>('admin/users');
    return unwrapResult<List<User>>(
      response,
      (data) => asList(data, User.fromJson),
    );
  }

  Future<User> saveUser(Map<String, Object?> fields) async {
    final response = await _dio.post<dynamic>(
      'admin/user',
      data: <String, Object?>{'user': fields},
    );
    return unwrapResult<User>(
      response,
      (data) => User.fromJson(asMap(data)),
      fallbackMessage: '保存用户失败',
    );
  }

  Future<void> resetUserPassword(int userId, String newPassword, {String? passwordMd5}) async {
    final response = await _dio.post<dynamic>(
      'admin/user/resetPassword',
      data: <String, String>{
        'userId': '$userId',
        'newPassword': newPassword,
        'passwordMd5': ?passwordMd5,
      },
    );
    requireAdminOk(response, fallbackMessage: '重置密码失败');
  }

  Future<void> deleteUser(int id) async {
    final response = await _dio.delete<dynamic>('admin/users/$id');
    requireAdminOk(response, fallbackMessage: '删除用户失败');
  }

  Future<User> setAvatar(int userId, String url) async {
    final response = await _dio.post<dynamic>(
      'admin/setAvatar',
      data: <String, Object?>{'pic_url': url, 'user_id': userId},
    );
    return unwrapResult<User>(
      response,
      (data) => User.fromJson(asMap(data)),
      fallbackMessage: '设置头像失败',
    );
  }

  Future<User> currentUser(int userId) async {
    final response = await _dio.post<dynamic>(
      'user/current',
      data: <String, Object?>{'userId': userId},
    );
    return unwrapResult<User>(
      response,
      (data) => User.fromJson(asMap(data)),
      fallbackMessage: '加载资料失败',
    );
  }

  // ===== 个人中心 =====
  Future<List<PersonInfo>> personInfos() async {
    final response = await _dio.get<dynamic>('admin/personInfos');
    return unwrapResult<List<PersonInfo>>(
      response,
      (data) => asList(data, PersonInfo.fromJson),
    );
  }

  Future<void> savePersonInfo(Map<String, Object?> fields) async {
    final response = await _dio.post<dynamic>(
      'admin/personInfo',
      data: <String, Object?>{'personInfo': fields},
    );
    requireAdminOk(response, fallbackMessage: '保存条目失败');
  }

  Future<void> deletePersonInfo(int id) async {
    final response = await _dio.delete<dynamic>('admin/personInfo/$id');
    requireAdminOk(response, fallbackMessage: '删除条目失败');
  }

  Future<List<McpKeySummary>> mcpKeys() async {
    final response = await _dio.get<dynamic>('admin/mcp-keys');
    return unwrapResult<List<McpKeySummary>>(
      response,
      (data) => asList(data, McpKeySummary.fromJson),
    );
  }

  Future<McpKeyCreated> createMcpKey(String name) async {
    final response = await _dio.post<dynamic>(
      'admin/mcp-keys',
      data: <String, Object?>{'name': name},
    );
    return unwrapResult<McpKeyCreated>(
      response,
      (data) => McpKeyCreated.fromJson(asMap(data)),
      fallbackMessage: '创建密钥失败',
    );
  }

  Future<void> deleteMcpKey(int id) async {
    final response = await _dio.delete<dynamic>('admin/mcp-keys/$id');
    requireAdminOk(response, fallbackMessage: '删除密钥失败');
  }

  Future<void> toggleMcpKey(int id, bool active) async {
    final response = await _dio.post<dynamic>(
      'admin/mcp-keys/$id/toggle',
      data: <String, Object?>{'active': active},
    );
    requireAdminOk(response, fallbackMessage: '操作失败');
  }

  Future<McpKeyCreated> regenerateMcpKey(int id) async {
    final response = await _dio.post<dynamic>('admin/mcp-keys/$id/regenerate');
    return unwrapResult<McpKeyCreated>(
      response,
      (data) => McpKeyCreated.fromJson(asMap(data)),
      fallbackMessage: '轮转密钥失败',
    );
  }

  // ===== 聚合数据 =====
  Future<Map<String, Object?>> collectHot() async {
    final response = await _dio.post<dynamic>('admin/hot/collect');
    return unwrapResult<Map<String, Object?>>(
      response,
      (data) => asMap(data).cast<String, Object?>(),
      fallbackMessage: '触发采集失败',
    );
  }

  Future<Map<String, Object?>> hotStatus() async {
    final response = await _dio.get<dynamic>('admin/hot/status');
    return unwrapResult<Map<String, Object?>>(
      response,
      (data) => asMap(data).cast<String, Object?>(),
      fallbackMessage: '获取状态失败',
    );
  }

  Future<List<dynamic>> hotSources() async {
    final response = await _dio.get<dynamic>('admin/hot/sources');
    return unwrapResult<List<dynamic>>(
      response,
      (data) => data is List ? data : const <dynamic>[],
      fallbackMessage: '获取信源失败',
    );
  }

  Future<AdminCollectRunsPage> hotRuns({
    int page = 0,
    int size = 10,
    String? triggerType,
    String? result,
    String? keyword,
    String? from,
    String? to,
    String order = 'newest',
  }) async {
    final response = await _dio.get<dynamic>(
      'admin/hot/runs/page',
      queryParameters: <String, Object?>{
        'page': page,
        'size': size,
        'triggerType': ?_blankToNull(triggerType),
        'result': ?_blankToNull(result),
        'q': ?_blankToNull(keyword),
        'from': ?_blankToNull(from),
        'to': ?_blankToNull(to),
        'order': order,
      },
    );
    return unwrapResult<AdminCollectRunsPage>(
      response,
      (data) => AdminCollectRunsPage.fromJson(asMap(data)),
      fallbackMessage: '加载采集记录失败',
    );
  }

  Future<AdminRebuildSummary> rebuildNormalization(bool dryRun) async {
    final response = await _dio.post<dynamic>(
      'admin/hot/models/rebuild-normalization',
      queryParameters: <String, Object?>{'dryRun': dryRun},
    );
    return unwrapResult<AdminRebuildSummary>(
      response,
      (data) => AdminRebuildSummary.fromJson(asMap(data)),
      fallbackMessage: '模型归一重建失败',
    );
  }

  Future<AdminSummarySettings> summarySettings() async {
    final response = await _dio.get<dynamic>('admin/hot/settings/summary');
    return unwrapResult<AdminSummarySettings>(
      response,
      (data) => AdminSummarySettings.fromJson(asMap(data)),
      fallbackMessage: '加载摘要配置失败',
    );
  }

  Future<AdminSummarySettings> saveSummarySettings(
    Map<String, String> body,
  ) async {
    final response = await _dio.put<dynamic>(
      'admin/hot/settings/summary',
      data: body,
    );
    return unwrapResult<AdminSummarySettings>(
      response,
      (data) => AdminSummarySettings.fromJson(asMap(data)),
      fallbackMessage: '保存摘要配置失败',
    );
  }

  Future<String> testSummary() async {
    final response = await _dio.post<dynamic>(
      'admin/hot/settings/summary/test',
    );
    return unwrapResult<String>(
      response,
      (data) => asString(data) ?? '',
      fallbackMessage: '测试失败',
    );
  }
}

List<String> _stringList(Object? data) {
  if (data is! List) return const <String>[];
  return data.map((item) => item.toString()).toList(growable: false);
}

String? _blankToNull(String? value) {
  final text = value?.trim() ?? '';
  return text.isEmpty ? null : text;
}

/// 后台写接口：`flag=true` 且 `code=200` 才算成功。
void requireAdminOk(
  Response<dynamic> response, {
  required String fallbackMessage,
}) {
  final json = asMap(response.data);
  final code = json['code'] == null ? 200 : asInt(json['code']);
  if (json['flag'] == true && code == 200) return;
  final message = asString(json['message']) ?? asString(json['msg']);
  throw ApiException(
    message != null && message.isNotEmpty ? message : fallbackMessage,
    code: code,
  );
}
