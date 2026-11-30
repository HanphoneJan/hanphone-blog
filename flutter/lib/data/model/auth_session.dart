import '../../core/utils/json.dart';
import 'user.dart';

/// 登录态。`refreshToken` / `expire` 等字段在刷新响应里可能缺失，用 [mergeTokens] 合并。
class AuthSession {
  const AuthSession({
    required this.token,
    this.refreshToken,
    this.expireAt,
    this.refreshExpireAt,
    this.sid,
    this.user,
  });

  final String token;
  final String? refreshToken;
  final DateTime? expireAt;
  final DateTime? refreshExpireAt;

  /// 服务端会话 id（用于“登录设备”）。
  final String? sid;
  final User? user;

  bool get isAdmin => user?.isAdmin ?? false;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    return AuthSession(
      token: asString(json['token']) ?? '',
      refreshToken: asString(json['refreshToken']),
      expireAt: parseApiDate(json['expire']),
      refreshExpireAt: parseApiDate(json['refreshExpire']),
      sid: asString(json['sid']),
      user: rawUser is Map ? User.fromJson(asMap(rawUser)) : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'refreshToken': refreshToken,
        'expire': expireAt?.millisecondsSinceEpoch,
        'refreshExpire': refreshExpireAt?.millisecondsSinceEpoch,
        'sid': sid,
        'user': user?.toJson(),
      };

  /// 刷新接口只返回新令牌，不带用户信息。
  AuthSession mergeTokens(AuthSession next) {
    return AuthSession(
      token: next.token,
      refreshToken: next.refreshToken ?? refreshToken,
      expireAt: next.expireAt ?? expireAt,
      refreshExpireAt: next.refreshExpireAt ?? refreshExpireAt,
      sid: next.sid ?? sid,
      user: next.user ?? user,
    );
  }
}
