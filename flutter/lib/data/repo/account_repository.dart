import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/md5.dart';
import '../api/auth_api.dart';
import '../api/blog_api.dart';
import '../model/bookmark.dart';
import '../model/bookmark_status.dart';
import '../model/login_session.dart';
import '../model/notification.dart';
import '../model/user.dart';
import 'blog_repository.dart';

final Provider<AccountRepository> accountRepositoryProvider =
    Provider<AccountRepository>(
  (ref) => AccountRepository(
    authApi: ref.watch(authApiProvider),
    blogApi: ref.watch(blogApiProvider),
  ),
);

/// 账号 / 通知 / 收藏 / 设备统一入口。
class AccountRepository {
  const AccountRepository({required this.authApi, required this.blogApi});

  final AuthApi authApi;
  final BlogApi blogApi;

  // ===== 验证码 / 重置密码 =====
  Future<void> sendCaptcha(String email, {String? scene}) =>
      authApi.sendCaptcha(email: email, scene: scene);

  Future<void> resetPassword({
    required String email,
    required String captcha,
    required String newPassword,
  }) {
    return authApi.resetPassword(
      email: email,
      captcha: captcha,
      newPassword: newPassword,
      passwordMd5: md5Hex(newPassword),
    );
  }

  // ===== 资料 =====
  Future<User> currentUser(int userId) => blogApi.currentUser(userId);

  Future<User> updateProfile({
    required int userId,
    required String nickname,
    required String avatar,
    String? email,
    String? password,
    String? captcha,
  }) {
    final user = <String, String>{
      'nickname': nickname,
      'avatar': avatar,
    };
    if (email != null && email.isNotEmpty) user['email'] = email;
    if (password != null && password.isNotEmpty) {
      user['password'] = password;
      user['passwordMd5'] = md5Hex(password);
    }
    return blogApi.updateCurrentUser(
      userId: userId,
      user: user,
      captcha: captcha,
    );
  }

  // ===== 登录设备 =====
  Future<List<LoginSession>> sessions() => blogApi.sessions();

  Future<void> revokeSession(String sid) => blogApi.revokeSession(sid);

  // ===== 通知 =====
  Future<NotificationPage> notifications({int page = 1, int size = 20}) =>
      blogApi.notifications(page: page, size: size);

  Future<int> unreadCount() => blogApi.notificationUnreadCount();

  Future<void> markNotificationRead(int id) => blogApi.markNotificationRead(id);

  Future<void> markAllNotificationsRead() => blogApi.markAllNotificationsRead();

  // ===== 收藏 =====
  Future<List<BookmarkItem>> bookmarks({String? type}) =>
      blogApi.bookmarks(type: type);

  Future<BookmarkStatus> addBookmark(String type, String key) =>
      blogApi.addBookmark(type, key);

  Future<BookmarkStatus> removeBookmark(String type, String key) =>
      blogApi.removeBookmark(type, key);
}
