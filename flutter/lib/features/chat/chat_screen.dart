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
    final theme = Theme.of(context);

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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: <Widget>[
                Text(
                  '消息',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 10),
                ValueListenableBuilder<ChatConnectionState>(
                  valueListenable: socket.state,
                  builder: (context, state, child) {
                    if (state == ChatConnectionState.connected) {
                      return const SizedBox.shrink();
                    }
                    final label = switch (state) {
                      ChatConnectionState.connecting => '连接中…',
                      ChatConnectionState.error => '连接异常，正在重试…',
                      _ => '未连接',
                    };
                    return Row(
                      children: <Widget>[
                        Text(
                          label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                        TextButton(
                          onPressed: socket.reconnect,
                          child: const Text('重连'),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tabs,
            tabs: const <Widget>[
              Tab(text: '聊天室'),
              Tab(text: '私信'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                const _PublicChatView(),
                socket.isAdmin
                    ? const _AdminInbox()
                    : const _PrivateConversationView(peer: 1000),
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.circle,
                size: 7,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 5),
              ValueListenableBuilder<int>(
                valueListenable: socket.onlineCount,
                builder: (context, count, child) => Text(
                  '$count 人在线',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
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
        color: mine
            ? scheme.primary.withValues(alpha: 0.14)
            : scheme.surface,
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
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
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
  const _PrivateConversationView({required this.peer});

  final int peer;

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
        ),
      ],
    );
  }
}

class _PrivateBubble extends StatelessWidget {
  const _PrivateBubble({
    required this.message,
    required this.mine,
    this.admin,
  });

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
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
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
            return ListView.separated(
              itemCount: users.length,
              separatorBuilder: (context, index) =>
                  const Divider(height: 1, indent: 60),
              itemBuilder: (context, index) {
                final user = users[index];
                final count = unread[user.id] ?? 0;
                return ListTile(
                  leading: Stack(
                    children: <Widget>[
                      Avatar(url: user.avatar, size: 40),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: user.isOnline
                                ? const Color(0xFF2E9E5B)
                                : Colors.grey,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.colorScheme.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  title: Text(user.displayName),
                  subtitle: Text(
                    user.isOnline
                        ? '在线'
                        : _lastSeen(user.lastSeenAt),
                    style: theme.textTheme.labelSmall,
                  ),
                  trailing: count > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.error,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                            ),
                          ),
                        )
                      : const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => context.push('/chat/${user.id}'),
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
    if (diff.inMinutes < 1) return '刚刚在线';
    if (diff.inMinutes < 60) return '最后在线 ${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '最后在线 ${diff.inHours} 小时前';
    return '最后在线 ${diff.inDays} 天前';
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
  });

  final TextEditingController controller;
  final String hint;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: 6,
        bottom: 6 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                filled: true,
                fillColor:
                    scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            onPressed: onSend,
            icon: const Icon(Icons.send_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}
