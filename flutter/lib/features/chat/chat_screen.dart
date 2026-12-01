import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/utils/format.dart';
import '../../data/chat/chat_socket.dart';
import '../../data/model/chat.dart';
import '../../ui/components/user_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final socket = ref.watch(chatSocketProvider);

    if (session?.user == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.forum_outlined, size: 42),
            const SizedBox(height: 10),
            const Text('登录后进入聊天室与私信'),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => context.push('/login'),
              child: const Text('去登录'),
            ),
          ],
        ),
      );
    }

    return SafeArea(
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
                  onReconnect: socket.reconnect,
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
              tabs: const <Widget>[
                Tab(height: 34, text: '聊天室'),
                Tab(height: 34, text: '私信'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                const _PublicChatView(),
                socket.isAdmin
                    ? const _AdminInbox()
                    : const _PrivateConversationView(peer: 1000, inTab: true),
              ],
            ),
          ),
        ],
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
    ref.read(chatSocketProvider).sendPublic(text);
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final theme = Theme.of(context);
    final myId = ref.watch(authControllerProvider)?.user?.id;

    return Column(
      children: <Widget>[
        Expanded(
          child: ValueListenableBuilder<List<PublicChatMessage>>(
            valueListenable: socket.publicMessages,
            builder: (context, messages, child) {
              if (messages.isEmpty) {
                return Center(
                  child: Text(
                    '还没有消息，来说第一句吧',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                itemCount: messages.length,
                itemBuilder: (context, index) => _PublicBubble(
                  message: messages[index],
                  mine: messages[index].isMine(myId),
                ),
              );
            },
          ),
        ),
        _ChatComposer(
          controller: _controller,
          hint: '发送到聊天室…',
          onSend: _send,
          bottomSafe: false,
        ),
      ],
    );
  }
}

class _PublicBubble extends StatelessWidget {
  const _PublicBubble({required this.message, required this.mine});

  final PublicChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.68,
      ),
      padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
      decoration: BoxDecoration(
        color: mine ? scheme.primary.withValues(alpha: 0.14) : scheme.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!mine)
            Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    message.nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (message.fromAi) ...<Widget>[
                  const SizedBox(width: 5),
                  const TypeBadge(label: 'AI'),
                ],
              ],
            ),
          const SizedBox(height: 2),
          Text(
            message.content,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 2),
          Text(
            formatTime(message.time),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!mine) ...<Widget>[
            Avatar(url: message.avatar, size: 32),
            const SizedBox(width: 8),
          ],
          bubble,
          if (mine) ...<Widget>[
            const SizedBox(width: 8),
            const Avatar(size: 32),
          ],
        ],
      ),
    );
  }
}

// ==================== 私信 ====================

class _PrivateConversationView extends ConsumerStatefulWidget {
  const _PrivateConversationView({required this.peer, this.inTab = false});

  final int peer;
  final bool inTab;

  @override
  ConsumerState<_PrivateConversationView> createState() =>
      _PrivateConversationViewState();
}

