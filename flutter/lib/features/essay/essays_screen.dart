import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_guard.dart';
import '../../core/utils/format.dart';
import '../../data/model/essay.dart';
import '../../data/repo/essay_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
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
                  const SliverToBoxAdapter(
                    child: ContentWidth(
                      child: AppEmptyView(message: '还没有随笔动态'),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          if (index >= feed.items.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            );
                          }
                          return ContentWidth(
                            maxWidth: 760,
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
                const SliverToBoxAdapter(child: SizedBox(height: 18)),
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

  Future<void> _toggleLike() async {
    final essay = widget.essay;
    if (!ensureSignedIn(context, ref, message: '登录后才能点赞')) return;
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
        Avatar(url: essay.user?.avatar, size: 44, radius: 8),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GestureDetector(
                onTap: () => context.push('/essays/${essay.id}'),
                child: Text(
                  essay.user?.displayName ?? '友',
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
                        '全文',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
              ],
              if (images.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                EssayImageGrid(images: images, thumbnail: true),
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
                    tooltip: '点赞',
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
                    tooltip: '写评论',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    iconSize: 18,
                    icon: Icon(Icons.edit, color: scheme.onSurfaceVariant),
                  ),
                  IconButton(
                    onPressed: () => context.push('/essays/${essay.id}'),
                    tooltip: '评论',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    iconSize: 18,
                    icon: Icon(Icons.email, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class EssayImageGrid extends StatelessWidget {
  const EssayImageGrid({
    super.key,
    required this.images,
    this.thumbnail = true,
  });

  final List<EssayFileUrl> images;
  final bool thumbnail;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    final urls = <String>[
      for (final image in images.take(9))
        thumbnail ? image.displayUrl : image.originalUrl,
    ];
    if (urls.isEmpty) return const SizedBox.shrink();

    Widget cell(String url) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: AspectRatio(
          aspectRatio: 1,
          child: RemoteImage(url: url, borderRadius: 0),
        ),
      );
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
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      children: <Widget>[
        for (var index = 0; index < 3; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SkeletonBox(width: 36, height: 36, radius: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SkeletonBox(width: 92, height: 14, radius: 4),
                      const SizedBox(height: 8),
                      const SkeletonBox(height: 13, radius: 4),
                      const SizedBox(height: 8),
                      const FractionallySizedBox(
                        widthFactor: 0.7,
                        child: SkeletonBox(height: 13, radius: 4),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          for (var i = 0; i < 3; i++) ...<Widget>[
                            if (i > 0) const SizedBox(width: 6),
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
                      const SizedBox(height: 8),
                      const SkeletonBox(width: 150, height: 11, radius: 4),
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
