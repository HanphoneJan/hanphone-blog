import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/config.dart';
import '../../core/utils/format.dart';
import '../../data/model/blog.dart';
import '../../data/model/comment.dart';
import '../../data/repo/blog_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/markdown_view.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/user_widgets.dart';
import '../bookmark/bookmark_store.dart';
import 'article_provider.dart';

class ArticleScreen extends ConsumerStatefulWidget {
  const ArticleScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends ConsumerState<ArticleScreen> {
  final TextEditingController _commentController = TextEditingController();
  Comment? _replyTo;
  bool _sending = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    await Clipboard.setData(
      ClipboardData(text: '${AppConfig.siteBase}/blog/${widget.id}'),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('文章链接已复制')),
    );
  }

  Future<void> _toggleLike(ArticleData data) async {
    if (!ensureSignedIn(context, ref, message: '登录后才能点赞')) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    try {
      await ref.read(blogRepositoryProvider).likeBlog(
            blogId: widget.id,
            userId: userId,
            isLike: !data.blog.liked,
          );
      ref.invalidate(articleProvider(widget.id));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _toggleBookmark(bool bookmarked) async {
    if (!ensureSignedIn(context, ref, message: '登录后才能收藏')) return;
    try {
      await ref
          .read(bookmarkStoreProvider.notifier)
          .toggle('BLOG', '${widget.id}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(bookmarked ? '已取消收藏' : '已收藏')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _submitComment() async {
    final content = _commentController.text.trim();
    if (content.isEmpty || _sending) return;
    if (!ensureSignedIn(context, ref, message: '登录后才能评论')) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    setState(() => _sending = true);
    try {
      await ref.read(blogRepositoryProvider).postComment(
            blogId: widget.id,
            userId: userId,
            content: content,
            parentId: _replyTo?.id,
          );
      _commentController.clear();
      setState(() => _replyTo = null);
      ref.invalidate(articleProvider(widget.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('评论成功')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(articleProvider(widget.id));
    final bookmarked = ref
            .watch(bookmarkStoreProvider)
            .value
            ?.contains('BLOG:${widget.id}') ??
        false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('文章'),
        actions: <Widget>[
          IconButton(
            onPressed: _share,
            tooltip: '分享',
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: async.when(
        loading: () => const _ArticleSkeleton(),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(articleProvider(widget.id)),
        ),
        data: (data) => _buildBody(context, data, bookmarked),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ArticleData data, bool bookmarked) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final blog = data.blog;

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 12),
                if (blog.coverUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RemoteImage(
                      url: blog.coverUrl,
                      width: double.infinity,
                      height: 260,
                      borderRadius: 12,
                    ),
                  ),
                const SizedBox(height: 18),
                Text(
                  blog.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    if (blog.type != null) ...<Widget>[
                      TypeBadge(label: blog.type!.name),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        '${formatDate(blog.createTime)} · ${formatCount(blog.views)} 阅读',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (blog.tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final tag in blog.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '# ${tag.name}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Divider(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                const SizedBox(height: 10),
                if (blog.content.trim().isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('暂无正文'),
                  )
                else
                  MarkdownView(data: blog.content),
                const SizedBox(height: 18),
                _ActionBar(
                  liked: blog.liked,
                  likes: blog.likes,
                  bookmarked: bookmarked,
                  onLike: () => _toggleLike(data),
                  onBookmark: () => _toggleBookmark(bookmarked),
                  onShare: _share,
                ),
                const SizedBox(height: 20),
                Divider(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                const SizedBox(height: 14),
                SectionHeader(title: '评论 ${data.comments.length}'),
                _buildComposer(context),
                const SizedBox(height: 16),
                if (data.comments.isEmpty)
                  const AppEmptyView(message: '还没有评论，来说点什么吧')
                else
                  for (final comment in data.comments)
                    _CommentTile(
                      comment: comment,
                      onReply: () {
                        if (!ensureSignedIn(context, ref)) return;
                        setState(() => _replyTo = comment);
                      },
                    ),
                if (data.related.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 20),
                  Divider(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  const SizedBox(height: 14),
                  const SectionHeader(title: '相关推荐'),
                  for (final item in data.related) _RelatedTile(blog: item),
                ],
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildComposer(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loggedIn = ref.watch(authControllerProvider)?.user != null;

    return Container(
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
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '回复 @${_replyTo!.nickname}',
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
            ),
          TextField(
            controller: _commentController,
            minLines: 1,
            maxLines: 4,
            readOnly: !loggedIn,
            onTap: loggedIn
                ? null
                : () => ensureSignedIn(context, ref, message: '登录后才能评论'),
            decoration: InputDecoration(
              hintText: loggedIn ? '写下你的评论…' : '登录后参与评论',
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: _sending ? null : _submitComment,
                child: _sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('发送'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.liked,
    required this.likes,
    required this.bookmarked,
    required this.onLike,
    required this.onBookmark,
    required this.onShare,
  });

  final bool liked;
  final int likes;
  final bool bookmarked;
  final VoidCallback onLike;
  final VoidCallback onBookmark;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        FilledButton.tonalIcon(
          onPressed: onLike,
          icon: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 18,
            color: liked ? Colors.redAccent : null,
          ),
          label: Text(likes > 0 ? '喜欢 $likes' : '喜欢'),
        ),
        OutlinedButton.icon(
          onPressed: onBookmark,
          icon: Icon(
            bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            size: 18,
          ),
          label: Text(bookmarked ? '已收藏' : '收藏'),
        ),
        TextButton.icon(
          onPressed: onShare,
          icon: const Icon(Icons.link_rounded, size: 18, color: null),
          label: const Text('复制链接'),
        ),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.onReply});

  final Comment comment;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onReply,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Avatar(url: comment.avatar, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          comment.nickname,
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
                  const SizedBox(height: 4),
                  SelectionArea(
                    child: Text(
                      comment.content,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.6,
                      ),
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

class _RelatedTile extends StatelessWidget {
  const _RelatedTile({required this.blog});

  final Blog blog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => context.push('/blog/${blog.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    blog.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatDate(blog.createTime),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (blog.coverUrl.isNotEmpty) ...<Widget>[
              const SizedBox(width: 10),
              RemoteImage(
                url: blog.coverUrl,
                width: 64,
                height: 48,
                borderRadius: 6,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArticleSkeleton extends StatelessWidget {
  const _ArticleSkeleton();

  @override
  Widget build(BuildContext context) {
    return const ContentWidth(
      maxWidth: 760,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SkeletonBox(height: 220, radius: 12),
            SizedBox(height: 18),
            SkeletonBox(height: 26),
            SizedBox(height: 10),
            FractionallySizedBox(
              widthFactor: 0.4,
              child: SkeletonBox(height: 12),
            ),
            SizedBox(height: 24),
            SkeletonBox(height: 14),
            SizedBox(height: 8),
            SkeletonBox(height: 14),
            SizedBox(height: 8),
            FractionallySizedBox(
              widthFactor: 0.7,
              child: SkeletonBox(height: 14),
            ),
          ],
        ),
      ),
    );
  }
}
