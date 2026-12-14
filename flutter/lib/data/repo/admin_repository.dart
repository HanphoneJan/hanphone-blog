import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/md5.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/utils/image_compress.dart';
import '../api/admin_api.dart';
import '../api/admin_file_api.dart';
import '../model/admin_insight.dart';
import '../model/admin_stats.dart';
import '../model/admin_visitor.dart';
import '../model/blog.dart';
import '../model/comment.dart';
import '../model/doc.dart';
import '../model/essay.dart';
import '../model/file_entry.dart';
import '../model/friend_link.dart';
import '../model/hot.dart';
import '../model/mcp_key.dart';
import '../model/page_result.dart';
import '../model/person_info.dart';
import '../model/project.dart';
import '../model/user.dart';
import 'admin_payloads.dart';

final Provider<AdminFileApi> adminFileApiProvider = Provider<AdminFileApi>(
  (ref) => AdminFileApi(ref.watch(apiClientProvider)),
);

final Provider<AdminRepository> adminRepositoryProvider =
    Provider<AdminRepository>((ref) {
      return AdminRepository(
        api: AdminApi(ref.watch(apiClientProvider)),
        fileApi: ref.watch(adminFileApiProvider),
      );
    });

class AdminRepository {
  const AdminRepository({required this.api, required this.fileApi});

  final AdminApi api;
  final AdminFileApi fileApi;

  // ===== 概览 =====
  Future<AdminStats> stats() async {
    final values = await Future.wait<int>(<Future<int>>[
      api.blogCount().catchError((Object _) => 0),
      api.viewCount().catchError((Object _) => 0),
      api.commentCount().catchError((Object _) => 0),
      api.likeCount().catchError((Object _) => 0),
    ]);
    return AdminStats(
      blogCount: values[0],
      viewCount: values[1],
      commentCount: values[2],
      likeCount: values[3],
    );
  }

  Future<List<AdminMonthly>> monthly(String kind) async {
    final raw = await api.monthly(kind);
    return raw
        .map((item) {
          final parts = item.split(',');
          if (parts.length < 2) return null;
          final value = int.tryParse(parts[1].trim()) ?? 0;
          return AdminMonthly(label: parts[0].trim(), value: value);
        })
        .whereType<AdminMonthly>()
        .toList(growable: false);
  }

  Future<List<TagBlogCount>> tagsWithCount() => api.tagsWithCount();

  Future<List<Tag>> fullTags() => api.fullTags();

  Future<List<AdminTypeStat>> typeStats() async {
    final types = await api.typeStats();
    final sorted = <AdminTypeStat>[...types];
    sorted.sort((a, b) => b.blogCount.compareTo(a.blogCount));
    return sorted;
  }

  Future<List<BlogType>> fullTypes() => api.fullTypes();

  // ===== 访客 =====
  Future<AdminVisitorOverview> visitorOverview() => api.visitorOverview();

  Future<List<AdminVisitorArea>> visitorAreas() => api.visitorAreas();

