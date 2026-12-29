import 'package:dio/dio.dart';

import '../config.dart';
import 'auth_interceptor.dart';
import 'common_interceptors.dart';

/// 五个后端入口的 Dio 集合。
///
/// - `blog`：`/api/`，`Token` 头，401 自动续期；
/// - `chat`：`/chat-api/`，`Bearer` 头，401 不续期（与原生一致）；
/// - `next`：`/next-api/`，站点 BFF（音乐）；
/// - `file`：`AppConfig.fileBase` 公共文件服务（无 `/api` 前缀）；
/// - `adminFile`：`AppConfig.fileBase` 后台文件服务（Token、180s、401/403 续期）。
class ApiClient {
  ApiClient({
    required TokenGetter getToken,
    required TokenRefresher refresh,
    Future<void> Function()? onAuthFailed,
  }) {
    blog = _build(
      baseUrl: AppConfig.apiBase,
      getToken: getToken,
      refresh: refresh,
      bearer: false,
      refreshOn401: true,
    );
    chat = _build(
      baseUrl: AppConfig.chatBase,
      getToken: getToken,
      refresh: refresh,
      bearer: true,
      refreshOn401: false,
    );
    next = _build(
      baseUrl: AppConfig.nextBase,
      getToken: getToken,
      refresh: refresh,
      bearer: false,
      refreshOn401: false,
    );
    file = _build(
      baseUrl: AppConfig.fileBase,
      getToken: getToken,
      refresh: refresh,
      bearer: false,
      refreshOn401: false,
    );
    adminFile = _build(
      baseUrl: AppConfig.fileBase,
      getToken: getToken,
      refresh: refresh,
      bearer: false,
      refreshOn401: true,
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 180),
      receiveTimeout: const Duration(seconds: 180),
      // admin-file 对过期/无效 Token 返回 403，不是 401。
      refreshStatusCodes: const <int>{401, 403},
      onAuthFailed: onAuthFailed,
    );
  }

  late final Dio blog;
  late final Dio chat;
  late final Dio next;
  late final Dio file;

  /// admin-file 上传/目录服务：独立 180s 超时，403 也触发续期。
  late final Dio adminFile;

  static Dio _build({
    required String baseUrl,
    required TokenGetter getToken,
    required TokenRefresher refresh,
    required bool bearer,
    required bool refreshOn401,
    Duration? connectTimeout,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    Set<int> refreshStatusCodes = const <int>{401},
    Future<void> Function()? onAuthFailed,
  }) {
    // Dio 直接拼接 baseUrl + path，缺少结尾斜杠会得到
    // `https://file.example.comfiles` 这类错误地址（admin-file 上传/目录会连不上）。
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final dio = Dio(
      BaseOptions(
        baseUrl: normalizedBase,
        connectTimeout: connectTimeout ?? AppConfig.connectTimeout,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout ?? AppConfig.receiveTimeout,
        headers: <String, Object>{
          'Accept': 'application/json',
          // 版本/平台标识：服务端将来做版本闸门时用（1.2.0 之前的历史版本没有）
          'X-App-Version': AppConfig.version,
          'X-App-Platform': 'flutter',
        },
      ),
    );
    final interceptor = AuthInterceptor(
      getToken: getToken,
      refresh: refresh,
      bearer: bearer,
      refreshOn401: refreshOn401,
      refreshStatusCodes: refreshStatusCodes,
      onAuthFailed: onAuthFailed,
    )..dio = dio;
    addCommonInterceptors(dio);
    dio.interceptors.add(interceptor);
    return dio;
  }
}
