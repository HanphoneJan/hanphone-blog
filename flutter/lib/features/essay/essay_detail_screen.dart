import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/utils/format.dart';
import '../../data/model/comment.dart';
import '../../data/repo/essay_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/user_widgets.dart';
import '../bookmark/bookmark_store.dart';
import 'essay_provider.dart';
import 'essays_screen.dart';

class EssayDetailScreen extends ConsumerStatefulWidget {
  const EssayDetailScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<EssayDetailScreen> createState() => _EssayDetailScreenState();
}

class _EssayDetailScreenState extends ConsumerState<EssayDetailScreen> {
  final TextEditingController _commentController = TextEditingController();
  EssayComment? _replyTo;
  bool _sending = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _toggleLike(EssayDetailData data) async {
    if (!ensureSignedIn(context, ref, message: '登录后才能点赞')) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    try {
      await ref
          .read(essayRepositoryProvider)
          .like(essayId: widget.id, userId: userId, isLike: !data.essay.liked);
      ref.invalidate(essayDetailProvider(widget.id));
      ref.invalidate(essayFeedProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _toggleBookmark() async {
    if (!ensureSignedIn(context, ref, message: '登录后才能收藏')) return;
    try {
      await ref
          .read(bookmarkStoreProvider.notifier)
          .toggle('ESSAY', '${widget.id}');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _submit() async {
    final content = _commentController.text.trim();
    if (content.isEmpty || _sending) return;
    if (!ensureSignedIn(context, ref, message: '登录后才能评论')) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(essayRepositoryProvider)
          .postComment(
            essayId: widget.id,
            userId: userId,
            content: content,
            parentCommentId: _replyTo?.id,
          );
      _commentController.clear();
      setState(() => _replyTo = null);
      ref.invalidate(essayDetailProvider(widget.id));
      ref.invalidate(essayFeedProvider);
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
    final async = ref.watch(essayDetailProvider(widget.id));
    return Scaffold(
      appBar: AppBar(title: const Text('随笔')),
      body: async.when(
        loading: () => const ContentWidth(
          maxWidth: 760,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonBox(width: 160, height: 14),
                SizedBox(height: 16),
                SkeletonBox(height: 16),
                SizedBox(height: 8),
                SkeletonBox(height: 16),
                SizedBox(height: 8),
                FractionallySizedBox(
                  widthFactor: 0.7,
                  child: SkeletonBox(height: 16),
                ),
              ],
            ),
          ),
        ),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(essayDetailProvider(widget.id)),
        ),
        data: (data) => _buildBody(context, data),
      ),
    );
  }

  Widget _buildBody(BuildContext context, EssayDetailData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final essay = data.essay;
    final loggedIn = ref.watch(authControllerProvider)?.user != null;
    final bookmarked =
        ref
            .watch(bookmarkStoreProvider)
            .value
            ?.contains('ESSAY:${widget.id}') ??
        false;
    final commentsById = <int, EssayComment>{
      for (final comment in data.comments) comment.id: comment,
    };

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 16),
                UserLine(
                  user: essay.user,
                  subtitle: formatDate(essay.createTime),
                  trailing: essay.recommend ? const RecommendStar() : null,
                ),
                if (essay.title.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    essay.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (essay.content.trim().isNotEmpty)
                  SelectionArea(
                    child: Text(
                      essay.content,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.8),
                    ),
                  ),
                if (essay.images.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  EssayImageGrid(images: essay.images, thumbnail: false),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      onPressed: () => _toggleLike(data),
                      icon: Icon(
                        essay.liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color: essay.liked
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      label: Text('${essay.likes}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _toggleBookmark,
                      icon: Icon(
                        bookmarked
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 18,
                      ),
                      label: Text(bookmarked ? '已收藏' : '收藏'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                const SizedBox(height: 12),
                SectionHeader(title: '评论 ${data.comments.length}'),
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (_replyTo != null)
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '回复 @${_replyTo!.user?.displayName ?? '匿名'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() => _replyTo = null),
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      TextField(
                        controller: _commentController,
                        minLines: 1,
                        maxLines: 4,
                        readOnly: !loggedIn,
                        onTap: loggedIn
                            ? null
                            : () => ensureSignedIn(
                                context,
                                ref,
                                message: '登录后才能评论',
                              ),
                        decoration: InputDecoration(
                          hintText: loggedIn ? '写下你的评论…' : '登录后参与评论',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _sending ? null : _submit,
                          child: const Text('发送'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (data.comments.isEmpty)
                  const AppEmptyView(message: '还没有评论')
                else
                  for (final comment in data.comments)
                    _EssayCommentTile(
                      comment: comment,
                      replyToName: commentsById[comment.parentCommentId]
                          ?.user
                          ?.displayName,
                      onReply: () {
                        if (!ensureSignedIn(context, ref)) return;
                        setState(() => _replyTo = comment);
                      },
                    ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _EssayCommentTile extends StatelessWidget {
  const _EssayCommentTile({
    required this.comment,
    required this.onReply,
    this.replyToName,
  });

  final EssayComment comment;
  final VoidCallback onReply;
  final String? replyToName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onReply,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Avatar(url: comment.user?.avatar, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          comment.user?.displayName ?? '匿名',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      if (comment.adminComment) ...<Widget>[
                        const SizedBox(width: 6),
                        const TypeBadge(label: '博主'),
                      ],
                      const SizedBox(width: 8),
                      Text(
                        formatDate(comment.createTime),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (replyToName != null)
                    Text(
                      '回复 @$replyToName',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  const SizedBox(height: 3),
                  SelectionArea(
                    child: Text(
                      comment.content,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                    ),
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
