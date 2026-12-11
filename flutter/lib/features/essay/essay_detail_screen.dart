import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/comment.dart';
import '../../data/model/essay.dart';
import '../../data/repo/essay_repository.dart';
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
import 'essay_provider.dart';

class EssayDetailScreen extends ConsumerStatefulWidget {
  const EssayDetailScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<EssayDetailScreen> createState() => _EssayDetailScreenState();
}

class _EssayDetailScreenState extends ConsumerState<EssayDetailScreen> {
  List<EssayComment>? _comments;
  bool? _likedOverride;
  int? _likesOverride;

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _comments = null;
        _likedOverride = null;
        _likesOverride = null;
      });
    }
    try {
      final refreshed = ref.refresh(essayDetailProvider(widget.id).future);
      await refreshed;
    } catch (_) {
      // 错误态由 provider 呈现。
    }
  }

  Future<void> _share() async {
    await Clipboard.setData(
      ClipboardData(text: '${AppConfig.siteBase}/essays/${widget.id}'),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('随笔链接已复制'))));
  }

  Future<void> _toggleLike() async {
    final data = ref.read(essayDetailProvider(widget.id)).value;
    if (data == null) return;
    if (!ensureSignedIn(context, ref, message: context.tr('登录后才能点赞'))) {
      return;
    }
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;

    final previousLiked = _likedOverride ?? data.essay.liked;
    final previousLikes = _likesOverride ?? data.essay.likes;
    final nextLiked = !previousLiked;
    var nextLikes = previousLikes + (nextLiked ? 1 : -1);
    if (nextLikes < 0) nextLikes = 0;
    setState(() {
      _likedOverride = nextLiked;
      _likesOverride = nextLikes;
    });

    try {
      await ref
          .read(essayRepositoryProvider)
          .like(essayId: widget.id, userId: userId, isLike: nextLiked);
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
          .toggle('ESSAY', '${widget.id}');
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

  Future<void> _openComment(EssayComment? replyTo) async {
    if (!ensureSignedIn(context, ref, message: context.tr('请先登录'))) return;
    final posted = await showDialog<EssayComment>(
      context: context,
      builder: (dialogContext) =>
          _EssayCommentDialog(essayId: widget.id, replyTo: replyTo),
    );
    if (posted == null || !mounted) return;
    final current =
        _comments ??
        ref.read(essayDetailProvider(widget.id)).value?.comments ??
        const <EssayComment>[];
    setState(() => _comments = <EssayComment>[...current, posted]);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(essayDetailProvider(widget.id));
    final compact = breakpointOf(MediaQuery.sizeOf(context).width).isCompact;

    final content = async.when(
      skipLoadingOnRefresh: true,
      loading: () => const _EssayDetailSkeleton(),
      error: (error, stackTrace) => Center(
        child: AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(essayDetailProvider(widget.id)),
        ),
      ),
      data: (data) {
        final bookmarked =
            ref
                .watch(bookmarkStoreProvider)
                .value
                ?.contains('ESSAY:${widget.id}') ??
            false;
        return Column(
          children: <Widget>[
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: _buildContent(context, data),
              ),
            ),
            _buildBottomBar(context, data, bookmarked),
          ],
        );
      },
    );

    return Scaffold(
      // 正文页：画布是白的（列表页才用灰画布）
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: compact ? AppBar(title: const SizedBox.shrink()) : null,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: content),
          if (!compact)
            const Positioned(top: 12, left: 12, child: DesktopBackButton()),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, EssayDetailData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final essay = data.essay;
    final comments = _comments ?? data.comments;
    final images = _collectImages(essay);

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    detailTopPadding(MediaQuery.sizeOf(context).width),
                    16,
                    16,
                  ),
                  child: Row(
                    children: <Widget>[
                      Avatar(
                        url: essay.user?.avatar,
                        name: essay.user?.displayName ?? context.tr('友'),
                        size: 42,
                        radius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              essay.user?.displayName ?? context.tr('友'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                            Text(
                              formatDateTime(essay.createTime),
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
                if (essay.content.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: MarkdownView(data: essay.content),
                  ),
                if (images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      children: <Widget>[
                        for (var index = 0; index < images.length; index++) ...[
                          if (index > 0) const SizedBox(height: 8),
                          RemoteImage(
                            url: images[index],
                            width: double.infinity,
                            fit: BoxFit.fitWidth,
                            borderRadius: 10,
                          ),
                        ],
                      ],
                    ),
                  ),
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
                for (final comment in comments)
                  _EssayCommentTile(
                    comment: comment,
                    onReply: () => _openComment(comment),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    EssayDetailData data,
    bool bookmarked,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final liked = _likedOverride ?? data.essay.liked;
    final likes = _likesOverride ?? data.essay.likes;

    return ContentWidth(
      maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.15)),
          ColoredBox(
            color: scheme.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    BottomActionItem(
                      icon: liked ? Icons.favorite : Icons.favorite_border,
                      label: context.tr('点赞 {count}', {'count': likes}),
                      tint: liked ? scheme.primary : scheme.onSurfaceVariant,
                      onTap: _toggleLike,
                    ),
                    BottomActionItem(
                      icon: Icons.email_outlined,
                      label: context.tr('评论'),
                      onTap: () => _openComment(null),
                    ),
                    BottomActionItem(
                      icon: bookmarked ? Icons.bookmark : Icons.bookmark_border,
                      label: context.tr('收藏'),
                      tint: bookmarked
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      onTap: () => _toggleBookmark(bookmarked),
                    ),
                    BottomActionItem(
                      icon: Icons.share_outlined,
                      label: context.tr('分享'),
                      onTap: _share,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<String> _collectImages(Essay essay) {
    final urls = <String>[];
    for (final file in essay.files) {
      if (!file.isImage) continue;
      final url = file.originalUrl.trim();
      if (url.isNotEmpty) urls.add(url);
    }
    final legacy = essay.image?.trim();
    if (legacy != null && legacy.isNotEmpty) urls.add(legacy);
    final seen = <String>{};
    return <String>[
      for (final url in urls)
        if (seen.add(url)) url,
    ];
  }
}

class _EssayCommentTile extends StatelessWidget {
  const _EssayCommentTile({required this.comment, required this.onReply});

  final EssayComment comment;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onReply,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Avatar(
              url: comment.user?.avatar,
              name: comment.user?.displayName ?? context.tr('友'),
              size: 36,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          comment.user?.displayName ?? context.tr('友'),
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
                        Text(
                          context.tr('【博主】'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(comment.content, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(
                    formatDateTime(comment.createTime),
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
    );
  }
}

class _EssayCommentDialog extends ConsumerStatefulWidget {
  const _EssayCommentDialog({required this.essayId, this.replyTo});

  final int essayId;
  final EssayComment? replyTo;

  @override
  ConsumerState<_EssayCommentDialog> createState() =>
      _EssayCommentDialogState();
}

class _EssayCommentDialogState extends ConsumerState<_EssayCommentDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _sending) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _sending = true);
    try {
      final comment = await ref
          .read(essayRepositoryProvider)
          .postComment(
            essayId: widget.essayId,
            userId: userId,
            content: content,
            parentCommentId: widget.replyTo?.id,
          );
      if (!mounted) return;
      Navigator.of(context).pop(comment);
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final replyName = widget.replyTo?.user?.displayName ?? context.tr('匿名');
    return AlertDialog(
      title: Text(
        widget.replyTo == null
            ? context.tr('发表评论')
            : context.tr('回复 @{name}', {'name': replyName}),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        enabled: !_sending,
        decoration: InputDecoration(
          labelText: context.tr('说点什么…'),
          border: const OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(context.tr('取消')),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, child) {
            final enabled = !_sending && value.text.trim().isNotEmpty;
            return TextButton(
              onPressed: enabled ? _submit : null,
              child: Text(_sending ? context.tr('发送中…') : context.tr('发送')),
            );
          },
        ),
      ],
    );
  }
}

class _EssayDetailSkeleton extends StatelessWidget {
  const _EssayDetailSkeleton();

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
            // 作者头像 + 昵称 / 时间（随笔详情没有大标题）
            Row(
              children: const <Widget>[
                SkeletonBox(width: 42, height: 42, radius: 8),
                SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SkeletonBox(width: 96, height: 14, radius: 4),
                    SizedBox(height: 6),
                    SkeletonBox(width: 64, height: 11, radius: 4),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (var index = 0; index < 4; index++) ...<Widget>[
              FractionallySizedBox(
                widthFactor: index == 3 ? 0.62 : 1,
                child: const SkeletonBox(height: 14, radius: 4),
              ),
              const SizedBox(height: 9),
            ],
            const SizedBox(height: 10),
            for (var index = 0; index < 3; index++) ...<Widget>[
              FractionallySizedBox(
                widthFactor: index == 2 ? 0.7 : 1,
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
