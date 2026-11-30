import '../../core/config.dart';
import '../../core/net/api_client.dart';
import '../../core/net/api_result.dart';
import '../../core/utils/json.dart';
import '../../core/utils/pagination.dart';
import '../model/blog.dart';
import '../model/page_result.dart';
import '../model/site_stats.dart';

/// 博客公开接口（1:1 对应 android/.../data/api/BlogApi.kt，分批移植）。
class BlogApi {
  const BlogApi(this._client);

  final ApiClient _client;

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

  Future<SiteStats> siteStats() async {
    final response = await _client.blog.get<dynamic>('site-stats');
    return unwrapResult<SiteStats>(
      response,
      (data) => SiteStats.fromJson(asMap(data)),
    );
  }
}
