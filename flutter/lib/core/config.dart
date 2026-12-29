import 'generated/app_domains.dart';

/// 运行期配置。默认值来自 config/domains.json 生成的 AppDomains，
/// 仍可用 `--dart-define` 覆盖以便本机联调。
abstract final class AppConfig {
  static const String appName = '云林有风';
  /// 展示与更新比较用的版本号。
  ///
  /// **必须与 pubspec.yaml 的 version 前两段保持一致**：这里是构建期常量，
  /// 不会自动跟着 pubspec 走；不同步的后果是「刚更新完仍然提示有新版本」
  /// （1.1.5 的包还自称 1.1.4 就是这样）。`test/core/version_test.dart` 会拦住。
  static const String version = '1.4.2';

  /// 站点根地址（照片墙等站内页面、OAuth 中转页）。
  static const String siteBase = String.fromEnvironment(
    'SITE_BASE_URL',
    defaultValue: AppDomains.site,
  );

  /// 博客 REST（独立 API 域，无 `/api` 前缀）。
  static const String apiBase = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '${AppDomains.api}/',
  );

  /// 技术文档站（VuePress 独立站点，带 PWA 离线包）。
  static const String docsSite = String.fromEnvironment(
    'DOCS_SITE_URL',
    defaultValue: AppDomains.docs,
  );

  /// 聊天服务（socket.io 与 REST 同源不同前缀）。
  static const String chatBase = String.fromEnvironment(
    'CHAT_API_BASE_URL',
    defaultValue: '${AppDomains.chatApi}/',
  );

  /// 站点 BFF（音乐等）。
  static const String nextBase = String.fromEnvironment(
    'NEXT_API_BASE_URL',
    defaultValue: '${AppDomains.nextApi}/',
  );

  /// admin-file 文件服务（无 `/api` 前缀，唯一配置入口）。
  static const String fileBase = String.fromEnvironment(
    'FILE_BASE_URL',
    defaultValue: AppDomains.file,
  );

  /// 更新策略 JSON。
  static const String updatePolicyUrl = AppDomains.updatePolicy;

  static const Duration connectTimeout = Duration(seconds: 12);
  static const Duration receiveTimeout = Duration(seconds: 20);

  /// 首页列表每页条数。
  static const int pageSize = 10;
}
