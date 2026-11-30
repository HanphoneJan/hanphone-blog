import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../core/auth/auth_controller.dart';
import '../../core/auth/jwt.dart';
import '../../core/cache/disk_cache.dart';
import '../../core/config.dart';
import '../../core/utils/json.dart';
import '../../core/utils/log.dart';
import '../../data/api/chat_api.dart';
import '../../data/model/chat.dart';
import '../../data/repo/blog_repository.dart';

final Provider<ChatSocketService> chatSocketProvider =
    Provider<ChatSocketService>((ref) {
  final service = ChatSocketService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// socket.io 常连（聊天室 + 私信 + 已读回执 + 未读）。
///
/// 协议见 docs/chat/android-protocol.md：连接后 emit `authenticate`（裸 token），
/// 每 25s emit `heartbeat`，重连后重新认证并拉历史。
class ChatSocketService {
  ChatSocketService(this._ref);

  final Ref _ref;

  final ValueNotifier<ChatConnectionState> state =
      ValueNotifier<ChatConnectionState>(ChatConnectionState.disconnected);
  final ValueNotifier<List<PublicChatMessage>> publicMessages =
      ValueNotifier<List<PublicChatMessage>>(const <PublicChatMessage>[]);
  final ValueNotifier<List<PrivateChatMessage>> privateMessages =
      ValueNotifier<List<PrivateChatMessage>>(const <PrivateChatMessage>[]);
  final ValueNotifier<List<ChatUser>> users =
      ValueNotifier<List<ChatUser>>(const <ChatUser>[]);
  final ValueNotifier<Map<int, int>> unreadByUser =
      ValueNotifier<Map<int, int>>(const <int, int>{});
  final ValueNotifier<int> unreadTotal = ValueNotifier<int>(0);
  final ValueNotifier<int> onlineCount = ValueNotifier<int>(0);
  final ValueNotifier<String?> notice = ValueNotifier<String?>(null);
  final ValueNotifier<ChatUser?> adminProfile = ValueNotifier<ChatUser?>(null);
  final ValueNotifier<int> currentPeer = ValueNotifier<int>(0);

  io.Socket? _socket;
  Timer? _heartbeat;
  Timer? _publicPersistTimer;
  Timer? _privatePersistTimer;
  bool _manuallyClosed = false;
  bool _seeded = false;
  int? _myUserId;
  bool _isAdmin = false;

  bool get isAdmin => _isAdmin;

  ChatApi get _api => _ref.read(chatApiProvider);
  DiskCache get _cache => _ref.read(diskCacheProvider);

  void connect(String token) {
    final session = _ref.read(authControllerProvider);
    _myUserId = session?.user?.id;
    _isAdmin = session?.user?.isAdmin ?? false;

    final existing = _socket;
    if (existing != null) {
      _manuallyClosed = false;
      if (!existing.connected) {
        state.value = ChatConnectionState.connecting;
        existing.connect();
      } else {
        unawaited(_authenticate());
      }
      return;
    }

    _manuallyClosed = false;
    state.value = ChatConnectionState.connecting;
    notice.value = null;
    unawaited(_seedCaches());

    final options = io.OptionBuilder()
        .setPath('/chat-api/socket.io')
        .enableReconnection()
        .setReconnectionDelay(1000)
        .setReconnectionDelayMax(5000)
        .setTimeout(20000)
        .build();
    final socket = io.io(AppConfig.siteBase, options);
    _socket = socket;

    socket.onConnect((_) {
      state.value = ChatConnectionState.connected;
      unawaited(_authenticate(token));
    });
    socket.onDisconnect((_) {
      _heartbeat?.cancel();
      _persistPublic(force: true);
      _persistPrivate(force: true);
      state.value = _manuallyClosed
          ? ChatConnectionState.disconnected
          : ChatConnectionState.connecting;
    });
    socket.onConnectError((_) {
      state.value = ChatConnectionState.error;
    });

    socket.on('notification', (data) {
      final text = data?.toString() ?? '';
      // 「认证成功」是每次连接的例行提示，不打扰用户。
      if (!text.startsWith('认证成功')) notice.value = text;
    });
    socket.on('publicHistory', (data) {
      final items = asList(data, PublicChatMessage.fromJson);
      publicMessages.value = items;
      _persistPublic(force: true);
    });
    socket.on('publicMessageBroadcast', (data) {
      final message = PublicChatMessage.fromJson(asMap(data));
      if (message.id > 0 &&
          publicMessages.value.any((item) => item.id == message.id)) {
        return;
      }
      // 终态由广播补全，清掉 AI 临时气泡。
      final withoutTemp = publicMessages.value
          .where((item) => item.tempId == null)
          .toList(growable: true);
      withoutTemp.add(message);
      publicMessages.value = withoutTemp;
      _persistPublic();
    });
    socket.on('publicAiStreamStart', (data) {
      final json = asMap(data);
      final tempId = asString(json['tempId']) ?? '';
      if (tempId.isEmpty) return;
      publicMessages.value = <PublicChatMessage>[
        ...publicMessages.value,
        PublicChatMessage(
          nickname: asString(json['nickname']) ?? 'AI',
          avatar: asString(json['avatar']),
          fromAi: true,
          timestamp: DateTime.now().toIso8601String(),
          tempId: tempId,
        ),
      ];
    });
    socket.on('publicAiStreamChunk', (data) {
      final json = asMap(data);
      final tempId = asString(json['tempId']) ?? '';
      final chunk = asString(json['content']) ?? '';
      if (tempId.isEmpty || chunk.isEmpty) return;
      publicMessages.value = publicMessages.value
          .map(
            (item) => item.tempId == tempId
                ? item.copyWith(content: item.content + chunk)
                : item,
          )
          .toList(growable: false);
    });
    socket.on('publicAiStreamEnd', (data) {
      final json = asMap(data);
      final tempId = asString(json['tempId']) ?? '';
      final content = asString(json['content']);
      if (tempId.isEmpty) return;
      publicMessages.value = publicMessages.value
          .map(
            (item) => item.tempId == tempId
                ? item.copyWith(content: content ?? item.content)
                : item,
          )
          .toList(growable: false);
    });
    socket.on('publicAiStreamError', (data) {
      final json = asMap(data);
      final tempId = asString(json['tempId']) ?? '';
      if (tempId.isEmpty) return;
      publicMessages.value = publicMessages.value
          .map(
            (item) => item.tempId == tempId
                ? item.copyWith(
                    content: '（AI 回复生成失败）',
                    clearTempId: true,
                  )
                : item,
          )
          .toList(growable: false);
    });
    socket.on('publicOnlineCount', (data) {
      final map = asMap(data);
      onlineCount.value = map['count'] is num
          ? (map['count'] as num).toInt()
          : asInt(data);
    });
    socket.on('messageDeleted', (data) {
      final id = asInt(asMap(data)['messageId']);
      publicMessages.value = publicMessages.value
          .where((item) => item.id != id)
          .toList(growable: false);
      _persistPublic(force: true);
    });
    socket.on('message', _handlePrivateMessage);
    socket.on('conversationRead', _handleConversationRead);
    socket.on('userListUpdated', _handleUserListUpdated);

    socket.connect();
    if (_isAdmin) {
      unawaited(_loadAdminData());
    } else {
      unawaited(_loadRegularUnread());
    }
  }

  void disconnect({bool clear = true}) {
    _manuallyClosed = true;
    _heartbeat?.cancel();
    _heartbeat = null;
    _socket?.dispose();
    _socket = null;
    state.value = ChatConnectionState.disconnected;
    if (clear) {
      privateMessages.value = const <PrivateChatMessage>[];
      unreadByUser.value = const <int, int>{};
      unreadTotal.value = 0;
      users.value = const <ChatUser>[];
      adminProfile.value = null;
      currentPeer.value = 0;
    }
  }

  Future<void> _authenticate([String? fallbackToken]) async {
    var token = _ref.read(authControllerProvider)?.token ?? fallbackToken;
    if (token == null || token.isEmpty) return;
    if (isTokenExpired(token, leeway: const Duration(seconds: 60))) {
      await _ref.read(authControllerProvider.notifier).refresh(staleToken: token);
      token = _ref.read(authControllerProvider)?.token ?? token;
    }
    _socket?.emit('authenticate', token);
    _socket?.emit('requestPublicHistory', <String, Object?>{'limit': 100});
    _startHeartbeat();
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
      try {
        _socket?.emit('heartbeat');
      } catch (_) {
        // 断连时由 socket.io 自动重连。
      }
    });
  }

  // ===== 发送 =====
  void sendPublic(String content) {
    final text = content.trim();
    if (text.isEmpty) return;
    _socket?.emit('publicMessage', text);
  }

  void sendPrivate(String content) {
    final text = content.trim();
    if (text.isEmpty) return;
    final peer = currentPeer.value;
    if (peer <= 0) return;
    if (peer == 1000) {
      _socket?.emit('userMessage', text);
    } else {
      _socket?.emit('adminMessage', <Object>[peer, text]);
    }
  }

  // ===== 会话 =====
  Future<void> openConversation(int peer) async {
    currentPeer.value = peer;
    privateMessages.value = const <PrivateChatMessage>[];
    final key = _privateKey(peer);
    final raw = await _cache.read(key);
    if (raw is List) {
      privateMessages.value = raw
          .whereType<Map<Object?, Object?>>()
          .map((item) => PrivateChatMessage.fromJson(asMap(item)))
          .toList(growable: false);
    }
    try {
      final history = peer == 1000
          ? await _api.messagesWithAdmin()
          : await _api.messagesWithUser(peer);
      privateMessages.value = history;
      await _cache.write(
        key,
        history.map((message) => message.toJson()).toList(growable: false),
      );
      if (peer == 1000 && adminProfile.value == null) {
        adminProfile.value = await _api.adminProfile();
      }
    } catch (error, stackTrace) {
      AppLog.w('load private history failed', error, stackTrace);
      notice.value = '聊天记录加载失败';
    }
    _emitMarkRead(peer);
  }

  void closeConversation() {
    currentPeer.value = 0;
  }

  void markRead(int peer) => _emitMarkRead(peer);

  void _emitMarkRead(int peer) {
    if (peer <= 0) return;
    if (_socket?.connected == true) {
      try {
        _socket?.emit('markConversationRead', peer);
      } catch (_) {
        // 忽略：重连后由 REST isRead 兜底。
      }
    }
    _setUnread(peer, 0);
  }

  // ===== 事件处理 =====
  void _handlePrivateMessage(dynamic data) {
    final message = PrivateChatMessage.fromJson(asMap(data));
    final myId = _myUserId;
    final mine = message.isMine(myId);
    final peer = currentPeer.value;
    final belongs = peer > 0 &&
        (message.senderId == peer || message.receiverId == peer);

    if (belongs &&
        message.id > 0 &&
        privateMessages.value.every((item) => item.id != message.id)) {
      privateMessages.value = <PrivateChatMessage>[
        ...privateMessages.value,
        message,
      ];
      _persistPrivate();
    }

    if (mine) return;
    if (belongs) {
      _emitMarkRead(peer);
    } else {
      final sender = message.senderId;
      if (sender > 0) {
        _setUnread(sender, (unreadByUser.value[sender] ?? 0) + 1);
      }
    }
  }

  void _handleConversationRead(dynamic data) {
    final json = asMap(data);
    final peer = asInt(json['peerUserId']);
    final readUpTo = asInt(json['readUpToMessageId']);
    if (peer <= 0 || readUpTo <= 0) return;
    var changed = false;
    final updated = privateMessages.value.map((message) {
      if (!message.isRead &&
          message.senderId == _myUserId &&
          message.receiverId == peer &&
          message.id > 0 &&
          message.id <= readUpTo) {
        changed = true;
        return message.copyWith(isRead: true);
      }
      return message;
    }).toList(growable: false);
    if (changed) {
      privateMessages.value = updated;
      _persistPrivate(force: true);
    }
  }

  void _handleUserListUpdated(dynamic data) {
    final online = asList(data, ChatUser.fromJson);
    if (online.isEmpty) return;
    final onlineIds = online.map((user) => user.id).toSet();
    final merged = <int, ChatUser>{
      for (final user in users.value) user.id: user,
    };
    for (final user in online) {
      merged[user.id] = (merged[user.id] ?? user).copyWith(isOnline: true);
    }
    for (final user in users.value) {
      if (!onlineIds.contains(user.id)) {
        merged[user.id] = user.copyWith(isOnline: false);
      }
    }
    final list = merged.values.toList(growable: false)
      ..sort((a, b) {
        if (a.isOnline != b.isOnline) return a.isOnline ? -1 : 1;
        return (b.lastSeenAt ?? 0).compareTo(a.lastSeenAt ?? 0);
      });
    users.value = list;
    _persistUsers();
  }

  // ===== REST 预取 =====
  Future<void> _loadAdminData() async {
    try {
      final (userList, unreadMap) = await (_api.users(), _api.unread()).wait;
      users.value = userList;
      _setUnreadMap(unreadMap);
      _persistUsers();
    } catch (error, stackTrace) {
      AppLog.w('load admin chat data failed', error, stackTrace);
    }
  }

  Future<void> _loadRegularUnread() async {
    try {
      final history = await _api.messagesWithAdmin();
      final myId = _myUserId;
      final unread = history
          .where((message) => !message.isMine(myId) && !message.isRead)
          .length;
      _setUnread(1000, unread);
      adminProfile.value ??= await _api.adminProfile();
    } catch (error, stackTrace) {
      AppLog.w('load regular chat unread failed', error, stackTrace);
    }
  }

  // ===== 未读 =====
  void _setUnread(int peer, int count) {
    final map = Map<int, int>.of(unreadByUser.value);
    if (count <= 0) {
      map.remove(peer);
    } else {
      map[peer] = count;
    }
    _setUnreadMap(map);
  }

  void _setUnreadMap(Map<int, int> map) {
    unreadByUser.value = Map<int, int>.unmodifiable(map);
    unreadTotal.value = map.values.fold<int>(0, (sum, count) => sum + count);
  }

  // ===== 缓存 =====
  Future<void> _seedCaches() async {
    if (_seeded) return;
    _seeded = true;
    try {
      final publicRaw = await _cache.read('chat.public.v1');
      if (publicRaw is List && publicMessages.value.isEmpty) {
        publicMessages.value = publicRaw
            .whereType<Map<Object?, Object?>>()
            .map((item) => PublicChatMessage.fromJson(asMap(item)))
            .toList(growable: false);
      }
      final usersRaw = await _cache.read('chat.users.v1');
      if (usersRaw is List && users.value.isEmpty) {
        users.value = usersRaw
            .whereType<Map<Object?, Object?>>()
            .map((item) => ChatUser.fromJson(asMap(item)))
            .toList(growable: false);
      }
    } catch (error, stackTrace) {
      AppLog.w('seed chat cache failed', error, stackTrace);
    }
  }

  String _privateKey(int peer) =>
      peer == 1000 ? 'chat.private.admin.v1' : 'chat.private.u$peer.v1';

  void _persistPublic({bool force = false}) {
    if (!force) {
      _publicPersistTimer ??= Timer(const Duration(seconds: 2), () {
        _publicPersistTimer = null;
        unawaited(_writePublic());
      });
      return;
    }
    _publicPersistTimer?.cancel();
    _publicPersistTimer = null;
    unawaited(_writePublic());
  }

  Future<void> _writePublic() async {
    await _cache.write(
      'chat.public.v1',
      publicMessages.value
          .where((message) => message.tempId == null)
          .map((message) => message.toJson())
          .toList(growable: false),
    );
  }

  void _persistPrivate({bool force = false}) {
    if (!force) {
      _privatePersistTimer ??= Timer(const Duration(seconds: 2), () {
        _privatePersistTimer = null;
        unawaited(_writePrivate());
      });
      return;
    }
    _privatePersistTimer?.cancel();
    _privatePersistTimer = null;
    unawaited(_writePrivate());
  }

  Future<void> _writePrivate() async {
    final peer = currentPeer.value;
    if (peer <= 0) return;
    await _cache.write(
      _privateKey(peer),
      privateMessages.value
          .map((message) => message.toJson())
          .toList(growable: false),
    );
  }

  void _persistUsers() {
    unawaited(
      _cache.write(
        'chat.users.v1',
        users.value.map((user) => user.toJson()).toList(growable: false),
      ),
    );
  }

  void reconnect() {
    final token = _ref.read(authControllerProvider)?.token;
    if (token != null && token.isNotEmpty) connect(token);
  }

  void dispose() {
    _heartbeat?.cancel();
    _publicPersistTimer?.cancel();
    _privatePersistTimer?.cancel();
    _socket?.dispose();
    _socket = null;
    state.dispose();
    publicMessages.dispose();
    privateMessages.dispose();
    users.dispose();
    unreadByUser.dispose();
    unreadTotal.dispose();
    onlineCount.dispose();
    notice.dispose();
    adminProfile.dispose();
    currentPeer.dispose();
  }
}
