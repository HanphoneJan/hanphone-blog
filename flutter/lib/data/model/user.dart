import '../../core/utils/json.dart';

class User {
  const User({
    required this.id,
    this.nickname,
    this.username,
    this.avatar,
    this.type,
    this.email,
  });

  final int id;
  final String? nickname;
  final String? username;
  final String? avatar;

  /// `"1"` 管理员，`"0"` 普通用户。
  final String? type;
  final String? email;

  bool get isAdmin => type == '1';

  String get displayName {
    final name = nickname;
    if (name != null && name.isNotEmpty) return name;
    return username ?? '云林有风';
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: asInt(json['id']),
      nickname: asString(json['nickname']),
      username: asString(json['username']),
      avatar: asString(json['avatar']),
      type: asString(json['type']),
      email: asString(json['email']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'nickname': nickname,
        'username': username,
        'avatar': avatar,
        'type': type,
        'email': email,
      };
}
