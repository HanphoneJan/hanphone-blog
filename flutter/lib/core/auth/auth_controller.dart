import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../net/api_exception.dart';
import '../utils/json.dart';
import '../utils/log.dart';
import '../../data/api/auth_api.dart';
import '../../data/model/auth_session.dart';
import '../../data/model/user.dart';
import 'jwt.dart';
import 'md5.dart';
import 'secure_store.dart';

final Provider<SecureStore> secureStoreProvider = Provider<SecureStore>(
  (ref) => SecureStore(),
);

final Provider<Dio> rawDioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBase,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
    ),
  );
});

final Provider<AuthApi> authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(rawDioProvider)),
);

final NotifierProvider<AuthController, AuthSession?> authControllerProvider =
    NotifierProvider<AuthController, AuthSession?>(AuthController.new);

/// 登录态唯一来源。access 只放内存，refresh 存 [SecureStore]。
class AuthController extends Notifier<AuthSession?> {
  Future<bool>? _refreshing;

  @override
  AuthSession? build() {
    Future<void>.microtask(_restore);
    return null;
  }

  SecureStore get _secure => ref.read(secureStoreProvider);
  AuthApi get _api => ref.read(authApiProvider);

  bool get isLoggedIn => state != null;

  Future<void> _restore() async {
    final raw = await _secure.read(SecureStore.authKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final session = AuthSession.fromJson(asMap(jsonDecode(raw)));
      if (session.token.isEmpty) return;
      if (isTokenExpired(session.token, leeway: const Duration(seconds: 120))) {
        state = session;
        final ok = await refresh(staleToken: session.token);
        if (!ok) {
          await clearLocal();
        }
        return;
      }
      state = session;
    } catch (error, stackTrace) {
      AppLog.w('restore session failed', error, stackTrace);
    }
  }

  Future<void> signIn(AuthSession session) async {
    await _persist(session);
    state = session;
  }

  /// 用户名 + 密码登录：明文走 TLS（服务端 Argon2id），md5 只作为「这是明文」的标记。
  Future<void> signInWithPassword({
    required String username,
    required String password,
  }) async {
    final session = await _api.login(
      username: username,
      password: password,
      passwordMd5: md5Hex(password),
    );
    await signIn(session);
  }

  /// 注册（成功后自动登录）。
  Future<void> register({
    required String username,
    required String nickname,
    required String email,
    required String password,
    required String captcha,
  }) async {
    final session = await _api.register(
      username: username,
      nickname: nickname,
      email: email,
      password: password,
      passwordMd5: md5Hex(password),
      captcha: captcha,
    );
    await signIn(session);
  }

  /// 第三方登录：用一次性 code 换正式会话。
  Future<void> signInWithOAuthCode(String code) async {
    final session = await _api.exchangeOAuthCode(code);
    await signIn(session);
  }

  /// 更新资料后同步登录态里的展示字段（昵称 / 头像）。
  Future<void> updateUser(User user) async {
    final current = state;
    if (current == null) return;
    final next = AuthSession(
      token: current.token,
      refreshToken: current.refreshToken,
      expireAt: current.expireAt,
      refreshExpireAt: current.refreshExpireAt,
      sid: current.sid,
      user: user,
    );
    await _persist(next);
    state = next;
  }

  /// 单飞刷新；[staleToken] 是触发刷新的旧令牌，若已被别人换掉则直接复用。
  Future<bool> refresh({String? staleToken}) async {
    final current = state;
    if (current == null) return false;
    if (staleToken != null && staleToken != current.token) return true;

    final pending = _refreshing;
    if (pending != null) return pending;

    final future = _doRefresh(current);
    _refreshing = future;
    try {
      return await future;
    } finally {
      if (identical(_refreshing, future)) {
        _refreshing = null;
      }
    }
  }

  Future<bool> _doRefresh(AuthSession current) async {
    final refreshToken = current.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final next = await _api.refresh(refreshToken);
      final merged = current.mergeTokens(next);
      await _persist(merged);
      state = merged;
      return true;
    } catch (error, stackTrace) {
      AppLog.w('refresh session failed', error, stackTrace);
      return false;
    }
  }

  Future<void> signOut({bool revokeRemote = true}) async {
    final current = state;
    state = null;
    await _secure.delete(SecureStore.authKey);
    final refreshToken = current?.refreshToken;
    if (revokeRemote && refreshToken != null && refreshToken.isNotEmpty) {
      await _api.logout(refreshToken);
    }
  }

  /// 只清本地，不发请求（用于刷新失败的兜底）。
  Future<void> clearLocal() async {
    state = null;
    await _secure.delete(SecureStore.authKey);
  }

  Future<void> _persist(AuthSession session) async {
    if (session.token.isEmpty) {
      throw const ApiException('登录响应缺少令牌');
    }
    await _secure.write(SecureStore.authKey, jsonEncode(session.toJson()));
  }
}
