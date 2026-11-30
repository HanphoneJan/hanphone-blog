import 'package:dio/dio.dart';

import '../../core/net/api_exception.dart';
import '../../core/net/api_result.dart';
import '../../core/utils/json.dart';
import '../../core/utils/log.dart';
import '../model/auth_session.dart';

/// 认证相关接口。刷新 / 登出走不带拦截器的 raw Dio，避免 401 递归。
class AuthApi {
  const AuthApi(this._dio);

  final Dio _dio;

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final response = await _dio.post<dynamic>(
      'login',
      data: <String, String>{'username': username, 'password': password},
    );
    return unwrapResult<AuthSession>(
      response,
      (data) => AuthSession.fromJson(asMap(data)),
      fallbackMessage: '登录失败，请检查用户名和密码',
    );
  }

  Future<AuthSession> refresh(String refreshToken) async {
    final response = await _dio.post<dynamic>(
      'auth/refresh',
      data: <String, String>{'refreshToken': refreshToken},
    );
    final session = unwrapResult<AuthSession>(
      response,
      (data) => AuthSession.fromJson(asMap(data)),
      fallbackMessage: '登录已过期，请重新登录',
    );
    if (session.token.isEmpty) {
      throw const ApiException('登录已过期，请重新登录');
    }
    return session;
  }

  Future<void> logout(String refreshToken) async {
    try {
      await _dio.post<dynamic>(
        'auth/logout',
        data: <String, String>{'refreshToken': refreshToken},
      );
    } on DioException catch (error) {
      // 网络失败也要完成本地登出。
      AppLog.w('remote logout failed: ${error.message}');
    }
  }
}