  Future<AdminVisitorPage> visitorIps({
    String keyword = '',
    String sortBy = 'lastVisitTime',
    String order = 'desc',
    int page = 1,
    int pageSize = 20,
  }) {
    return api.visitorIps(
      keyword: keyword,
      sortBy: sortBy,
      order: order,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<void> clearVisitors() => api.clearVisitors();

  // ===== 评论 =====
  Future<List<Comment>> comments() => api.comments();

  Future<void> deleteComment(int id) => api.deleteComment(id);

  // ===== 随笔 =====
  Future<PageResult<Essay>> essays({int page = 1, int pageSize = 10}) =>
      api.essays(page: page, pageSize: pageSize);

  /// 新建：保存后再单独发布；修改：只改标题/正文/附件。
  Future<Essay> saveEssay({
    int? id,
    required String title,
    required String content,
    required int userId,
    required List<EssayFileUrl> files,
  }) async {
    final essay = await api.saveEssay(
      essayPayload(
        id: id,
        title: title,
        content: content,
        userId: userId,
        files: files,
      ),
    );
    if (id == null) {
      await api.publishEssay(essay.id, true);
    }
    return essay;
  }

  Future<void> publishEssay(int id, bool published) =>
      api.publishEssay(id, published);

  Future<void> recommendEssay(int id, bool recommend) =>
      api.recommendEssay(id, recommend);

  Future<void> deleteEssay(int id) => api.deleteEssay(id);

  // ===== 博客 =====
  Future<PageResult<Blog>> blogs({
    int page = 1,
    int pageSize = 10,
    String title = '',
  }) {
    return api.blogs(page: page, pageSize: pageSize, title: title);
  }

  Future<void> saveBlog(Blog blog, {required bool isNew}) {
    return api.saveBlog(blogPayload(blog, includeId: !isNew));
  }

  Future<void> toggleBlogPublished(Blog blog) {
    return api.saveBlog(blogPayload(blog.copyWith(published: !blog.published)));
  }

  Future<void> recommendBlog(int id, bool recommend) =>
      api.recommendBlog(id, recommend);

  Future<void> deleteBlog(int id) => api.deleteBlog(id);

  // ===== 标签 / 分类 =====
  Future<Tag> saveTag(int? id, String name) => api.saveTag(id, name);

  Future<void> deleteTag(int id) => api.deleteTag(id);

  Future<BlogType> saveType(int? id, String name, String? picUrl) =>
      api.saveType(id, name, picUrl);

  Future<void> deleteType(int id) => api.deleteType(id);

  // ===== 友链 / 项目 =====
  Future<List<FriendLink>> friendLinks() => api.friendLinks();

  Future<void> saveFriendLink(FriendLink link) =>
      api.saveFriendLink(friendLinkPayload(link));

  Future<void> deleteFriendLink(int id) => api.deleteFriendLink(id);

  Future<void> recommendFriendLink(int id, bool recommend) =>
      api.recommendFriendLink(id, recommend);

  Future<void> publishFriendLink(int id, bool published) =>
      api.publishFriendLink(id, published);

  Future<List<Project>> projects() => api.projects();

  Future<void> saveProject(Project project) =>
      api.saveProject(projectPayload(project));

  Future<void> deleteProject(int id) => api.deleteProject(id);

  Future<void> recommendProject(int id, bool recommend) =>
      api.recommendProject(id, recommend);

  Future<void> publishProject(int id, bool published) =>
      api.publishProject(id, published);

  // ===== 文库 =====
  Future<List<Doc>> docs() => api.docs();

  Future<Doc> doc(int id) => api.doc(id);

  Future<void> saveDoc(Doc doc) => api.saveDoc(docPayload(doc));

  Future<void> deleteDoc(int id) => api.deleteDoc(id);

  Future<void> recommendDoc(int id, bool recommend) =>
      api.recommendDoc(id, recommend);

  Future<void> publishDoc(int id, bool published) =>
      api.publishDoc(id, published);

  // ===== 用户 =====
  Future<List<User>> users() => api.users();

  Future<User> saveUser(Map<String, Object?> fields) => api.saveUser(fields);

  Future<void> resetUserPassword(int userId, String password) =>
      api.resetUserPassword(userId, password, passwordMd5: md5Hex(password));

  Future<void> deleteUser(int id) => api.deleteUser(id);

  Future<User> setAvatar(int userId, String url) => api.setAvatar(userId, url);

  Future<User> currentUser(int userId) => api.currentUser(userId);

  // ===== 个人中心 =====
  Future<List<PersonInfo>> personInfos() => api.personInfos();

  Future<void> savePersonInfo(PersonInfo item) =>
      api.savePersonInfo(personInfoPayload(item));

  Future<void> deletePersonInfo(int id) => api.deletePersonInfo(id);

  Future<List<McpKeySummary>> mcpKeys() => api.mcpKeys();

  Future<McpKeyCreated> createMcpKey(String name) => api.createMcpKey(name);

  Future<void> deleteMcpKey(int id) => api.deleteMcpKey(id);

  Future<void> toggleMcpKey(int id, bool active) =>
      api.toggleMcpKey(id, active);

  Future<McpKeyCreated> regenerateMcpKey(int id) => api.regenerateMcpKey(id);

  // ===== 聚合数据 =====
  Future<Map<String, Object?>> collectHot() => api.collectHot();

  Future<Map<String, Object?>> hotStatus() => api.hotStatus();

  Future<List<HotSourceStatus>> hotSources() async {
    final raw = await api.hotSources();
    return raw
        .whereType<Map>()
        .map(
          (item) => HotSourceStatus.fromJson(
            item.map((key, value) => MapEntry(key.toString(), value)),
          ),
        )
        .toList(growable: false);
  }

  Future<AdminCollectRunsPage> hotRuns({
    int page = 0,
    int size = 10,
    String triggerType = '',
    String result = '',
    String keyword = '',
    String order = 'newest',
    String? from,
  }) {
    return api.hotRuns(
      page: page,
      size: size,
      triggerType: triggerType,
      result: result,
      keyword: keyword,
      order: order,
      from: from,
    );
  }

  Future<AdminRebuildSummary> rebuildNormalization(bool dryRun) =>
      api.rebuildNormalization(dryRun);

  Future<AdminSummarySettings> summarySettings() => api.summarySettings();

  Future<AdminSummarySettings> saveSummarySettings(Map<String, String> body) =>
      api.saveSummarySettings(body);

  Future<String> testSummary() => api.testSummary();

  // ===== admin-file =====
  Future<UploadFileResult> uploadFile(
    XFile file, {
    required String namespace,
  }) async {
    final prepared = await compressForUpload(file);
    return fileApi.upload(prepared, namespace: namespace);
  }

  Future<List<UploadBatchItem>> uploadBatch(
    List<XFile> files, {
    required String namespace,
  }) async {
    final prepared = <XFile>[];
    for (final file in files) {
      prepared.add(await compressForUpload(file));
    }
    return fileApi.uploadBatch(prepared, namespace: namespace);
  }

  Future<FilesResult> files({String? namespace}) =>
      fileApi.files(namespace: namespace);

  Future<SimpleFileResult> deleteFileEntry({
    required String name,
    String? namespace,
    bool recursive = false,
  }) {
    return fileApi.delete(
      name: name,
      namespace: namespace,
      recursive: recursive,
    );
  }

  Future<SimpleFileResult> createDirectory({
    required String name,
    String? parentNamespace,
  }) {
    return fileApi.createDirectory(
      name: name,
      parentNamespace: parentNamespace,
    );
  }

  /// 删除刚上传但未入库的文件；失败由调用方忽略。
  Future<void> deleteUploadedFile(String url) async {
    final parsed = parseFileUrl(url);
    if (parsed == null) return;
    await fileApi.delete(
      name: parsed.$2,
      namespace: parsed.$1,
      recursive: false,
    );
  }

  static (String, String)? parseFileUrl(String url) {
    final index = url.indexOf('hanphone.top/');
    if (index < 0) return null;
    final path = url.substring(index + 'hanphone.top/'.length).split('?').first;
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    if (segments.length < 2) return null;
    final name = Uri.decodeComponent(segments.removeLast());
    return (segments.map(Uri.decodeComponent).join('/'), name);
  }
}
