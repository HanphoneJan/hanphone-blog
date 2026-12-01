/// 缓存 key 集中管理，避免各页面各写一份格式。
abstract final class CacheKeys {
  static const String siteStats = 'site-stats.v1';
  static const String visitCount = 'visit-count.v1';
  static const String home = 'home.v1';

  static String blogList(int page, int size) => 'blogs.$page.$size.v1';
  static String blogDetail(int id) => 'blog.$id.v1';
  static String essayList(int page, int size) => 'essays.$page.$size.v1';
  static String essayDetail(int id) => 'essay.$id.v1';
}
