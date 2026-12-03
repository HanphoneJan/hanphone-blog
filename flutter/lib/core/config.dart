/// 运行期配置。所有地址都可用 `--dart-define` 覆盖，便于本地联调。
abstract final class AppConfig {
  static const String appName = '云林有风';
  static const String version = '1.1.4';

  /// 站点根地址（照片墙等站内页面、OAuth 中转页）。
  static const String siteBase = String.fromEnvironment(
    'SITE_BASE_URL',
    defaultValue: 'https://hanphone.cn',
  );

  /// 博客 REST（nginx 会剥掉 `/api` 前缀）。
  static const String apiBase = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '$siteBase/api/',
  );

  /// 技术文档站（VuePress 独立站点，带 PWA 离线包）。
  static const String docsSite = String.fromEnvironment(
    'DOCS_SITE_URL',
    defaultValue: 'https://docs.hanphone.cn',
  );

  /// 聊天服务（socket.io 与 REST 同源不同前缀）。
  static const String chatBase = String.fromEnvironment(
    'CHAT_API_BASE_URL',
    defaultValue: '$siteBase/chat-api/',
  );

  /// 站点 BFF（音乐等）。
  static const String nextBase = String.fromEnvironment(
    'NEXT_API_BASE_URL',
    defaultValue: '$siteBase/next-api/',
  );

  /// admin-file 文件服务（无 `/api` 前缀）。
  static const String fileBase = String.fromEnvironment(
    'FILE_BASE_URL',
    defaultValue: 'https://hanphone.top',
  );

  static const Duration connectTimeout = Duration(seconds: 12);
  static const Duration receiveTimeout = Duration(seconds: 20);

  /// 首页列表每页条数。
  static const int pageSize = 10;
}
