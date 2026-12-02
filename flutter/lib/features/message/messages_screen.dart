import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/message.dart';
import '../../data/repo/community_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/detail_actions.dart';
import '../../ui/components/user_widgets.dart';

final AsyncNotifierProvider<MessagesController, List<Message>>
messagesProvider =
    AsyncNotifierProvider.autoDispose<MessagesController, List<Message>>(
      MessagesController.new,
    );

class MessagesController extends AsyncNotifier<List<Message>> {
  @override
  Future<List<Message>> build() {
    return ref.watch(communityRepositoryProvider).messages();
  }

  /// 下拉刷新：保留旧列表直到新数据到达，避免闪骨架。
  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(communityRepositoryProvider).messages(),
    );
  }

  /// 发送成功后本地即时回显（对齐原生 `addMessageLocal`），不再全量重拉。
  void addLocal(Message message) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData<List<Message>>(<Message>[message, ...current]);
  }
}

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final TextEditingController _controller = TextEditingController();
  Message? _replyTo;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _sending) return;
    final user = ref.read(authControllerProvider)?.user;
    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('请先登录'))));
      return;
    }
    final replyTo = _replyTo;
    setState(() => _sending = true);
    try {
      final message = await ref
          .read(communityRepositoryProvider)
          .postMessage(
            nickname: user.displayName,
            content: content,
            avatar: user.avatar ?? '',
            parentId: replyTo?.id,
          );
      if (!mounted) return;
      _controller.clear();
      ref.read(messagesProvider.notifier).addLocal(message);
      FocusScope.of(context).unfocus();
      setState(() => _replyTo = null);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(messagesProvider);
    final replyTo = _replyTo;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('留言板'))),
      body: Column(
        children: <Widget>[
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(messagesProvider.notifier).refresh(),
              child: _buildList(async),
            ),
          ),
          CommentInputBar(
            controller: _controller,
            onSend: _send,
            placeholder: replyTo == null
                ? context.tr('想对博主说点什么…')
                : context.tr('回复 @{name}…', {'name': replyTo.nickname}),
            replyName: replyTo?.nickname,
            onCancelReply: () => setState(() => _replyTo = null),
            bottomSafe: true,
          ),
        ],
      ),
    );
  }

  Widget _buildList(AsyncValue<List<Message>> async) {
    final messages = async.value;
    if (messages == null && async.isLoading && !async.hasError) {
      return const RowListSkeleton(
        count: 5,
        leading: 40,
        maxWidth: 820,
        contentPadding: 0,
        outerPadding: EdgeInsets.all(16),
      );
    }
    if (messages == null && async.hasError) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          AppErrorView(
            message: async.error?.toString() ?? context.tr('加载失败'),
            onRetry: () => ref.invalidate(messagesProvider),
          ),
        ],
      );
    }
    final list = messages ?? const <Message>[];
    if (list.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            SizedBox(
              height: constraints.maxHeight,
              child: Center(
                child: AppEmptyView(message: context.tr('还没有留言，来踩一脚吧～')),
              ),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final message = list[index];
        return ContentWidth(
          maxWidth: 820,
          padding: EdgeInsets.zero,
          child: _MessageTile(
            message: message,
            onReply: () => setState(() => _replyTo = message),
          ),
        );
      },
    );
  }
}

/// 单条留言：头像 + 昵称/回复目标/站长徽章 + 时间 + 正文。
class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message, required this.onReply});

  final Message message;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final parent = message.parentMessage;
    return InkWell(
      onTap: onReply,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Avatar(url: message.avatar, name: message.nickname, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        message.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (parent != null) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        context.tr('回复 @{name}', {'name': parent.nickname}),
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                    if (message.adminMessage) ...<Widget>[
                      const SizedBox(width: 8),
                      const _AdminBadge(),
                    ],
                    const Spacer(),
                    const SizedBox(width: 8),
                    Text(
                      formatDateTime(message.createTime),
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SelectionArea(
                  child: Text(
                    message.content,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 站长徽章：对齐原生 primaryContainer + onPrimaryContainer。
class _AdminBadge extends StatelessWidget {
  const _AdminBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        context.tr('站长'),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}
