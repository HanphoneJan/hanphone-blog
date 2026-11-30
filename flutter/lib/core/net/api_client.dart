import 'package:dio/dio.dart';

import '../config.dart';
import 'auth_interceptor.dart';
import 'common_interceptors.dart';

/// 四个后端入口的 Dio 集合。
///
/// - `blog`：`/api/`，`Token` 头，401 自动续期；
/// - `chat`：`/chat-api/`，`Bearer` 头，401 不续期（与原生一致）；
/// - `next`：`/next-api/`，站点 BFF（音乐）；
/// - `file`：`hanphone.top` 文件服务（无 `/api` 前缀）。
class ApiClient {
  ApiClient({required TokenGetter getToken, required TokenRefresher refresh}) {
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
  }

  late final Dio blog;
  late final Dio chat;
  late final Dio next;
  late final Dio file;

  static Dio _build({
    required String baseUrl,
    required TokenGetter getToken,
    required TokenRefresher refresh,
    required bool bearer,
    required bool refreshOn401,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        headers: const <String, Object>{'Accept': 'application/json'},
      ),
    );
    final interceptor = AuthInterceptor(
      getToken: getToken,
      refresh: refresh,
      bearer: bearer,
      refreshOn401: refreshOn401,
    )..dio = dio;
    addCommonInterceptors(dio);
    dio.interceptors.add(interceptor);
    return dio;
  }
}
