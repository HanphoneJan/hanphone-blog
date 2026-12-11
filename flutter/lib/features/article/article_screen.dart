import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/blog.dart';
import '../../data/model/comment.dart';
import '../../data/repo/blog_repository.dart';
import '../../app/breakpoints.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/desktop_back_button.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/detail_actions.dart';
import '../../ui/components/markdown_view.dart';
import '../../ui/components/remote_image.dart';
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
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);

  Comment? _replyTo;
  bool _sending = false;
  List<Comment>? _comments;
  bool? _likedOverride;
  int? _likesOverride;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _progress.dispose();
    _commentController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final max = position.maxScrollExtent;
    _progress.value = max <= 0
        ? 0
        : (position.pixels / max).clamp(0.0, 1.0).toDouble();
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _comments = null;
        _likedOverride = null;
        _likesOverride = null;
      });
    }
    try {
      final refreshed = ref.refresh(articleProvider(widget.id).future);
      await refreshed;
    } catch (_) {
      // 错误态由 provider 呈现。
    }
  }

  Future<void> _share() async {
    await Clipboard.setData(
      ClipboardData(text: '${AppConfig.siteBase}/blog/${widget.id}'),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('文章链接已复制'))));
  }

  Future<void> _toggleLike() async {
    final data = ref.read(articleProvider(widget.id)).value;
    if (data == null) return;
    if (!ensureSignedIn(context, ref, message: context.tr('登录后才能点赞'))) {
      return;
    }
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;

    final previousLiked = _likedOverride ?? data.blog.liked;
    final previousLikes = _likesOverride ?? data.blog.likes;
    final nextLiked = !previousLiked;
    var nextLikes = previousLikes + (nextLiked ? 1 : -1);
    if (nextLikes < 0) nextLikes = 0;
    setState(() {
      _likedOverride = nextLiked;
      _likesOverride = nextLikes;
    });

    try {
      await ref
          .read(blogRepositoryProvider)
          .likeBlog(blogId: widget.id, userId: userId, isLike: nextLiked);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _likedOverride = previousLiked;
        _likesOverride = previousLikes;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _toggleBookmark(bool bookmarked) async {
    if (!ensureSignedIn(context, ref, message: context.tr('登录后才能收藏'))) {
      return;
    }
    try {
      await ref
          .read(bookmarkStoreProvider.notifier)
          .toggle('BLOG', '${widget.id}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(bookmarked ? context.tr('已取消收藏') : context.tr('已收藏')),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _submitComment() async {
    final content = _commentController.text.trim();
    if (content.isEmpty || _sending) return;
    if (!ensureSignedIn(context, ref, message: context.tr('请先登录'))) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;

    setState(() => _sending = true);
    try {
      final comment = await ref
          .read(blogRepositoryProvider)
          .postComment(
            blogId: widget.id,
            userId: userId,
            content: content,
            parentId: _replyTo?.id,
          );
      if (!mounted) return;
      final current =
          _comments ??
          ref.read(articleProvider(widget.id)).value?.comments ??
          const <Comment>[];
      setState(() {
        _comments = <Comment>[...current, comment];
        _replyTo = null;
      });
      _commentController.clear();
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
    final async = ref.watch(articleProvider(widget.id));
    final bookmarked =
        ref.watch(bookmarkStoreProvider).value?.contains('BLOG:${widget.id}') ??
        false;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = breakpointOf(screenWidth).isCompact;
    final contentWidth = readableContentWidth(screenWidth);

    Widget progressBar() => ValueListenableBuilder<double>(
      valueListenable: _progress,
      builder: (context, value, child) => LinearProgressIndicator(
        value: value,
        minHeight: 2,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      ),
    );

    final content = async.when(
      skipLoadingOnRefresh: true,
      loading: () => const _ArticleDetailSkeleton(),
      error: (error, stackTrace) => Center(
        child: AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(articleProvider(widget.id)),
        ),
      ),
      data: (data) => Column(
        children: <Widget>[
          Expanded(
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: _buildContent(context, data),
                  ),
                ),
                if (_tocOf(data.blog.content).isNotEmpty)
                  Positioned(
                    right: screenWidth > contentWidth + 32
                        ? (screenWidth - contentWidth) / 2 + 16
                        : 16,
                    bottom: 16,
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: context.tr('目录'),
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      onPressed: () =>
                          _showToc(context, _tocOf(data.blog.content)),
                      child: const Icon(Icons.list_outlined, size: 20),
                    ),
                  ),
              ],
            ),
          ),
          _buildInputBar(context, data, bookmarked),
        ],
      ),
    );

    return Scaffold(
      // 正文页：画布是白的，正文不落在灰底上（列表页才用灰画布）
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: compact
          ? AppBar(
              title: const SizedBox.shrink(),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: progressBar(),
              ),
            )
          : null,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: content),
          if (!compact) ...<Widget>[
            const Positioned(top: 12, left: 12, child: DesktopBackButton()),
            Positioned(top: 0, left: 0, right: 0, child: progressBar()),
          ],
        ],
      ),
    );
  }

  List<_TocEntry> _tocOf(String markdown) {
    final entries = <_TocEntry>[];
    final heading = RegExp(r'^(#{1,6})\s+(.+)$');
    var offset = 0;
    var inFence = false;
    for (final line in markdown.split('\n')) {
      if (line.trimLeft().startsWith('```')) {
        inFence = !inFence;
      } else if (!inFence) {
        final match = heading.firstMatch(line);
        final title = match?.group(2)?.trim() ?? '';
        if (match != null && title.isNotEmpty) {
          entries.add(
            _TocEntry(
              level: match.group(1)!.length,
              title: title,
              index: offset,
            ),
          );
        }
      }
      offset += line.length + 1;
    }
    return entries;
  }

  void _showToc(BuildContext context, List<_TocEntry> entries) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total =
        ref.read(articleProvider(widget.id)).value?.blog.content.length ?? 1;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  context.tr('目录'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return InkWell(
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        final position = _scrollController.hasClients
                            ? _scrollController.position
                            : null;
                        if (position == null) return;
                        final fraction = (entry.index / total).clamp(0.0, 1.0);
                        _scrollController.animateTo(
                          fraction * position.maxScrollExtent,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOut,
                        );
                      },
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: 20.0 + (entry.level - 1) * 14,
                          right: 20,
                          top: 10,
                          bottom: 10,
                        ),
                        child: Text(
                          entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: entry.level <= 2
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                            fontWeight: entry.level <= 2
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ArticleData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final blog = data.blog;
    final comments = _comments ?? data.comments;
    final cover = blog.firstPicture?.trim();

    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
            padding: EdgeInsets.fromLTRB(
              16,
              detailTopPadding(MediaQuery.sizeOf(context).width),
              16,
              16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  blog.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _ArticleMetaRow(blog: blog),
                if (cover != null && cover.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  RemoteImage(
                    url: cover,
                    width: double.infinity,
                    fit: BoxFit.fitWidth,
                    borderRadius: 10,
                  ),
                ],
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: blog.content.trim().isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      context.tr('暂无正文'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : MarkdownView(data: blog.content),
          ),
        ),
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  child: Divider(
                    height: 1,
                    color: scheme.outline.withValues(alpha: 0.3),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Text(
                    context.tr('评论（{count}）', {'count': comments.length}),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Text(
                      context.tr('还没有评论，来做第一个吧～'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final comment in comments)
                    _CommentTile(
                      comment: comment,
                      onReply: () => setState(() => _replyTo = comment),
                    ),
                if (data.related.isNotEmpty) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    child: Divider(
                      height: 1,
                      color: scheme.outline.withValues(alpha: 0.3),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Text(
                      context.tr('相关推荐'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (var index = 0; index < data.related.length; index++) ...[
                    if (index > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Divider(
                          height: 1,
                          color: scheme.outline.withValues(alpha: 0.15),
                        ),
                      ),
                    _RelatedTile(blog: data.related[index]),
                  ],
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInputBar(
    BuildContext context,
    ArticleData data,
    bool bookmarked,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final liked = _likedOverride ?? data.blog.liked;
    final likes = _likesOverride ?? data.blog.likes;

    return ContentWidth(
      maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
      padding: EdgeInsets.zero,
      child: CommentInputBar(
        controller: _commentController,
        onSend: _submitComment,
        placeholder: _replyTo != null
            ? context.tr('回复 @{name}…', {'name': _replyTo!.nickname})
            : context.tr('说点什么…'),
        replyName: _replyTo?.nickname,
        onCancelReply: () => setState(() => _replyTo = null),
        bottomSafe: true,
        leading: _BarAction(
          onTap: _toggleLike,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                liked ? Icons.favorite : Icons.favorite_border,
                size: 20,
                color: liked ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 3),
              Text(
                '$likes',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: liked ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _BarAction(
              onTap: () => _toggleBookmark(bookmarked),
              child: Icon(
                bookmarked ? Icons.bookmark : Icons.bookmark_border,
                size: 20,
                color: bookmarked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            _BarAction(
              onTap: _share,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.share_outlined, size: 20, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 3),
                  Text(
                    context.tr('分享'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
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

class _BarAction extends StatelessWidget {
  const _BarAction({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: child,
      ),
    );
  }
}

class _ArticleMetaRow extends StatelessWidget {
  const _ArticleMetaRow({required this.blog});

  final Blog blog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final author = blog.user?.nickname?.trim();

    return Row(
      children: <Widget>[
        if (blog.type != null) ...<Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              blog.type!.name,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        if (author != null && author.isNotEmpty) ...<Widget>[
          Avatar(url: blog.user?.avatar, name: author, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          '·',
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
        ),
        const SizedBox(width: 8),
        Text(
          formatDate(blog.createTime),
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Text(
          context.tr('{count} 次阅读', {'count': blog.views}),
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Avatar(url: comment.avatar, name: comment.nickname, size: 36),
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
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (comment.adminComment) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.tr('博主'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      formatDateTime(comment.createTime),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onReply,
                  child: SelectionArea(
                    child: Text(
                      comment.content,
                      style: theme.textTheme.bodyMedium,
                    ),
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

class _RelatedTile extends StatelessWidget {
  const _RelatedTile({required this.blog});

  final Blog blog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meta = <String>[
      if (blog.type != null && blog.type!.name.isNotEmpty) blog.type!.name,
      if (formatDate(blog.createTime).isNotEmpty) formatDate(blog.createTime),
      if (blog.views > 0) context.tr('{count} 阅读', {'count': blog.views}),
    ].join(' · ');
    final cover = blog.firstPicture?.trim();

    return InkWell(
      onTap: () => context.push('/blog/${blog.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    blog.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (meta.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (cover != null && cover.isNotEmpty)
              RemoteImage(url: cover, width: 56, height: 56, borderRadius: 8)
            else
              Icon(
                Icons.keyboard_arrow_right_rounded,
                size: 18,
                color: scheme.outline,
              ),
          ],
        ),
      ),
    );
  }
}

class _ArticleDetailSkeleton extends StatelessWidget {
  const _ArticleDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return SingleChildScrollView(
      child: ContentWidth(
        maxWidth: readableContentWidth(width),
        padding: EdgeInsets.fromLTRB(16, detailTopPadding(width), 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // 标题
            const SkeletonBox(height: 26, radius: 4),
            const SizedBox(height: 8),
            const FractionallySizedBox(
              widthFactor: 0.55,
              child: SkeletonBox(height: 26, radius: 4),
            ),
            const SizedBox(height: 14),
            // 分类 · 作者 · 日期 · 阅读量
            Row(
              children: const <Widget>[
                SkeletonBox(width: 44, height: 20, radius: 50),
                SizedBox(width: 8),
                SkeletonBox(width: 18, height: 18, radius: 9),
                SizedBox(width: 6),
                SkeletonBox(width: 60, height: 11, radius: 4),
                SizedBox(width: 8),
                SkeletonBox(width: 68, height: 11, radius: 4),
                Spacer(),
                SkeletonBox(width: 56, height: 11, radius: 4),
              ],
            ),
            const SizedBox(height: 12),
            // 文章详情多数带封面；骨架也留出 16:9，否则图片一加载正文会整体下移。
            const AspectRatio(
              aspectRatio: 16 / 9,
              child: SkeletonBox(height: double.infinity, radius: 10),
            ),
            const SizedBox(height: 16),
            for (var index = 0; index < 6; index++) ...<Widget>[
              FractionallySizedBox(
                widthFactor: index == 5 ? 0.46 : 1,
                child: const SkeletonBox(height: 14, radius: 4),
              ),
              const SizedBox(height: 9),
            ],
            const SizedBox(height: 10),
            for (var index = 0; index < 5; index++) ...<Widget>[
              FractionallySizedBox(
                widthFactor: index == 4 ? 0.72 : 1,
                child: const SkeletonBox(height: 14, radius: 4),
              ),
              const SizedBox(height: 9),
            ],
          ],
        ),
      ),
    );
  }
}

class _TocEntry {
  const _TocEntry({
    required this.level,
    required this.title,
    required this.index,
  });

  final int level;
  final String title;
  final int index;
}
