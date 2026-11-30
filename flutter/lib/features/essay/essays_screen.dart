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
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: 760,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 8),
                      child: Row(
                        children: <Widget>[
                          Text(
                            '随笔',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '记录碎片与想法',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (feed.items.isEmpty)
                  const SliverToBoxAdapter(
                    child: ContentWidth(
                      child: AppEmptyView(message: '还没有随笔'),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index >= feed.items.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          );
                        }
                        return ContentWidth(
                          maxWidth: 760,
                          child: EssayTile(essay: feed.items[index]),
                        );
                      },
                      childCount: feed.items.length +
                          (feed.loadingMore ? 1 : 0),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class EssayTile extends ConsumerWidget {
  const EssayTile({super.key, required this.essay});

  final Essay essay;

  Future<void> _toggleLike(BuildContext context, WidgetRef ref) async {
    if (!ensureSignedIn(context, ref, message: '登录后才能点赞')) return;
    final userId = ref.read(authControllerProvider)?.user?.id;
    if (userId == null) return;
    try {
      await ref.read(essayRepositoryProvider).like(
            essayId: essay.id,
            userId: userId,
            isLike: !essay.liked,
          );
      ref.invalidate(essayFeedProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final images = essay.images;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Divider(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        InkWell(
          onTap: () => context.push('/essays/${essay.id}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                UserLine(
                  user: essay.user,
                  subtitle: formatDate(essay.createTime),
                  trailing:
                      essay.recommend ? const RecommendStar() : null,
                ),
                if (essay.title.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    essay.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (essay.content.trim().isNotEmpty)
                  Text(
                    essay.content,
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.65,
                    ),
                  ),
                if (images.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  EssayImageGrid(images: images, thumbnail: true),
                ],
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Text(
                      formatDate(essay.createTime),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => _toggleLike(context, ref),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              essay.liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 17,
                              color: essay.liked
                                  ? Colors.redAccent
                                  : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${essay.likes}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => context.push('/essays/${essay.id}'),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        if (images.length == 1) {
          final single = images.first;
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: RemoteImage(
                url: thumbnail ? single.displayUrl : single.originalUrl,
                width: constraints.maxWidth * 0.66,
                height: 210,
                borderRadius: 8,
              ),
            ),
          );
        }
        const spacing = 4.0;
        final columns = images.length == 2 ? 2 : 3;
        final size =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: <Widget>[
            for (final image in images.take(9))
              RemoteImage(
                url: thumbnail ? image.displayUrl : image.originalUrl,
                width: size,
                height: size,
                borderRadius: 6,
              ),
          ],
        );
      },
    );
  }
}

class _EssaySkeleton extends StatelessWidget {
  const _EssaySkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        for (var index = 0; index < 4; index++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SkeletonBox(width: 38, height: 38, radius: 8),
                    SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SkeletonBox(width: 90, height: 12),
                        SizedBox(height: 6),
                        SkeletonBox(width: 60, height: 10),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 12),
                SkeletonBox(height: 14),
                SizedBox(height: 6),
                FractionallySizedBox(
                  widthFactor: 0.8,
                  child: SkeletonBox(height: 14),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
