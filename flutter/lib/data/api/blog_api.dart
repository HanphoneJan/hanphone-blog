import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/config.dart';
import '../../core/net/api_client.dart';
import '../../core/net/api_result.dart';
import '../../core/utils/json.dart';
import '../../core/utils/pagination.dart';
import '../model/blog.dart';
import '../model/bookmark.dart';
import '../model/bookmark_status.dart';
import '../model/comment.dart';
import '../model/doc.dart';
import '../model/essay.dart';
import '../model/friend_link.dart';
import '../model/hot.dart';
import '../model/login_session.dart';
import '../model/message.dart';
import '../model/notification.dart';
import '../model/page_result.dart';
import '../model/project.dart';
import '../model/search_result.dart';
import '../model/site_stats.dart';
import '../model/user.dart';

/// 站点公开接口。逐组对照 android/.../data/api/BlogApi.kt 移植。
class BlogApi {
  const BlogApi(this._client);

  final ApiClient _client;

  // ===== 博客 =====
  Future<PageResult<Blog>> blogs({int page = 1, int? size}) async {
    final response = await _client.blog.get<dynamic>(
      'blogs',
      queryParameters: ApiPaging.blogList(
        page: page,
        size: size ?? AppConfig.pageSize,
      ),
    );
    return unwrapResult<PageResult<Blog>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Blog.fromJson),
    );
  }

  Future<Blog> blog(int id) async {
    final response = await _client.blog.get<dynamic>('blog/$id');
    return unwrapResult<Blog>(response, (data) => Blog.fromJson(asMap(data)));
  }

  Future<PageResult<Blog>> blogsByType(
    int typeId, {
    int page = 1,
    int size = AppConfig.pageSize,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'types/$typeId',
      queryParameters: ApiPaging.springPage(page: page, size: size),
    );
    return unwrapResult<PageResult<Blog>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Blog.fromJson),
    );
  }

  Future<PageResult<Blog>> blogsByTag(
    int tagId, {
    int page = 1,
    int size = AppConfig.pageSize,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'tags/$tagId',
      queryParameters: ApiPaging.springPage(page: page, size: size),
    );
    return unwrapResult<PageResult<Blog>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Blog.fromJson),
    );
  }

  Future<List<Blog>> randomBlogs({int? excludeId, int size = 3}) async {
    final response = await _client.blog.get<dynamic>(
      'blogs/random',
      queryParameters: <String, Object?>{'excludeId': excludeId, 'size': size},
    );
    return unwrapResult<List<Blog>>(
      response,
      (data) => asList(data, Blog.fromJson),
    );
  }

  Future<List<Blog>> recommendBlogs() async {
    final response = await _client.blog.get<dynamic>('getRecommendBlogList');
    return unwrapResult<List<Blog>>(
      response,
      (data) => asList(data, Blog.fromJson),
    );
  }

  Future<List<BlogType>> types() async {
    final response = await _client.blog.get<dynamic>('getFullTypeList');
    return unwrapResult<List<BlogType>>(
      response,
      (data) => asList(data, BlogType.fromJson),
    );
  }

  Future<List<Tag>> tags() async {
    final response = await _client.blog.get<dynamic>('getFullTagList');
    return unwrapResult<List<Tag>>(
      response,
      (data) => asList(data, Tag.fromJson),
    );
  }

  Future<Map<String, List<Blog>>> archive() async {
    final response = await _client.blog.get<dynamic>('archiveBlog');
    return unwrapResult<Map<String, List<Blog>>>(response, (data) {
      return asMap(data)
          .map((year, blogs) => MapEntry(year, asList(blogs, Blog.fromJson)));
    });
  }

  Future<SiteStats> siteStats() async {
    final response = await _client.blog.get<dynamic>('site-stats');
    return unwrapResult<SiteStats>(
      response,
      (data) => SiteStats.fromJson(asMap(data)),
    );
  }

  /// 累计访问量（服务端每次调用会 +1，与原生一致，只在「我的」拉取）。
  Future<int> visitCount() async {
    final response = await _client.blog.get<dynamic>('visit-count');
    return unwrapResult<int>(response, (data) => asInt(data));
  }

  // ===== 评论 / 点赞 =====
  Future<List<Comment>> comments(int blogId) async {
    final response = await _client.blog.get<dynamic>('comments/$blogId');
    return unwrapResult<List<Comment>>(
      response,
      (data) => asList(data, Comment.fromJson),
    );
  }

  Future<Comment> postComment({
    required int blogId,
    required int userId,
    required String content,
    int? parentId,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'comments',
      data: <String, Object?>{
        'blogId': blogId,
        'userId': userId,
        'content': content,
        'parentId': ?parentId,
      },
    );
    return unwrapResult<Comment>(
      response,
      (data) => Comment.fromJson(asMap(data)),
      fallbackMessage: '评论失败，请稍后重试',
    );
  }

  Future<void> likeBlog({
    required int blogId,
    required int userId,
    required bool isLike,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'blog/$blogId/like',
      data: <String, Object?>{
        'userId': userId,
        'blogId': blogId,
        'isLike': isLike,
      },
    );
    requireOk(response, fallbackMessage: '点赞失败');
  }

  // ===== 随笔 =====
  Future<PageResult<Essay>> essays({int page = 1, int size = 10}) async {
    final response = await _client.blog.get<dynamic>(
      'essays',
      queryParameters: ApiPaging.essayList(page: page, size: size),
    );
    return unwrapResult<PageResult<Essay>>(
      response,
      (data) => PageResult.fromJson(asMap(data), Essay.fromJson),
    );
  }

  Future<Essay> essay(int id) async {
    final response = await _client.blog.get<dynamic>('essays/$id');
    return unwrapResult<Essay>(response, (data) => Essay.fromJson(asMap(data)));
  }

  Future<List<EssayComment>> essayComments(int essayId) async {
    final response = await _client.blog.get<dynamic>(
      'essays/$essayId/comments',
    );
    return unwrapResult<List<EssayComment>>(
      response,
      (data) => asList(data, EssayComment.fromJson),
    );
  }

  Future<EssayComment> postEssayComment({
    required int essayId,
    required int userId,
    required String content,
    int? parentCommentId,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'essays/$essayId/comments',
      data: <String, Object?>{
        'userId': userId,
        'content': content,
        'parentCommentId': ?parentCommentId,
      },
    );
    return unwrapResult<EssayComment>(
      response,
      (data) => EssayComment.fromJson(asMap(data)),
      fallbackMessage: '评论失败，请稍后重试',
    );
  }

  Future<void> likeEssay({
    required int essayId,
    required int userId,
    required bool isLike,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'essays/$essayId/like',
      data: <String, Object?>{
        'userId': userId,
        'essayId': essayId,
        'isLike': isLike,
      },
    );
    requireOk(response, fallbackMessage: '点赞失败');
  }

  // ===== 搜索 / 项目 / 文库 =====
  Future<List<SearchResultItem>> search(
    String query, {
    String? type,
    int limit = 20,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'search',
      queryParameters: <String, Object?>{
        'query': query,
        if (type != null && type.isNotEmpty) 'type': type,
        'limit': limit,
      },
    );
    return unwrapResult<List<SearchResultItem>>(
      response,
      (data) => asList(data, SearchResultItem.fromJson),
    );
  }

  /// 猜你想搜：后端热搜词（已带「热门标签」兜底）
  Future<List<String>> searchHot({int limit = 8}) async {
    final response = await _client.blog.get<dynamic>(
      'search/hot',
      queryParameters: <String, Object?>{'limit': limit},
    );
    return unwrapResult<List<String>>(
      response,
      (data) => asList(data, (item) => item.toString()).toList(growable: false),
    );
  }

  /// 搜索关键词旁路统计：服务端永远返回成功；调用方 fire-and-forget，失败不提示
  Future<void> recordSearchKeyword(String word) async {
    await _client.blog.post<dynamic>(
      'search/keyword',
      data: <String, Object?>{'keyword': word},
    );
  }

  Future<List<Project>> projects({int? type}) async {
    final response = await _client.blog.get<dynamic>(
      'projects',
      queryParameters: type == null ? null : <String, Object?>{'type': type},
    );
    return unwrapResult<List<Project>>(
      response,
      (data) => asList(data, Project.fromJson),
    );
  }

  Future<List<Doc>> docs() async {
    final response = await _client.blog.get<dynamic>('docs');
    return unwrapResult<List<Doc>>(
      response,
      (data) => asList(data, Doc.fromJson),
    );
  }

  Future<DocRender> docRender(String docId) async {
    final response = await _client.blog.get<dynamic>(
      'docs/${Uri.encodeComponent(docId)}/render',
    );
    return unwrapResult<DocRender>(
      response,
      (data) => DocRender.fromJson(asMap(data)),
    );
  }

  Future<Uint8List> docFileBytes(String docId) async {
    final response = await _client.blog.get<List<int>>(
      'docs/${Uri.encodeComponent(docId)}/file',
      options: Options(responseType: ResponseType.bytes),
    );
    final data = response.data;
    return data == null ? Uint8List(0) : Uint8List.fromList(data);
  }

  /// 原始 HTML 文档（供移动端 WebView 保留完整样式/交互），走服务端 sandbox 响应
  Future<String> docRawHtml(String docId) async {
    final response = await _client.blog.get<String>(
      'docs/${Uri.encodeComponent(docId)}/html',
      options: Options(responseType: ResponseType.plain),
    );
    return response.data ?? '';
  }

  Future<void> incrementDocView(String docId) async {
    final response = await _client.blog.post<dynamic>(
      'docs/${Uri.encodeComponent(docId)}/view',
    );
    final json = asMap(response.data);
    if (json['flag'] != true) {
      // 浏览量上报失败不影响阅读，只留日志。
      return;
    }
  }

  // ===== 收藏 =====
  Future<BookmarkStatus> bookmarkStatus(String type, String key) async {
    final response = await _client.blog.get<dynamic>(
      'bookmarks/status',
      queryParameters: <String, Object?>{'type': type, 'key': key},
    );
    return unwrapResult<BookmarkStatus>(
      response,
      (data) => BookmarkStatus.fromJson(asMap(data)),
    );
  }

  Future<BookmarkStatus> addBookmark(String type, String key) async {
    final response = await _client.blog.post<dynamic>(
      'bookmarks',
      data: <String, String>{'type': type, 'key': key},
    );
    return unwrapResult<BookmarkStatus>(
      response,
      (data) => BookmarkStatus.fromJson(asMap(data)),
    );
  }

  Future<BookmarkStatus> removeBookmark(String type, String key) async {
    final response = await _client.blog.delete<dynamic>(
      'bookmarks/${Uri.encodeComponent(type)}/${Uri.encodeComponent(key)}',
    );
    return unwrapResult<BookmarkStatus>(
      response,
      (data) => BookmarkStatus.fromJson(asMap(data)),
    );
  }

  Future<List<BookmarkItem>> bookmarks({String? type}) async {
    final response = await _client.blog.get<dynamic>(
      'bookmarks',
      queryParameters: type == null ? null : <String, Object?>{'type': type},
    );
    return unwrapResult<List<BookmarkItem>>(
      response,
      (data) => asList(data, BookmarkItem.fromJson),
    );
  }

  // ===== 用户资料 =====
  Future<User> currentUser(int userId) async {
    final response = await _client.blog.post<dynamic>(
      'user/current',
      data: <String, Object?>{'userId': userId},
    );
    return unwrapResult<User>(response, (data) => User.fromJson(asMap(data)));
  }

  Future<User> updateCurrentUser({
    required int userId,
    required Map<String, String> user,
    String? captcha,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'user/current/update',
      data: <String, Object?>{
        'userId': userId,
        'user': user,
        'captcha': ?captcha,
      },
    );
    return unwrapResult<User>(response, (data) => User.fromJson(asMap(data)));
  }

  // ===== 登录设备 =====
  Future<List<LoginSession>> sessions() async {
    final response = await _client.blog.get<dynamic>('auth/sessions');
    return unwrapResult<List<LoginSession>>(
      response,
      (data) => asList(data, LoginSession.fromJson),
    );
  }

  Future<void> revokeSession(String sid) async {
    final response = await _client.blog.delete<dynamic>(
      'auth/sessions/${Uri.encodeComponent(sid)}',
    );
    requireOk(response, fallbackMessage: '下线失败');
  }

  // ===== 站内通知 =====
  Future<NotificationPage> notifications({int page = 1, int size = 20}) async {
    final response = await _client.blog.get<dynamic>(
      'notifications',
      queryParameters: <String, Object?>{'page': page, 'size': size},
    );
    return unwrapResult<NotificationPage>(
      response,
      (data) => NotificationPage.fromJson(asMap(data)),
    );
  }

  Future<int> notificationUnreadCount() async {
    final response = await _client.blog.get<dynamic>(
      'notifications/unread-count',
    );
    return unwrapResult<int>(response, (data) => asInt(asMap(data)['count']));
  }

  Future<void> markNotificationRead(int id) async {
    final response = await _client.blog.post<dynamic>('notifications/$id/read');
    requireOk(response, fallbackMessage: '标记已读失败');
  }

  Future<void> markAllNotificationsRead() async {
    final response = await _client.blog.post<dynamic>('notifications/read-all');
    requireOk(response, fallbackMessage: '标记已读失败');
  }

  // ===== 热点聚合（洞察）=====
  Future<HotOverview> hotOverview() async {
    final response = await _client.blog.get<dynamic>('hot/overview');
    return unwrapResult<HotOverview>(
      response,
      (data) => HotOverview.fromJson(asMap(data)),
    );
  }

  Future<List<HotFeedItem>> hotFeed({String? category, int limit = 30}) async {
    final response = await _client.blog.get<dynamic>(
      'hot/feed',
      queryParameters: <String, Object?>{'category': ?category, 'limit': limit},
    );
    return unwrapResult<List<HotFeedItem>>(
      response,
      (data) => asList(data, HotFeedItem.fromJson),
    );
  }

  Future<List<HotSourceStatus>> hotSources() async {
    final response = await _client.blog.get<dynamic>('hot/sources');
    return unwrapResult<List<HotSourceStatus>>(
      response,
      (data) => asList(data, HotSourceStatus.fromJson),
    );
  }

  Future<ModelLeaderboard> hotLeaderboard(
    String modality, {
    bool normalized = true,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'hot/leaderboards',
      queryParameters: <String, Object?>{
        'modality': modality,
        'normalized': normalized,
      },
    );
    return unwrapResult<ModelLeaderboard>(
      response,
      (data) => ModelLeaderboard.fromJson(asMap(data)),
    );
  }

  Future<List<BenchmarkMeta>> hotBenchmarks() async {
    final response = await _client.blog.get<dynamic>('hot/benchmarks');
    return unwrapResult<List<BenchmarkMeta>>(
      response,
      (data) => asList(data, BenchmarkMeta.fromJson),
    );
  }

  Future<List<ModelBenchmarkRow>> hotModels({
    String? q,
    String? vendor,
    String sort = 'newest',
    int limit = 30,
    bool normalized = true,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'hot/models',
      queryParameters: <String, Object?>{
        'q': ?q,
        'vendor': ?vendor,
        'sort': sort,
        'limit': limit,
        'normalized': normalized,
      },
    );
    return unwrapResult<List<ModelBenchmarkRow>>(
      response,
      (data) => asList(data, ModelBenchmarkRow.fromJson),
    );
  }

  Future<List<Vendor>> hotVendors({bool normalized = true}) async {
    final response = await _client.blog.get<dynamic>(
      'hot/vendors',
      queryParameters: <String, Object?>{'normalized': normalized},
    );
    return unwrapResult<List<Vendor>>(
      response,
      (data) => asList(data, Vendor.fromJson),
    );
  }

  Future<ModelCompare> hotCompare(
    List<String> keys, {
    bool normalized = true,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'hot/models/compare',
      queryParameters: <String, Object?>{
        'keys': keys,
        'normalized': normalized,
      },
    );
    return unwrapResult<ModelCompare>(
      response,
      (data) => ModelCompare.fromJson(asMap(data)),
    );
  }

  Future<LeaderboardTrend> hotLeaderboardTrend(
    String modality, {
    int days = 30,
    int top = 5,
  }) async {
    final response = await _client.blog.get<dynamic>(
      'hot/leaderboards/trend',
      queryParameters: <String, Object?>{
        'modality': modality,
        'days': days,
        'top': top,
      },
    );
    return unwrapResult<LeaderboardTrend>(
      response,
      (data) => LeaderboardTrend.fromJson(asMap(data)),
    );
  }

  // ===== 留言板 / 友链 =====
  Future<List<Message>> messages() async {
    final response = await _client.blog.get<dynamic>('messages');
    return unwrapResult<List<Message>>(
      response,
      (data) => asList(data, Message.fromJson),
    );
  }

  Future<Message> postMessage({
    required String nickname,
    required String content,
    String avatar = '',
    int? parentId,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'messages',
      data: <String, Object?>{
        'message': <String, Object?>{
          'content': content,
          'nickname': nickname,
          'avatar': avatar,
          'parentId': parentId ?? -1,
        },
      },
    );
    return unwrapResult<Message>(
      response,
      (data) => Message.fromJson(asMap(data)),
      fallbackMessage: '留言失败，请稍后重试',
    );
  }

  Future<List<FriendLink>> friendLinks() async {
    final response = await _client.blog.get<dynamic>('friendLinks');
    return unwrapResult<List<FriendLink>>(
      response,
      (data) => asList(data, FriendLink.fromJson),
    );
  }

  Future<FriendLink> applyFriendLink({
    required String name,
    required String url,
    required String description,
    String? avatar,
    String? applyText,
  }) async {
    final response = await _client.blog.post<dynamic>(
      'friendLinks/apply',
      data: <String, Object?>{
        'name': name,
        'url': url,
        'description': description,
        'type': 'friend',
        'recommend': false,
        'published': false,
        'avatar': avatar ?? '',
        'applyText': ?applyText,
      },
    );
    return unwrapResult<FriendLink>(
      response,
      (data) => FriendLink.fromJson(asMap(data)),
      fallbackMessage: '申请失败，请稍后重试',
    );
  }
}
