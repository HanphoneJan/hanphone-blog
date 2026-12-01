import 'package:dio/dio.dart';

import '../utils/log.dart';

typedef TokenGetter = String? Function();
typedef TokenRefresher = Future<bool> Function(String? staleToken);

/// 注入访问令牌，并在 401 时静默续期 + 重放一次。
///
/// 规则来自 android/HANDOVER.md：
/// - 博客 REST 用 `Token` 头，聊天 REST 用 `Authorization: Bearer`；
/// - 刷新必须单飞（由 [TokenRefresher] 保证），否则并发 401 会互相作废；
/// - `/login`、`/register`、`/auth/*`、`/oauth/*` 的 401 不触发刷新。
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.getToken,
    required this.refresh,
    required this.bearer,
    required this.refreshOn401,
    this.refreshStatusCodes = const <int>{401},
    this.onAuthFailed,
  });

  final TokenGetter getToken;
  final TokenRefresher refresh;
  final bool bearer;
  final bool refreshOn401;

  /// 需要触发续期的 HTTP 状态码。admin-file 对过期 Token 返回 403。
  final Set<int> refreshStatusCodes;

  /// 续期失败（refresh token 失效 / 会话被吊销）时通知上层清登录态。
  final Future<void> Function()? onAuthFailed;

  late final Dio dio;

  static const Set<String> _skipRefreshPaths = <String>{
    'login',
    'register',
    'user/sendCaptcha',
    'user/resetPassword',
    'auth/refresh',
    'auth/logout',
    'oauth/',
  };

  bool _shouldSkipRefresh(String path) {
    return _skipRefreshPaths.any(path.contains);
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = getToken();
    if (token != null && token.isNotEmpty) {
      if (bearer) {
        options.headers['Authorization'] = 'Bearer $token';
      } else {
        options.headers['Token'] = token;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final options = err.requestOptions;
    final retried = options.extra['auth_retried'] == true;

    if (status != null &&
        refreshStatusCodes.contains(status) &&
        refreshOn401 &&
        !retried &&
        !_shouldSkipRefresh(options.path)) {
      final ok = await refresh(getToken());
      if (ok) {
        try {
          options.extra['auth_retried'] = true;
          final response = await dio.fetch<dynamic>(options);
          return handler.resolve(response);
        } catch (error) {
          AppLog.w('auth retry failed: $error');
        }
      } else {
        await onAuthFailed?.call();
      }
    }
    handler.next(err);
  }
}
