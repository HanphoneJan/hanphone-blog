import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../data/model/essay.dart';
import '../../data/repo/essay_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/list_footer.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/user_widgets.dart';
import 'essay_provider.dart';

class EssaysScreen extends ConsumerStatefulWidget {
  const EssaysScreen({super.key});

  @override
  ConsumerState<EssaysScreen> createState() => _EssaysScreenState();
}

class _EssaysScreenState extends ConsumerState<EssaysScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 360) {
      ref.read(essayFeedProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(essayFeedProvider);
    final theme = Theme.of(context);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () => ref.read(essayFeedProvider.notifier).refresh(),
        child: async.when(
          loading: () => const _EssaySkeleton(),
          error: (error, stackTrace) => ListView(
            children: <Widget>[
              AppErrorView(
                message: error.toString(),
                onRetry: () => ref.invalidate(essayFeedProvider),
              ),
            ],
          ),
          data: (feed) {
            return CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                if (feed.items.isEmpty)
                  SliverToBoxAdapter(
                    child: ContentWidth(
                      maxWidth: readableContentWidth(
                        MediaQuery.sizeOf(context).width,
                      ),
                      child: AppEmptyView(message: context.tr('还没有随笔动态')),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          return ContentWidth(
                            maxWidth: readableContentWidth(
                              MediaQuery.sizeOf(context).width,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Column(
                              children: <Widget>[
                                if (index > 0)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Divider(
                                      color: theme.colorScheme.outline
                                          .withValues(alpha: 0.15),
                                    ),
                                  ),
                                EssayTile(essay: feed.items[index]),
                              ],
                            ),
                          );
                        },
                        childCount:
                            feed.items.length + (feed.loadingMore ? 1 : 0),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: ListFooter(
                    loadingMore: feed.loadingMore,
                    hasMore: feed.hasMore,
                    showText: feed.items.isNotEmpty,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class EssayTile extends ConsumerStatefulWidget {
  const EssayTile({super.key, required this.essay});

  final Essay essay;

  @override
  ConsumerState<EssayTile> createState() => _EssayTileState();
}

class _EssayTileState extends ConsumerState<EssayTile> {
  bool _expanded = false;
  bool _commentsExpanded = false;

  Future<void> _toggleLike() async {
    final essay = widget.essay;
    if (!ensureSignedIn(context, ref, message: context.tr('登录后才能点赞'))) {
      return;
    }
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    try {
      await ref
          .read(essayRepositoryProvider)
          .like(essayId: essay.id, userId: userId, isLike: !essay.liked);
      ref.invalidate(essayFeedProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final essay = widget.essay;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = essay.content.trim();
    final images = essay.images;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Avatar(
          url: essay.user?.avatar,
          name: essay.user?.displayName,
          size: 44,
          radius: 8,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GestureDetector(
                onTap: () => context.push('/essays/${essay.id}'),
                child: Text(
                  essay.user?.displayName ?? context.tr('友'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ),
              if (content.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  content,
                  maxLines: _expanded ? null : 6,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                if (!_expanded && content.length > 90)
                  GestureDetector(
                    onTap: () => setState(() => _expanded = true),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        context.tr('全文'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
              ],
              if (images.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                EssayImageGrid(
                  images: images,
                  thumbnail: true,
                  onTap: () => context.push('/essays/${essay.id}'),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Text(
                    formatDateTime(essay.createTime),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.outline,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _toggleLike,
                    tooltip: context.tr('点赞'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    iconSize: 18,
                    icon: Icon(
                      essay.liked ? Icons.favorite : Icons.favorite_border,
                      color: essay.liked
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    onPressed: () => context.push('/essays/${essay.id}'),
                    tooltip: context.tr('写评论'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    iconSize: 18,
                    icon: Icon(Icons.edit_outlined, color: scheme.onSurfaceVariant),
                  ),
                  IconButton(
                    onPressed: () => context.push('/essays/${essay.id}'),
                    tooltip: context.tr('评论'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    iconSize: 18,
                    icon: Icon(Icons.email_outlined, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              _InlineComments(
                essayId: essay.id,
                expanded: _commentsExpanded,
                onToggle: () =>
                    setState(() => _commentsExpanded = !_commentsExpanded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineComments extends ConsumerWidget {
  const _InlineComments({
    required this.essayId,
    required this.expanded,
    required this.onToggle,
  });

  final int essayId;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final comments = ref.watch(essayCommentsProvider(essayId)).value;
    if (comments == null || comments.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const limit = 5;
    final visible = expanded ? comments : comments.take(limit).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final comment in visible)
              InkWell(
                onTap: () => context.push('/essays/$essayId'),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          comment.user?.displayName ?? context.tr('友'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          comment.content,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (comments.length > limit)
              GestureDetector(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    expanded
                        ? context.tr('收起多余评论')
                        : context.tr('展开全部评论（{count} 条）', {
                            'count': comments.length,
                          }),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class EssayImageGrid extends StatelessWidget {
  const EssayImageGrid({
    super.key,
    required this.images,
    this.thumbnail = true,
    this.onTap,
  });

  final List<EssayFileUrl> images;
  final bool thumbnail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    final urls = <String>[
      for (final image in images.take(9))
        thumbnail ? image.displayUrl : image.originalUrl,
    ];
    if (urls.isEmpty) return const SizedBox.shrink();

    Widget cell(String url) {
      final image = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: AspectRatio(
          aspectRatio: 1,
          child: RemoteImage(url: url, borderRadius: 0),
        ),
      );
      if (onTap == null) return image;
      return GestureDetector(onTap: onTap, child: image);
    }

    if (urls.length == 1) {
      return Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(widthFactor: 0.6, child: cell(urls.first)),
      );
    }
    if (urls.length <= 3) {
      return Row(
        children: <Widget>[
          for (var i = 0; i < urls.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: cell(urls[i])),
          ],
        ],
      );
    }
    return Column(
      children: <Widget>[
        for (var row = 0; row * 3 < urls.length; row++) ...<Widget>[
          if (row > 0) const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (var col = 0; col < 3; col++) ...<Widget>[
                if (col > 0) const SizedBox(width: 4),
                if (row * 3 + col < urls.length)
                  Expanded(child: cell(urls[row * 3 + col]))
                else
                  const Spacer(),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _EssaySkeleton extends StatelessWidget {
  const _EssaySkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: <Widget>[
        for (var index = 0; index < 3; index++)
          ContentWidth(
            maxWidth: readableContentWidth(MediaQuery.sizeOf(context).width),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: <Widget>[
                if (index > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Divider(
                      color: scheme.outline.withValues(alpha: 0.15),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SkeletonBox(width: 44, height: 44, radius: 8),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const SkeletonBox(width: 92, height: 14, radius: 4),
                            const SizedBox(height: 6),
                            // 正文最多 6 行，按最常见的多行状态占位
                            for (var line = 0; line < 5; line++) ...<Widget>[
                              FractionallySizedBox(
                                widthFactor: line == 4 ? 0.7 : 1,
                                child: const SkeletonBox(height: 14, radius: 4),
                              ),
                              const SizedBox(height: 8),
                            ],
                            const SizedBox(height: 2),
                            // 图片九宫格：最多 9 张（3×3），与加载后的高度一致
                            for (var row = 0; row < 3; row++) ...<Widget>[
                              if (row > 0) const SizedBox(height: 4),
                              Row(
                                children: <Widget>[
                                  for (var i = 0; i < 3; i++) ...<Widget>[
                                    if (i > 0) const SizedBox(width: 4),
                                    const Expanded(
                                      child: AspectRatio(
                                        aspectRatio: 1,
                                        child: SkeletonBox(
                                          height: double.infinity,
                                          radius: 6,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              children: <Widget>[
                                const SkeletonBox(
                                  width: 120,
                                  height: 11,
                                  radius: 4,
                                ),
                                const Spacer(),
                                for (var i = 0; i < 3; i++) ...<Widget>[
                                  if (i > 0) const SizedBox(width: 4),
                                  const SkeletonBox(
                                    width: 36,
                                    height: 24,
                                    radius: 4,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
