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

/// 1:1 通话信令事件（由 ChatSocketService 转发给 CallController）。
class ChatSignal {
  const ChatSignal(this.event, this.data);

  final String event;
  final Map<String, dynamic> data;
}

/// socket.io 常连（聊天室 + 私信 + 已读回执 + 未读）。
///
/// 协议见 docs/chat/android-protocol.md：连接后 emit `authenticate`（裸 token），
/// 每 25s emit `heartbeat`，重连后重新认证并拉历史。
class ChatSocketService {
  ChatSocketService(this._ref);

  final Ref _ref;

  final ValueNotifier<ChatConnectionState> state =
      ValueNotifier<ChatConnectionState>(ChatConnectionState.disconnected);

  /// 服务端认证是否完成：transport 建连早于 authenticate 成功，发消息必须等这个为 true。
  final ValueNotifier<bool> authenticated = ValueNotifier<bool>(false);
  final ValueNotifier<List<PublicChatMessage>> publicMessages =
      ValueNotifier<List<PublicChatMessage>>(const <PublicChatMessage>[]);
  final ValueNotifier<List<PrivateChatMessage>> privateMessages =
      ValueNotifier<List<PrivateChatMessage>>(const <PrivateChatMessage>[]);
  final ValueNotifier<List<ChatUser>> users = ValueNotifier<List<ChatUser>>(
    const <ChatUser>[],
  );
  final ValueNotifier<Map<int, int>> unreadByUser =
      ValueNotifier<Map<int, int>>(const <int, int>{});
  final ValueNotifier<int> unreadTotal = ValueNotifier<int>(0);

  /// 公共聊天室未读数：按账号在本地记录最后阅读的消息 id，统计之后到达的他人消息。
  final ValueNotifier<int> publicUnread = ValueNotifier<int>(0);
  final ValueNotifier<int> onlineCount = ValueNotifier<int>(0);

  final ValueNotifier<String?> notice = ValueNotifier<String?>(null);
  final ValueNotifier<ChatUser?> adminProfile = ValueNotifier<ChatUser?>(null);
  final ValueNotifier<int> currentPeer = ValueNotifier<int>(0);

  /// 私信历史加载失败原因（空态页展示 + 重试）。
  final ValueNotifier<String?> privateError = ValueNotifier<String?>(null);

  /// 1:1 通话信令广播（call:* + 连接断开）。
  final StreamController<ChatSignal> callSignals =
      StreamController<ChatSignal>.broadcast();

  /// 管理员收件箱是否正在拉取全量用户（首屏骨架）。
  final ValueNotifier<bool> usersLoading = ValueNotifier<bool>(false);

  io.Socket? _socket;
  Timer? _heartbeat;
  Timer? _publicPersistTimer;
  Timer? _privatePersistTimer;
  final Map<int, DateTime> _privateFetchedAt = <int, DateTime>{};
  int _openSeq = 0;

  // 公共聊天室未读（本地按账号保存已读位置）
  int? _publicReadId;
  int? _publicReadUserId;
  bool _publicReadLoaded = false;
  bool _publicRoomOpen = false;
  bool _messageTabVisible = false;
  bool _appResumed = true;