class _PrivateConversationViewState
    extends ConsumerState<_PrivateConversationView> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.addListener(_onMessages);
    unawaited(socket.openConversation(widget.peer));
  }

  @override
  void dispose() {
    final socket = ref.read(chatSocketProvider);
    socket.privateMessages.removeListener(_onMessages);
    socket.closeConversation();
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
    ref.read(chatSocketProvider).sendPrivate(text);
  }

  @override
  Widget build(BuildContext context) {
    final socket = ref.watch(chatSocketProvider);
    final theme = Theme.of(context);
    final myId = ref.watch(authControllerProvider)?.user?.id;
    final admin = socket.adminProfile.value;

    return Column(
      children: <Widget>[
        if (widget.peer == 1000)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: <Widget>[
                Avatar(url: admin?.avatar, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    admin?.displayName ?? '博主',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '与博主私聊',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ValueListenableBuilder<List<PrivateChatMessage>>(
            valueListenable: socket.privateMessages,
            builder: (context, messages, child) {
              if (messages.isEmpty) {
                return Center(
                  child: Text(
                    '还没有私信',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                itemCount: messages.length,
                itemBuilder: (context, index) => _PrivateBubble(
                  message: messages[index],
                  mine: messages[index].isMine(myId),
                  admin: admin,
                ),
              );
            },
          ),
        ),
        _ChatComposer(
          controller: _controller,
          hint: '发送私信…',
          onSend: _send,
          bottomSafe: !widget.inTab,
        ),
      ],
    );
  }
}

class _PrivateBubble extends StatelessWidget {
  const _PrivateBubble({required this.message, required this.mine, this.admin});

  final PrivateChatMessage message;
  final bool mine;
  final ChatUser? admin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!mine) ...<Widget>[
            Avatar(url: admin?.avatar, size: 30),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.68,
              ),
              padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
              decoration: BoxDecoration(
                color: mine
                    ? scheme.primary.withValues(alpha: 0.14)
                    : scheme.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (message.fromAi)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 3),
                      child: TypeBadge(label: 'AI'),
                    ),
                  Text(
                    message.content,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        formatTime(message.time),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                      if (mine && message.id > 0) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          message.isRead ? '已读' : '未读',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: message.isRead
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminInbox extends ConsumerWidget {
  const _AdminInbox();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final socket = ref.watch(chatSocketProvider);
    final theme = Theme.of(context);
    return ValueListenableBuilder<List<ChatUser>>(
      valueListenable: socket.users,
      builder: (context, users, child) {
        if (users.isEmpty) {
          return Center(
            child: Text(
              '还没有用户发来私信',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }
        return ValueListenableBuilder<Map<int, int>>(
          valueListenable: socket.unreadByUser,
          builder: (context, unread, child) {
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: users.length,
              itemBuilder: (context, index) {
                final user = users[index];
                final count = unread[user.id] ?? 0;
                return InkWell(
                  onTap: () => context.push('/chat/${user.id}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 44,
                          height: 44,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: <Widget>[
                              Avatar(url: user.avatar, size: 44),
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
                                    border: Border.all(
                                      color: theme
                                          .colorScheme
                                          .surfaceContainerLowest,
                                      width: 2,
                                    ),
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
                                    ? '在线'
                                    : (user.lastSeenAt != null &&
                                              user.lastSeenAt! > 0
                                          ? '最后在线 ${_lastSeen(user.lastSeenAt)}'
                                          : '离线'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  height: 17 / 11,
                                  color: user.isOnline
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.outline,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (count > 0)
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              count > 99 ? '99+' : '$count',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontSize: 10,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  String _lastSeen(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return '离线';
    final date = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    return '${date.month}月${date.day}日';
  }
}

class ChatConversationScreen extends ConsumerWidget {
  const ChatConversationScreen({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final socket = ref.watch(chatSocketProvider);
    final users = socket.users.value;
    ChatUser? user;
    for (final item in users) {
      if (item.id == userId) {
        user = item;
        break;
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(user?.displayName ?? '私信')),
      body: _PrivateConversationView(peer: userId),
    );
  }
}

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
                tooltip: '发送',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                iconSize: 20,
                icon: Icon(
                  Icons.send,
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

class _ChatStatusBar extends StatelessWidget {
  const _ChatStatusBar({
    required this.state,
    required this.onlineCount,
    required this.onReconnect,
  });

  final ChatConnectionState state;
  final int onlineCount;
  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final connected = state == ChatConnectionState.connected;
    final connecting = state == ChatConnectionState.connecting;
    final isError = state == ChatConnectionState.error;
    final color = connected
        ? scheme.primary
        : isError
        ? scheme.error
        : scheme.outline;
    final label = connected
        ? '聊天室在线 $onlineCount'
        : connecting
        ? '正在连接…'
        : isError
        ? '连接失败'
        : '未连接';
    return SizedBox(
      height: 26,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Row(
          children: <Widget>[
            if (connecting)
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: scheme.outline,
                ),
              )
            else
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
            const Spacer(),
            if (isError)
              TextButton(
                onPressed: onReconnect,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 24),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: theme.textTheme.labelSmall,
                ),
                child: const Text('重连'),
              ),
          ],
        ),
      ),
    );
  }
}
