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

  Future<AuthSession> register({
    required String username,
    required String nickname,
    required String email,
    required String password,
    required String captcha,
    String avatar = '',
  }) async {
    final response = await _dio.post<dynamic>(
      'register',
      data: <String, String>{
        'username': username,
        'nickname': nickname,
        'email': email,
        'password': password,
        'captcha': captcha,
        'avatar': avatar,
      },
    );
    return unwrapResult<AuthSession>(
      response,
      (data) => AuthSession.fromJson(asMap(data)),
      fallbackMessage: '注册失败，请稍后重试',
    );
  }

  /// `scene=register` 为注册验证码；不传为通用（改邮箱 / 重置密码）。
  Future<void> sendCaptcha({required String email, String? scene}) async {
    final response = await _dio.post<dynamic>(
      'user/sendCaptcha',
      data: <String, String>{
        'email': email,
        'scene': ?scene,
      },
    );
    // 该接口失败时也是 flag=true，必须看 code。
    requireCodeOk(response, fallbackMessage: '发送验证码失败');
  }

  Future<void> resetPassword({
    required String email,
    required String captcha,
    required String newPassword,
  }) async {
    final response = await _dio.post<dynamic>(
      'user/resetPassword',
      data: <String, String>{
        'email': email,
        'captcha': captcha,
        'newPassword': newPassword,
      },
    );
    requireCodeOk(response, fallbackMessage: '重置密码失败');
  }

  Future<AuthSession> exchangeOAuthCode(String code) async {
    final response = await _dio.post<dynamic>(
      'oauth/app/exchange',
      data: <String, String>{'code': code},
    );
    return unwrapResult<AuthSession>(
      response,
      (data) => AuthSession.fromJson(asMap(data)),
      fallbackMessage: '第三方登录失败，请重试',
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
