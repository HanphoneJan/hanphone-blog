import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/i18n/l10n.dart';
import '../../../data/model/mcp_key.dart';
import '../../../data/model/person_info.dart';
import '../../../data/model/user.dart';
import '../../../data/repo/admin_repository.dart';
import '../../../data/repo/file_repository.dart';

enum PersonalTab {
  info('信息', null),
  skill('技能', 'skill'),
  hobby('爱好', 'hobby'),
  work('作品', 'work'),
  evaluation('评价', 'evaluation'),
  keys('密钥', '');

  const PersonalTab(this.label, this.category);

  final String label;
  final String? category;
}

final NotifierProvider<AdminPersonalController, AdminPersonalState>
adminPersonalProvider =
    NotifierProvider<AdminPersonalController, AdminPersonalState>(
      AdminPersonalController.new,
    );

class AdminPersonalState {
  const AdminPersonalState({
    this.tab = PersonalTab.info,
    this.user,
    this.nickname = '',
    this.email = '',
    this.avatar = '',
    this.items = const <PersonInfo>[],
    this.keys = const <McpKeySummary>[],
    this.revealed,
    this.loading = true,
    this.busy = false,
    this.uploading = false,
    this.uploadingPic = false,
    this.message,
    this.loggedOut = false,
  });

  final PersonalTab tab;
  final User? user;
  final String nickname;
  final String email;
  final String avatar;
  final List<PersonInfo> items;
  final List<McpKeySummary> keys;
  final McpKeyCreated? revealed;
  final bool loading;
  final bool busy;
  final bool uploading;
  final bool uploadingPic;
  final String? message;
  final bool loggedOut;

