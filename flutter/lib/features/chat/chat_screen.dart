import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/chat/chat_socket.dart';
import '../../data/model/chat.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/user_widgets.dart';

/// 与博主（管理员）单聊时对端的固定 id。
const int _adminUserId = 1000;

/// 博主昵称（展示文案，跟随语言）。
String get _adminPeerName => L10n.tr('寒枫（博主）');

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void initState() {
    super.initState();
    final socket = ref.read(chatSocketProvider);
    socket.notice.addListener(_onNotice);
  }

  @override
  void dispose() {
    ref.read(chatSocketProvider).notice.removeListener(_onNotice);
    _tabs.dispose();
    super.dispose();
  }

  void _onNotice() {
    final text = ref.read(chatSocketProvider).notice.value;
    if (text == null || text.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    ref.read(chatSocketProvider).notice.value = null;
  }

  Future<void> _showNoticeDialog() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr('公告'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        content: Text(
          dialogContext.tr('📢 欢迎来到云林有风聊天室：在聊天室 @寒枫 可召唤 AI 回复；私信可直接给博主留言。'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('知道了')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final user = session?.user;
    final socket = ref.watch(chatSocketProvider);

    return SafeArea(
      top: true,
      bottom: false,
      child: Column(
        children: <Widget>[
          ValueListenableBuilder<ChatConnectionState>(
            valueListenable: socket.state,
            builder: (context, state, child) {
              return ValueListenableBuilder<int>(
                valueListenable: socket.onlineCount,
                builder: (context, count, child) => _ChatStatusBar(
                  state: state,
                  onlineCount: count,
                  loggedIn: user != null,
                  onReconnect: socket.reconnect,
                  onShowNotice: _showNoticeDialog,
                ),
              );
            },
          ),
          SizedBox(
            height: 34,
            child: TabBar(
              controller: _tabs,
              dividerHeight: 0,
              indicatorWeight: 3,
              tabs: <Widget>[
                Tab(height: 34, text: context.tr('聊天室')),
                Tab(height: 34, text: context.tr('私信')),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              physics: const NeverScrollableScrollPhysics(),
              children: <Widget>[
                const _PublicChatView(),
                if (user == null)
                  const _LoginGate(message: '登录后可给博主发私信')
                else if (user.isAdmin)
                  const _AdminInbox()
                else
                  _PrivateConversationView(
                    peer: _adminUserId,
                    peerName: _adminPeerName,
                    addBottomSafe: false,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 登录门禁 ====================

class _LoginGate extends StatelessWidget {
  const _LoginGate({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              context.tr(message),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push('/login'),
              child: Text(context.tr('去登录')),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== 公共聊天室 ====================

class _PublicChatView extends ConsumerStatefulWidget {
  const _PublicChatView();

  @override
  ConsumerState<_PublicChatView> createState() => _PublicChatViewState();
}

class _PublicChatViewState extends ConsumerState<_PublicChatView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    ref.read(chatSocketProvider).publicMessages.addListener(_onMessages);
  }

  @override
  void dispose() {
    ref.read(chatSocketProvider).publicMessages.removeListener(_onMessages);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onMessages() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
    ref.read(chatSocketProvider).sendPublic(text);
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final user = ref.watch(authControllerProvider)?.user;
    final myId = user?.id;
    final myAvatar = user?.avatar;

    if (user == null) {
      return const _LoginGate(message: '登录后可进入聊天室');
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: ValueListenableBuilder<List<PublicChatMessage>>(
            valueListenable: socket.publicMessages,
            builder: (context, messages, child) {
              if (messages.isEmpty) {
                return const _ChatEmpty(message: '还没有消息，来说第一句吧～');
              }
              final items = buildChatItems(<ChatMsgLike>[
                for (final message in messages)
                  ChatMsgLike(
                    key: message.tempId ?? 'id_${message.id}',
                    content: message.content,
                    senderId: message.userId ?? 0,
                    fromAi: message.fromAi,
                    nickname: message.nickname,
                    avatar: message.avatar,
                    timestamp: message.timestamp,
                    mine: message.isMine(myId),
                    // 流式 AI 气泡自成一组，避免与终态消息粘连。
                    forceGroupStart: message.tempId != null,
                  ),
              ]);
              return ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    _ChatItemView(item: items[index], myAvatar: myAvatar),
              );
            },
          ),
        ),
        _ChatComposer(
          controller: _controller,
          hint: context.tr('说点什么…（@寒枫 召唤 AI）'),
          onSend: _send,
          bottomSafe: false,
        ),
      ],
    );
  }
}

// ==================== 私信 ====================

class _PrivateConversationView extends ConsumerStatefulWidget {
  const _PrivateConversationView({
    super.key,
    required this.peer,
    this.peerName,
    this.peerAvatar,
    this.onBack,
    this.addBottomSafe = true,
  });

  final int peer;
  final String? peerName;
  final String? peerAvatar;
  final VoidCallback? onBack;
  final bool addBottomSafe;

  @override
  ConsumerState<_PrivateConversationView> createState() =>
      _PrivateConversationViewState();
}

class _PrivateConversationViewState
    extends ConsumerState<_PrivateConversationView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// 已发起加载的会话对端，避免每帧重复拉取（登录后回到本页也能补一次）。
  int? _openedPeer;

  @override
  void initState() {
    super.initState();
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.addListener(_onMessages);
    _openIfNeeded();
  }

  void _openIfNeeded() {
    if (!mounted) return;
    if (ref.read(authControllerProvider)?.user == null) return;
    if (_openedPeer == widget.peer) return;
    _openedPeer = widget.peer;
    unawaited(ref.read(chatSocketProvider).openConversation(widget.peer));
  }

  @override
  void dispose() {
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.removeListener(_onMessages);
    socket.closeConversation(widget.peer);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onMessages() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
    ref.read(chatSocketProvider).sendPrivate(text);
  }

  void _retry() {
    unawaited(
      ref.read(chatSocketProvider).openConversation(widget.peer, force: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final user = ref.watch(authControllerProvider)?.user;

    if (user == null) {
      _openedPeer = null;
      return const _LoginGate(message: '登录后可给博主发私信');
    }
    if (_openedPeer != widget.peer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openIfNeeded());
    }

    return ValueListenableBuilder<List<ChatUser>>(
      valueListenable: socket.users,
      builder: (context, users, child) {
        return ValueListenableBuilder<ChatUser?>(
          valueListenable: socket.adminProfile,
          builder: (context, admin, child) {
            final peerUser = widget.peer == _adminUserId
                ? null
                : _findChatUser(users, widget.peer);
            final peerName = widget.peer == _adminUserId
                ? _adminPeerName
                : (peerUser?.displayName ??
                      widget.peerName ??
                      context.tr('私信'));
            // 对端头像：博主取 adminProfile，其余用户取 socket 用户表 / 路由参数。
            final peerAvatar = widget.peer == _adminUserId
                ? admin?.avatar
                : (peerUser?.avatar ?? widget.peerAvatar);

            return Column(
              children: <Widget>[
                _PrivateHeader(
                  peerName: peerName,
                  peerAvatar: peerAvatar,
                  onBack: widget.onBack,
                ),
                Expanded(
                  child: ValueListenableBuilder<List<PrivateChatMessage>>(
                    valueListenable: socket.privateMessages,
                    builder: (context, messages, child) {
                      if (messages.isEmpty) {
                        return ValueListenableBuilder<String?>(
                          valueListenable: socket.privateError,
                          builder: (context, error, child) => _ChatEmpty(
                            message: error ?? '还没有留言，打个招呼吧～',
                            isError: error != null,
                            onRetry: error == null ? null : _retry,
                          ),
                        );
                      }
                      final items = buildChatItems(<ChatMsgLike>[
                        for (final message in messages)
                          _privateMsgLike(
                            message,
                            myId: user.id,
                            peerName: peerName,
                            peerAvatar: peerAvatar,
                          ),
                      ]);
                      return ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) => _ChatItemView(
                          item: items[index],
                          myAvatar: user.avatar,
                        ),
                      );
                    },
                  ),
                ),
                _ChatComposer(
                  controller: _controller,
                  hint: widget.peer == _adminUserId
                      ? context.tr('给博主留言…')
                      : context.tr('回复 {name}…', {'name': peerName}),
                  onSend: _send,
                  bottomSafe: widget.addBottomSafe,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

ChatMsgLike _privateMsgLike(
  PrivateChatMessage message, {
  required int? myId,
  required String peerName,
  required String? peerAvatar,
}) {
  final mine = message.isMine(myId);
  return ChatMsgLike(
    key: 'p_${message.id}_${message.timestamp}',
    content: message.content,
    senderId: message.senderId,
    fromAi: message.fromAi,
    nickname: message.fromAi ? 'AI' : (mine ? L10n.tr('我') : peerName),
    avatar: (message.fromAi || mine) ? null : peerAvatar,
    timestamp: message.timestamp,
    mine: mine,
    showRead: mine && message.isRead && message.id > 0,
  );
}

class _PrivateHeader extends StatelessWidget {
  const _PrivateHeader({required this.peerName, this.peerAvatar, this.onBack});

  final String peerName;
  final String? peerAvatar;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: <Widget>[
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              tooltip: context.tr('返回'),
              icon: const Icon(Icons.arrow_back_outlined),
            ),
          Avatar(url: peerAvatar, name: peerName, size: 34),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              peerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 管理员收件箱 ====================

class _AdminInbox extends ConsumerStatefulWidget {
  const _AdminInbox();

  @override
  ConsumerState<_AdminInbox> createState() => _AdminInboxState();
}

class _AdminInboxState extends ConsumerState<_AdminInbox> {
  ChatUser? _open;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider)?.user;
    if (user == null) {
      return const _LoginGate(message: '登录后可管理私信');
    }

    final open = _open;
    if (open != null) {
      return _PrivateConversationView(
        key: ValueKey<int>(open.id),
        peer: open.id,
        peerName: open.displayName,
        peerAvatar: open.avatar,
        addBottomSafe: false,
        onBack: () => setState(() => _open = null),
      );
    }

    final socket = ref.watch(chatSocketProvider);
    return ValueListenableBuilder<List<ChatUser>>(
      valueListenable: socket.users,
      builder: (context, users, child) {
        return ValueListenableBuilder<bool>(
          valueListenable: socket.usersLoading,
          builder: (context, loading, child) {
            if (users.isEmpty) {
              return loading
                  ? const _InboxSkeleton()
                  : const _ChatEmpty(message: '还没有用户发来私信');
            }
            return ValueListenableBuilder<Map<int, int>>(
              valueListenable: socket.unreadByUser,
              builder: (context, unread, child) {
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final item = users[index];
                    return _InboxTile(
                      user: item,
                      unread: unread[item.id] ?? 0,
                      onTap: () => setState(() => _open = item),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _InboxTile extends StatelessWidget {
  const _InboxTile({
    required this.user,
    required this.unread,
    required this.onTap,
  });

  final ChatUser user;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Avatar(url: user.avatar, name: user.displayName, size: 44),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: user.isOnline
                            ? const Color(0xFF27AE60)
                            : const Color(0xFFB0B7C3),
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    user.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 21 / 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    user.isOnline
                        ? context.tr('在线')
                        : (user.lastSeenAt != null && user.lastSeenAt! > 0
                              ? context.tr('最后在线 {time}', {
                                  'time': _lastSeen(user.lastSeenAt!),
                                })
                              : context.tr('离线')),
                    style: theme.textTheme.labelSmall?.copyWith(
                      height: 17 / 11,
                      color: user.isOnline ? scheme.primary : scheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            if (unread > 0)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimary,
                    fontSize: 10,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _lastSeen(int epochMs) {
    final date = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return L10n.tr('刚刚');
    if (diff.inMinutes < 60) {
      return L10n.tr('{n}分钟前', {'n': diff.inMinutes});
    }
    if (diff.inHours < 24) return L10n.tr('{n}小时前', {'n': diff.inHours});
    if (diff.inDays < 7) return L10n.tr('{n}天前', {'n': diff.inDays});
    return L10n.tr('{m}月{d}日', {'m': date.month, 'd': date.day});
  }
}

class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: 8,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            const SkeletonBox(width: 44, height: 44, radius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  FractionallySizedBox(
                    widthFactor: 0.45,
                    alignment: Alignment.centerLeft,
                    child: const SkeletonBox(height: 14, radius: 4),
                  ),
                  const SizedBox(height: 7),
                  FractionallySizedBox(
                    widthFactor: 0.78,
                    alignment: Alignment.centerLeft,
                    child: const SkeletonBox(height: 12, radius: 4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatConversationScreen extends StatelessWidget {
  const ChatConversationScreen({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 会话页：白底，气泡才是「浮在纸上」
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        top: true,
        bottom: false,
        child: _PrivateConversationView(
          peer: userId,
          onBack: () => context.pop(),
        ),
      ),
    );
  }
}

// ==================== 输入栏 ====================

class _ChatComposer extends StatelessWidget {
  const _ChatComposer({
    required this.controller,
    required this.hint,
    required this.onSend,
    required this.bottomSafe,
  });

  final TextEditingController controller;
  final String hint;
  final Future<void> Function() onSend;
  final bool bottomSafe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = bottomSafe ? MediaQuery.paddingOf(context).bottom : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 6, 10, 6 + bottomInset),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.outline,
                ),
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              final enabled = value.text.trim().isNotEmpty;
              return IconButton(
                onPressed: enabled ? onSend : null,
                tooltip: context.tr('发送'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                iconSize: 20,
                icon: Icon(
                  Icons.send_outlined,
                  color: enabled ? scheme.primary : scheme.outline,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ==================== 连接状态条 ====================

class _ChatStatusBar extends StatelessWidget {
  const _ChatStatusBar({
    required this.state,
    required this.onlineCount,
    required this.loggedIn,
    required this.onReconnect,
    required this.onShowNotice,
  });

  final ChatConnectionState state;
  final int onlineCount;
  final bool loggedIn;
  final VoidCallback onReconnect;
  final VoidCallback onShowNotice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final bool connected = loggedIn && state == ChatConnectionState.connected;
    final bool connecting = loggedIn && state == ChatConnectionState.connecting;

    final String label;
    final Color color;
    var canReconnect = false;
    if (!loggedIn) {
      label = context.tr('未登录');
      color = scheme.outline;
    } else if (connected) {
      label = context.tr('聊天室在线 {count}', {'count': onlineCount});
      color = scheme.primary;
    } else if (connecting) {
      label = context.tr('连接中…');
      color = scheme.outline;
    } else {
      // 原生：DISCONNECTED / ERROR 都显示同一句，点击文字重连。
      label = context.tr('网络异常，点击重连');
      color = scheme.error;
      canReconnect = true;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(
        children: <Widget>[
          // 原生头部是「消息 + 公告」，这里按此前要求不重复页面标题，仅保留公告入口。
          SizedBox(
            width: 30,
            height: 30,
            child: IconButton(
              onPressed: onShowNotice,
              tooltip: context.tr('公告'),
              padding: EdgeInsets.zero,
              iconSize: 16,
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(Icons.notifications, size: 16, color: scheme.primary),
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: canReconnect ? onReconnect : null,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 空态 / 分隔 / 气泡 ====================

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty({required this.message, this.isError = false, this.onRetry});

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              context.tr(message),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isError ? scheme.error : scheme.outline,
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: Text(context.tr('重试'))),
          ],
        ),
      ),
    );
  }
}

/// 聊天列表展示元素：日期/时间分隔、消息。
sealed class ChatItem {
  const ChatItem({required this.key});

  final String key;
}

class ChatDateDivider extends ChatItem {
  const ChatDateDivider({required super.key, required this.text});

  final String text;
}

class ChatTimeDivider extends ChatItem {
  const ChatTimeDivider({required super.key, required this.text});

  final String text;
}

class ChatMessageItem extends ChatItem {
  const ChatMessageItem({
    required super.key,
    required this.content,
    required this.mine,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    required this.groupStart,
    required this.groupEnd,
    this.showRead = false,
  });

  final String content;
  final bool mine;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final bool groupStart;
  final bool groupEnd;
  final bool showRead;

  ChatMessageItem copyWith({bool? groupStart, bool? groupEnd}) {
    return ChatMessageItem(
      key: key,
      content: content,
      mine: mine,
      fromAi: fromAi,
      nickname: nickname,
      avatar: avatar,
      timestamp: timestamp,
      groupStart: groupStart ?? this.groupStart,
      groupEnd: groupEnd ?? this.groupEnd,
      showRead: showRead,
    );
  }
}

/// 统一的消息中间态（公共聊天室 / 私信共用）。
class ChatMsgLike {
  const ChatMsgLike({
    required this.key,
    required this.content,
    required this.senderId,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    required this.mine,
    this.showRead = false,
    this.forceGroupStart = false,
  });

  final String key;
  final String content;
  final int senderId;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final bool mine;
  final bool showRead;
  final bool forceGroupStart;
}

/// 相邻消息间隔超过该时长 → 拆新组并插入时间分隔。
const Duration _groupGap = Duration(minutes: 5);

/// 连续同发送者 / 同 AI 属性 / 间隔 ≤5 分钟的消息自动成组；
/// 跨天插日期胶囊，同日超 5 分钟插居中时间分隔。
List<ChatItem> buildChatItems(List<ChatMsgLike> messages) {
  final items = <ChatItem>[];
  ChatMsgLike? previous;
  var lastMessageIndex = -1;

  for (final message in messages) {
    final prev = previous;
    var groupStart = prev == null;
    if (prev != null) {
      final time = _parseChatTime(message.timestamp);
      final prevTime = _parseChatTime(prev.timestamp);
      var isNewDay = false;
      var isBigGap = false;
      if (time != null && prevTime != null) {
        isNewDay = !_isSameDay(time, prevTime);
        isBigGap = time.difference(prevTime) > _groupGap;
      }
      final newGroup =
          prev.mine != message.mine ||
          prev.senderId != message.senderId ||
          prev.fromAi != message.fromAi ||
          isBigGap ||
          isNewDay ||
          message.forceGroupStart;

      if (isNewDay && time != null) {
        items.add(
          ChatDateDivider(key: 'date_${message.key}', text: _dateLabel(time)),
        );
      } else if (isBigGap) {
        items.add(
          ChatTimeDivider(key: 'time_${message.key}', text: _clock(message)),
        );
      }
      if (newGroup && lastMessageIndex >= 0) {
        items[lastMessageIndex] = (items[lastMessageIndex] as ChatMessageItem)
            .copyWith(groupEnd: true);
      }
      groupStart = newGroup;
    }
    items.add(
      ChatMessageItem(
        key: 'msg_${message.key}',
        content: message.content,
        mine: message.mine,
        fromAi: message.fromAi,
        nickname: message.nickname,
        avatar: message.avatar,
        timestamp: message.timestamp,
        groupStart: groupStart,
        groupEnd: false,
        showRead: message.showRead,
      ),
    );
    lastMessageIndex = items.length - 1;
    previous = message;
  }

  if (lastMessageIndex >= 0) {
    items[lastMessageIndex] = (items[lastMessageIndex] as ChatMessageItem)
        .copyWith(groupEnd: true);
  }
  return items;
}

class _ChatItemView extends StatelessWidget {
  const _ChatItemView({required this.item, this.myAvatar});

  final ChatItem item;
  final String? myAvatar;

  @override
  Widget build(BuildContext context) {
    return switch (item) {
      ChatDateDivider(:final text) => _DateDividerChip(text: text),
      ChatTimeDivider(:final text) => _TimeDividerLabel(text: text),
      ChatMessageItem(
        :final content,
        :final mine,
        :final fromAi,
        :final nickname,
        :final avatar,
        :final timestamp,
        :final groupStart,
        :final groupEnd,
        :final showRead,
      ) =>
        _MessageBubble(
          content: content,
          mine: mine,
          fromAi: fromAi,
          nickname: nickname,
          avatar: avatar,
          timestamp: timestamp,
          myAvatar: myAvatar,
          showRead: showRead,
          groupStart: groupStart,
          groupEnd: groupEnd,
        ),
    };
  }
}

class _DateDividerChip extends StatelessWidget {
  const _DateDividerChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeDividerLabel extends StatelessWidget {
  const _TimeDividerLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}

/// 聊天气泡：我的靠右（primaryContainer，头像在右），他人靠左，AI 用三级容器色。
/// 组内贴合（相邻圆角收小）、昵称仅组首、时间/已读仅组末。
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.content,
    required this.mine,
    required this.fromAi,
    required this.nickname,
    required this.avatar,
    required this.timestamp,
    this.myAvatar,
    this.showRead = false,
    this.groupStart = true,
    this.groupEnd = true,
  });

  final String content;
  final bool mine;
  final bool fromAi;
  final String nickname;
  final String? avatar;
  final String timestamp;
  final String? myAvatar;
  final bool showRead;
  final bool groupStart;
  final bool groupEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = fromAi
        ? scheme.tertiaryContainer
        : (mine ? scheme.primaryContainer : scheme.surfaceContainerHigh);
    final foreground = fromAi
        ? scheme.onTertiaryContainer
        : (mine ? scheme.onPrimaryContainer : scheme.onSurface);

    final topStart = mine && groupStart
        ? 16.0
        : (!mine && groupStart ? 4.0 : 6.0);
    final topEnd = !mine && groupStart
        ? 16.0
        : (mine && groupStart ? 4.0 : 6.0);
    final bottom = groupEnd ? 16.0 : 6.0;

    final clock = _clockOf(timestamp);
    final showMeta = groupEnd && (clock.isNotEmpty || showRead);

    return Padding(
      padding: EdgeInsets.only(top: 1, bottom: groupEnd ? 12 : 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: <Widget>[
          if (!mine) ...<Widget>[
            Avatar(url: avatar, name: nickname, size: 32),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: <Widget>[
                if (!mine && groupStart)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2, left: 2),
                    child: Text(
                      nickname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(topStart),
                      topRight: Radius.circular(topEnd),
                      bottomLeft: Radius.circular(bottom),
                      bottomRight: Radius.circular(bottom),
                    ),
                  ),
                  child: Text(
                    content,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
                if (showMeta)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (showRead) ...<Widget>[
                          Text(
                            context.tr('已读'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                          if (clock.isNotEmpty) const SizedBox(width: 4),
                        ],
                        if (clock.isNotEmpty)
                          Text(
                            clock,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (mine) ...<Widget>[
            const SizedBox(width: 8),
            Avatar(url: myAvatar, name: context.tr('我'), size: 32),
          ],
        ],
      ),
    );
  }
}

// ==================== 时间工具 ====================

ChatUser? _findChatUser(List<ChatUser> users, int id) {
  for (final user in users) {
    if (user.id == id) return user;
  }
  return null;
}

DateTime? _parseChatTime(String timestamp) {
  if (timestamp.trim().isEmpty) return null;
  return DateTime.tryParse(timestamp)?.toLocal();
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _clock(ChatMsgLike message) => _clockOf(message.timestamp);

String _clockOf(String timestamp) => formatTime(_parseChatTime(timestamp));

/// 日期胶囊文案：今天 / 昨天 / X月X日（跨年带年份）。
String _dateLabel(DateTime time) {
  final now = DateTime.now();
  // 用 UTC 零点求天数差，避免夏令时导致的 23/25 小时误差。
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(time.year, time.month, time.day)).inDays;
  if (days == 0) return L10n.tr('今天');
  if (days == 1) return L10n.tr('昨天');
  if (time.year == now.year) {
    return L10n.tr('{m}月{d}日', {'m': time.month, 'd': time.day});
  }
  return L10n.tr('{y}年{m}月{d}日', {
    'y': time.year,
    'm': time.month,
    'd': time.day,
  });
}