  /// [privateMessages] 当前归属的会话对端（0/null 表示无）。
  int? _privateListPeer;
  static const Duration _privateRefreshWindow = Duration(seconds: 30);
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
        authenticated.value = false;
        state.value = ChatConnectionState.connecting;
        existing.connect();
      } else {
        authenticated.value = false;
        unawaited(_authenticate());
      }
      return;
    }

    _manuallyClosed = false;
    authenticated.value = false;
    state.value = ChatConnectionState.connecting;
    notice.value = null;
    unawaited(_seedCaches());
    unawaited(_loadPublicReadMarker());

    final options = io.OptionBuilder()
        .setPath('/chat-api/socket.io')
        // socket_io_client 3.1.x 的 native Transports 只实现了 WebSocket：
        // 默认 transports 为 ['polling', ...] 时仍用 WebSocketTransport，但查询串
        // 会写成 transport=polling，服务端按 polling 处理导致握手一直挂起。
        // 显式只启用 websocket，查询串才是 transport=websocket。
        .setTransports(['websocket'])
        .enableReconnection()
        .setReconnectionDelay(1000)
        .setReconnectionDelayMax(5000)
        .setTimeout(20000)
        .build();
    final socket = io.io(AppConfig.siteBase, options);
    _socket = socket;

    socket.onConnect((_) {
      authenticated.value = false;
      state.value = ChatConnectionState.connected;
      unawaited(_authenticate(token));
    });
    socket.onDisconnect((_) {
      authenticated.value = false;
      _heartbeat?.cancel();
      _persistPublic(force: true);
      _persistPrivate(force: true);
      if (!callSignals.isClosed) {
        callSignals.add(
          const ChatSignal('socket:disconnected', <String, dynamic>{}),
        );
      }
      state.value = _manuallyClosed
          ? ChatConnectionState.disconnected
          : ChatConnectionState.connecting;
    });
    socket.onConnectError((_) {
      authenticated.value = false;
      state.value = ChatConnectionState.error;
    });

    socket.on('notification', (data) {
      final text = data?.toString() ?? '';
      // 「认证成功」是每次连接的例行提示，不打扰用户；同时标记认证完成。
      if (text.startsWith('认证成功')) {
        authenticated.value = true;
      } else {
        notice.value = text;
      }
    });
    socket.on('publicHistory', (data) {
      final items = _sortedPublicHistory(
        asList(data, PublicChatMessage.fromJson),
      );
      publicMessages.value = items;
      _persistPublic(force: true);
      _schedulePublicUnreadSync(initMarkerIfEmpty: items.isEmpty);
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
      _schedulePublicUnreadSync();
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
                ? item.copyWith(content: '（AI 回复生成失败）', clearTempId: true)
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
      _schedulePublicUnreadSync();
    });
    socket.on('message', _handlePrivateMessage);
    socket.on('conversationRead', _handleConversationRead);
    socket.on('userListUpdated', _handleUserListUpdated);
    socket.on('adminOnlineStatus', (data) {
      final isOnline = asBool(asMap(data)['isOnline']);
      final current = adminProfile.value;
      if (current != null) {
        adminProfile.value = current.copyWith(isOnline: isOnline);
      }
    });
    // 1:1 语音/视频通话信令（复用同一 Socket.IO，经 call_signals 转给 CallController）
    for (final event in const <String>[
      'call:ringing',
      'call:incoming',
      'call:accepted',
      'call:offer',
      'call:answer',
      'call:ice',
      'call:rejected',
      'call:cancelled',
      'call:ended',
      'call:timeout',
      'call:unavailable',
      'call:busy',
      'call:error',
    ]) {
      socket.on(event, (data) {
        if (!callSignals.isClosed) {
          callSignals.add(ChatSignal(event, asMap(data)));
        }
      });
    }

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
    if (!callSignals.isClosed) {
      callSignals.add(
        const ChatSignal('socket:disconnected', <String, dynamic>{}),
      );
    }
    _socket?.dispose();
    _socket = null;
    authenticated.value = false;
    state.value = ChatConnectionState.disconnected;
    if (clear) {
      privateMessages.value = const <PrivateChatMessage>[];
      unreadByUser.value = const <int, int>{};
      publicUnread.value = 0;
      unreadTotal.value = 0;
      users.value = const <ChatUser>[];
      adminProfile.value = null;
      currentPeer.value = 0;
      privateError.value = null;
      usersLoading.value = false;
      _privateFetchedAt.clear();
      _privateListPeer = null;
      _publicReadLoaded = false;
      _publicReadId = null;
      _publicReadUserId = null;
      _publicRoomOpen = false;
    }
  }

  Future<void> _authenticate([String? fallbackToken]) async {
    var token = _ref.read(authControllerProvider)?.token ?? fallbackToken;
    if (token == null || token.isEmpty) return;
    if (isTokenExpired(token, leeway: const Duration(seconds: 60))) {
      await _ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: token);
      token = _ref.read(authControllerProvider)?.token ?? token;
    }
    _socket?.emit('authenticate', token);
    _socket?.emit('requestPublicHistory', <String, Object?>{'limit': 100});
    _startHeartbeat();
    // 首次 connect 时可能带着过期 access 发起 REST 预取而 401；续期完成后补拉一次
    if (_isAdmin) {
      if (users.value.isEmpty) unawaited(_loadAdminData());
    } else if (adminProfile.value == null) {
      unawaited(_loadRegularUnread());
    }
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
    // 普通用户与博主（peer=1000）走 userMessage；管理员即使与自己的 peer=1000 也走 adminMessage
    if (peer == 1000 && !_isAdmin) {
      _socket?.emit('userMessage', text);
    } else {
      _socket?.emit('adminMessage', <Object>[peer, text]);
    }
  }

  /// 等待 socket 认证连接就绪（文件选择器返回等场景可能仍在重连）；超时返回 false。
  Future<bool> waitForConnected({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    bool ready() =>
        state.value == ChatConnectionState.connected && authenticated.value;
    if (ready()) return true;
    final completer = Completer<bool>();
    void listener() {
      if (ready() && !completer.isCompleted) {
        completer.complete(true);
      }
    }

    state.addListener(listener);
    authenticated.addListener(listener);
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete(false);
    });
    try {
      return await completer.future;
    } finally {
      timer.cancel();
      state.removeListener(listener);
      authenticated.removeListener(listener);
    }
  }

  /// 发送私信附件：先通过 `/chat-api/api/files` 上传拿到 fileId，再走对应事件。
  /// 普通用户 `userMessage(content, tempId?, toAi, fileId?)`（peer == 1000）；
  /// 管理员 `adminMessage(userId, content, fileId?)`（peer != 1000）。
  void sendPrivateFile(String fileId) {
    final id = fileId.trim();
    if (id.isEmpty) return;
    if (!authenticated.value) return;
    final peer = currentPeer.value;
    if (peer <= 0) return;
    if (peer == 1000 && !_isAdmin) {
      _socket?.emit('userMessage', <Object?>['', null, false, id]);
    } else {
      _socket?.emit('adminMessage', <Object?>[peer, '', id]);
    }
  }

  /// 发送 1:1 通话信令（call:* 事件，复用当前 Socket.IO 连接）。
  void emitCall(String event, Map<String, Object?> payload) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    try {
      socket.emit(event, payload);
    } catch (_) {
      // 断线时由重连/超时兜底
    }
  }

  // ===== 会话 =====
  /// 打开与 [peer] 的会话。[force] 跳过 30s 节流（错误重试时用）。
  ///
  /// 节流与原生一致：切 Tab / 反复进入页面不重复拉 REST，避免闪烁与请求风暴。
  Future<void> openConversation(int peer, {bool force = false}) async {
    if (peer <= 0) return;
    final seq = ++_openSeq;
    currentPeer.value = peer;
    privateError.value = null;

    final listPeer = _privateListPeer;
    final lastFetchedAt = _privateFetchedAt[peer];
    final isFresh =
        lastFetchedAt != null &&
        DateTime.now().difference(lastFetchedAt) < _privateRefreshWindow;
    // 节流命中：列表本就是该会话、30s 内拉过、且期间没有未读新消息。
    if (!force &&
        listPeer == peer &&
        isFresh &&
        privateMessages.value.isNotEmpty &&
        (unreadByUser.value[peer] ?? 0) == 0) {
      _emitMarkRead(peer);
      return;
    }

    if (listPeer != peer) {
      privateMessages.value = const <PrivateChatMessage>[];
    }
    if (privateMessages.value.isEmpty) {
      final raw = await _cache.read(_privateKey(peer));
      if (seq != _openSeq || currentPeer.value != peer) return;
      if (raw is List) {
        privateMessages.value = _sortedPrivateHistory(
          raw
              .whereType<Map<Object?, Object?>>()
              .map((item) => PrivateChatMessage.fromJson(asMap(item)))
              .toList(growable: false),
        );
      }
      _privateListPeer = peer;
    }
    try {
      // 只有普通用户与博主会话（peer=1000）走 /messages/admin；管理员与自己的 1000 走 /messages/1000
      final adminPeer = peer == 1000 && !_isAdmin;
      final history = adminPeer
          ? await _api.messagesWithAdmin()
          : await _api.messagesWithUser(peer);
      if (seq != _openSeq || currentPeer.value != peer) return;
      // 历史与请求期间实时到达的消息合并，避免覆盖丢失
      final existing = _privateListPeer == peer
          ? privateMessages.value
          : const <PrivateChatMessage>[];
      final merged = _mergePrivateHistory(history, existing);
      privateMessages.value = merged;
      _privateListPeer = peer;
      _privateFetchedAt[peer] = DateTime.now();
      await _cache.write(
        _privateKey(peer),
        merged.map((message) => message.toJson()).toList(growable: false),
      );
      if (adminPeer && adminProfile.value == null) {
        final profile = await _api.adminProfile();
        if (seq != _openSeq || currentPeer.value != peer) return;
        adminProfile.value = profile;
      }
    } catch (error, stackTrace) {
      if (seq != _openSeq || currentPeer.value != peer) return;
      AppLog.w('load private history failed', error, stackTrace);
      privateError.value = '历史消息加载失败，点击重试';
    }
    if (seq != _openSeq || currentPeer.value != peer) return;
    _emitMarkRead(peer);
  }

  List<PrivateChatMessage> _mergePrivateHistory(
    List<PrivateChatMessage> history,
    List<PrivateChatMessage> live,
  ) {
    final byId = <int, PrivateChatMessage>{};
    for (final message in history) {
      if (message.id > 0) byId[message.id] = message;
    }
    for (final message in live) {
      if (message.id > 0 && !byId.containsKey(message.id)) {
        byId[message.id] = message;
      }
    }
    return _sortedPrivateHistory(byId.values.toList(growable: false));
  }

  /// 关闭会话；只有当前会话仍是 [peer] 时才复位（切会话时旧页面 dispose 不会误清）。
  void closeConversation([int? peer]) {
    if (peer != null && currentPeer.value != peer) return;
    currentPeer.value = 0;
    _openSeq++;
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
    // 按 (我, 对端) 双向匹配：管理员自聊 peer=1000 时，普通用户发给管理员的消息 receiverId 也是 1000
    final belongs =
        peer > 0 &&
        myId != null &&
        ((message.senderId == myId && message.receiverId == peer) ||
            (message.senderId == peer && message.receiverId == myId));

    if (belongs &&
        message.id > 0 &&
        privateMessages.value.every((item) => item.id != message.id)) {
      privateMessages.value = <PrivateChatMessage>[
        ...privateMessages.value,
        message,
      ];
      _privateListPeer = peer;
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
    final updated = privateMessages.value
        .map((message) {
          if (!message.isRead &&
              message.senderId == _myUserId &&
              message.receiverId == peer &&
              message.id > 0 &&
              message.id <= readUpTo) {
            changed = true;
            return message.copyWith(isRead: true);
          }
          return message;
        })
        .toList(growable: false);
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
    if (users.value.isEmpty) usersLoading.value = true;
    try {
      final (userList, unreadMap) = await (_api.users(), _api.unread()).wait;
      users.value = userList;
      _setUnreadMap(unreadMap);
      _persistUsers();
    } catch (error, stackTrace) {
      AppLog.w('load admin chat data failed', error, stackTrace);
    } finally {
      usersLoading.value = false;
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
    _refreshUnreadTotal();
  }

  void _refreshUnreadTotal() {
    final privateTotal = unreadByUser.value.values.fold<int>(
      0,
      (sum, count) => sum + count,
    );
    unreadTotal.value = privateTotal + publicUnread.value;
  }

  // ===== 公共聊天室未读（本地已读位置）=====
  String _publicReadKey(int userId) => 'chat.public.read.v1.$userId';

  Future<void> _loadPublicReadMarker() async {
    final userId = _myUserId;
    if (userId == null) return;
    if (_publicReadLoaded && _publicReadUserId == userId) return;
    final raw = await _cache.read(_publicReadKey(userId));
    if (_myUserId != userId) return;
    _publicReadId = raw is num ? raw.toInt() : null;
    _publicReadUserId = userId;
    _publicReadLoaded = true;
    _syncPublicUnread();
  }

  bool get _publicRoomActive =>
      _publicRoomOpen && _messageTabVisible && _appResumed;

  void setPublicRoomViewing(bool open) {
    _publicRoomOpen = open;
    _schedulePublicUnreadSync();
  }

  void setMessageTabVisible(bool visible) {
    if (_messageTabVisible == visible) return;
    _messageTabVisible = visible;
    _schedulePublicUnreadSync();
  }

  void setAppResumed(bool resumed) {
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    _schedulePublicUnreadSync();
  }

  void _schedulePublicUnreadSync({bool initMarkerIfEmpty = false}) {
    unawaited(() async {
      await _loadPublicReadMarker();
      _syncPublicUnread(initMarkerIfEmpty: initMarkerIfEmpty);
    }());
  }

  void _syncPublicUnread({bool initMarkerIfEmpty = false}) {
    final userId = _myUserId;
    if (!_publicReadLoaded || userId == null) return;
    final messages = publicMessages.value
        .where((message) => message.id > 0 && message.tempId == null)
        .toList(growable: false);
    final maxId = messages.fold<int>(
      0,
      (max, message) => message.id > max ? message.id : max,
    );
    if (_publicRoomActive) {
      if (maxId > 0 && (_publicReadId == null || maxId > _publicReadId!)) {
        _publicReadId = maxId;
        _persistPublicReadMarker(userId, maxId);
      } else if (_publicReadId == null && initMarkerIfEmpty) {
        _publicReadId = 0;
        _persistPublicReadMarker(userId, 0);
      }
      _setPublicUnread(0);
      return;
    }
    final marker = _publicReadId;
    if (marker == null) {
      // 首次使用/升级：把当前历史当作已读起点，避免第一次打开就满屏未读
      if (messages.isNotEmpty || initMarkerIfEmpty) {
        _publicReadId = maxId;
        _persistPublicReadMarker(userId, maxId);
      }
      _setPublicUnread(0);
      return;
    }
    final unread = messages
        .where((message) => message.id > marker && !message.isMine(userId))
        .length;
    _setPublicUnread(unread);
  }

  void _setPublicUnread(int value) {
    if (publicUnread.value != value) publicUnread.value = value;
    _refreshUnreadTotal();
  }

  void _persistPublicReadMarker(int userId, int messageId) {
    unawaited(_cache.write(_publicReadKey(userId), messageId));
  }

  // ===== 缓存 =====
  Future<void> _seedCaches() async {
    if (_seeded) return;
    _seeded = true;
    try {
      final publicRaw = await _cache.read('chat.public.v1');
      if (publicRaw is List && publicMessages.value.isEmpty) {
        publicMessages.value = _sortedPublicHistory(
          publicRaw
              .whereType<Map<Object?, Object?>>()
              .map((item) => PublicChatMessage.fromJson(asMap(item)))
              .toList(growable: false),
        );
        _schedulePublicUnreadSync();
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

  String _privateKey(int peer) => peer == 1000 && !_isAdmin
      ? 'chat.private.admin.v1'
      : 'chat.private.u$peer.v1';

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

  // ===== 排序 =====
  /// 历史消息按时间升序（无时间戳的置后），同时间按 id 升序，保持稳定。
  List<PublicChatMessage> _sortedPublicHistory(List<PublicChatMessage> items) {
    return _sortStable(
      items,
      (a, b) => _compareChatOrder(a.time, a.id, b.time, b.id),
    );
  }

  List<PrivateChatMessage> _sortedPrivateHistory(
    List<PrivateChatMessage> items,
  ) {
    return _sortStable(
      items,
      (a, b) => _compareChatOrder(a.time, a.id, b.time, b.id),
    );
  }

  static int _compareChatOrder(
    DateTime? leftTime,
    int leftId,
    DateTime? rightTime,
    int rightId,
  ) {
    if (leftTime != null && rightTime != null) {
      final byTime = leftTime.compareTo(rightTime);
      if (byTime != 0) return byTime;
    } else if (leftTime == null && rightTime != null) {
      return 1;
    } else if (leftTime != null && rightTime == null) {
      return -1;
    }
    return leftId.compareTo(rightId);
  }

  static List<T> _sortStable<T>(List<T> items, int Function(T a, T b) compare) {
    if (items.length < 2) return items;
    final order = List<int>.generate(items.length, (index) => index);
    order.sort((a, b) {
      final result = compare(items[a], items[b]);
      return result != 0 ? result : a.compareTo(b);
    });
    return <T>[for (final index in order) items[index]];
  }

  void dispose() {
    _heartbeat?.cancel();
    _publicPersistTimer?.cancel();
    _privatePersistTimer?.cancel();
    _socket?.dispose();
    _socket = null;
    state.dispose();
    authenticated.dispose();
    publicMessages.dispose();
    privateMessages.dispose();
    users.dispose();
    unreadByUser.dispose();
    unreadTotal.dispose();
    publicUnread.dispose();
    onlineCount.dispose();
    notice.dispose();
    adminProfile.dispose();
    currentPeer.dispose();
    privateError.dispose();
    usersLoading.dispose();
    if (!callSignals.isClosed) callSignals.close();
  }
}