  List<PersonInfo> itemsFor(PersonalTab tab) {
    final category = tab.category;
    if (category == null || category.isEmpty) return const <PersonInfo>[];
    final list = items.where((item) => item.category == category).toList()
      ..sort((a, b) {
        final rank = (a.rank ?? 0).compareTo(b.rank ?? 0);
        if (rank != 0) return rank;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return list;
  }

  AdminPersonalState copyWith({
    PersonalTab? tab,
    User? user,
    String? nickname,
    String? email,
    String? avatar,
    List<PersonInfo>? items,
    List<McpKeySummary>? keys,
    McpKeyCreated? revealed,
    bool clearRevealed = false,
    bool? loading,
    bool? busy,
    bool? uploading,
    bool? uploadingPic,
    String? message,
    bool clearMessage = false,
    bool? loggedOut,
  }) {
    return AdminPersonalState(
      tab: tab ?? this.tab,
      user: user ?? this.user,
      nickname: nickname ?? this.nickname,
      email: email ?? this.email,
      avatar: avatar ?? this.avatar,
      items: items ?? this.items,
      keys: keys ?? this.keys,
      revealed: clearRevealed ? null : (revealed ?? this.revealed),
      loading: loading ?? this.loading,
      busy: busy ?? this.busy,
      uploading: uploading ?? this.uploading,
      uploadingPic: uploadingPic ?? this.uploadingPic,
      message: clearMessage ? null : (message ?? this.message),
      loggedOut: loggedOut ?? this.loggedOut,
    );
  }
}

class AdminPersonalController extends Notifier<AdminPersonalState> {
  @override
  AdminPersonalState build() {
    Future<void>.microtask(refresh);
    return const AdminPersonalState();
  }

  void chooseTab(PersonalTab tab) {
    state = state.copyWith(tab: tab);
  }

  void onNickname(String value) => state = state.copyWith(nickname: value);
  void onEmail(String value) => state = state.copyWith(email: value);
  void onAvatar(String value) => state = state.copyWith(avatar: value);

  void consumeMessage() => state = state.copyWith(clearMessage: true);
  void consumeRevealed() => state = state.copyWith(clearRevealed: true);
  void consumeLoggedOut() => state = state.copyWith(loggedOut: false);

  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearMessage: true);
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) {
      state = state.copyWith(loading: false, message: L10n.tr('登录状态无效，请重新登录'));
      return;
    }
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait<Object?>(<Future<Object?>>[
        repo
            .currentUser(userId)
            .then<User?>((value) => value)
            .catchError((Object _) => null),
        repo.personInfos().catchError((Object _) => const <PersonInfo>[]),
        repo.mcpKeys().catchError((Object _) => const <McpKeySummary>[]),
      ]);
      if (!ref.mounted) return;
      final user = results[0] as User?;
      state = state.copyWith(
        user: user,
        nickname: user?.nickname ?? state.nickname,
        email: user?.email ?? state.email,
        avatar: user?.avatar ?? state.avatar,
        items: results[1] as List<PersonInfo>,
        keys: results[2] as List<McpKeySummary>,
        loading: false,
      );
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(loading: false, message: error.toString());
      }
    }
  }

  Future<void> uploadAvatar(XFile file) async {
    if (state.uploading) return;
    state = state.copyWith(uploading: true, clearMessage: true);
    try {
      final url = await ref.read(fileRepositoryProvider).uploadAvatar(file);
      if (!ref.mounted) return;
      state = state.copyWith(avatar: url, message: L10n.tr('头像已上传，保存后生效'));
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(uploading: false);
    }
  }

  Future<String?> uploadPersonImage(XFile file) async {
    if (state.uploadingPic) return null;
    state = state.copyWith(uploadingPic: true, clearMessage: true);
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .uploadFile(file, namespace: 'blog/personal');
      if (!ref.mounted) return null;
      if (!result.ok) {
        state = state.copyWith(
          message: result.message.isEmpty ? L10n.tr('配图上传失败') : result.message,
        );
        return null;
      }
      return result.url;
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
      return null;
    } finally {
      if (ref.mounted) state = state.copyWith(uploadingPic: false);
    }
  }

  Future<bool> saveProfile() async {
    final user = state.user;
    if (user == null || state.busy) return false;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final updated = await ref.read(adminRepositoryProvider).saveUser(
        <String, Object?>{
          'id': user.id,
          'nickname': state.nickname.trim(),
          'email': state.email.trim(),
          'avatar': state.avatar.trim(),
        },
      );
      if (state.avatar.trim().isNotEmpty &&
          state.avatar.trim() != user.avatar) {
        await ref
            .read(adminRepositoryProvider)
            .setAvatar(user.id, state.avatar.trim());
      }
      await ref.read(authControllerProvider.notifier).updateUser(updated);
      if (!ref.mounted) return false;
      state = state.copyWith(user: updated, message: L10n.tr('已保存'));
      return true;
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(busy: false);
    }
  }

  /// 管理员重置自己的密码：成功后服务端吊销全部会话，本地必须退出。
  Future<void> changePassword(String password) async {
    final user = state.user;
    if (user == null || state.busy) return;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .resetUserPassword(user.id, password);
      await ref.read(authControllerProvider.notifier).clearLocal();
      if (!ref.mounted) return;
      state = state.copyWith(busy: false, loggedOut: true);
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(busy: false, message: error.toString());
      }
    }
  }

  Future<bool> saveItem(PersonInfo item) async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await ref.read(adminRepositoryProvider).savePersonInfo(item);
      await refresh();
      return true;
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(busy: false);
    }
  }

  Future<void> deleteItem(PersonInfo item) async {
    final id = item.id;
    if (id == null) return;
    try {
      await ref.read(adminRepositoryProvider).deletePersonInfo(id);
      if (!ref.mounted) return;
      state = state.copyWith(
        items: state.items
            .where((each) => each.id != id)
            .toList(growable: false),
        message: L10n.tr('已删除'),
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    }
  }

  Future<void> createKey(String name) async {
    if (state.busy) return;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final created = await ref
          .read(adminRepositoryProvider)
          .createMcpKey(name.trim());
      await _loadKeys();
      if (!ref.mounted) return;
      state = state.copyWith(revealed: created);
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(busy: false);
    }
  }

  Future<void> regenerateKey(McpKeySummary key) async {
    try {
      final created = await ref
          .read(adminRepositoryProvider)
          .regenerateMcpKey(key.id);
      await _loadKeys();
      if (ref.mounted) state = state.copyWith(revealed: created);
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    }
  }

  Future<void> toggleKey(McpKeySummary key) async {
    try {
      await ref.read(adminRepositoryProvider).toggleMcpKey(key.id, !key.active);
      if (!ref.mounted) return;
      state = state.copyWith(
        keys: state.keys
            .map(
              (item) =>
                  item.id == key.id ? item.copyWith(active: !key.active) : item,
            )
            .toList(growable: false),
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    }
  }

  Future<void> deleteKey(McpKeySummary key) async {
    try {
      await ref.read(adminRepositoryProvider).deleteMcpKey(key.id);
      if (!ref.mounted) return;
      state = state.copyWith(
        keys: state.keys
            .where((item) => item.id != key.id)
            .toList(growable: false),
        message: L10n.tr('已删除'),
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(message: error.toString());
    }
  }

  Future<void> _loadKeys() async {
    try {
      final keys = await ref.read(adminRepositoryProvider).mcpKeys();
      if (ref.mounted) state = state.copyWith(keys: keys);
    } catch (_) {
      // 保留旧列表。
    }
  }
}
