import '../../core/utils/json.dart';

/// 登录设备（GET /auth/sessions）。

import '../../core/i18n/l10n.dart';

class LoginSession {
  const LoginSession({
    required this.sid,
    this.deviceName,
    this.userAgent,
    this.ip,
    this.createdAt,
    this.lastUsedAt,
    this.expiresAt,
    this.revoked = false,
    this.revokedReason,
    this.active = false,
    this.current = false,
  });

  final String sid;
  final String? deviceName;
  final String? userAgent;
  final String? ip;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final DateTime? expiresAt;
  final bool revoked;
  final String? revokedReason;
  final bool active;
  final bool current;

  String get title {
    final name = deviceName;
    if (name != null && name.isNotEmpty) return name;
    return ip != null && ip!.isNotEmpty ? ip! : L10n.tr('未知设备');
  }

  factory LoginSession.fromJson(Map<String, dynamic> json) {
    return LoginSession(
      sid: asString(json['sid']) ?? '',
      deviceName: asString(json['deviceName']),
      userAgent: asString(json['userAgent']),
      ip: asString(json['ip']),
      createdAt: parseApiDate(json['createdAt']),
      lastUsedAt: parseApiDate(json['lastUsedAt']),
      expiresAt: parseApiDate(json['expiresAt']),
      revoked: asBool(json['revoked']),
      revokedReason: asString(json['revokedReason']),
      active: asBool(json['active']),
      current: asBool(json['current']),
    );
  }
}
