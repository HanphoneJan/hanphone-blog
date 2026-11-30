import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/breakpoints.dart';
import '../../core/config.dart';
import '../../data/model/site_stats.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/section_header.dart';
import 'home_controller.dart';
import 'home_data.dart';
import 'widgets/article_card.dart';
import 'widgets/entry_grid.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakpoint = breakpointOf(MediaQuery.sizeOf(context).width);
    final async = ref.watch(homeControllerProvider);
    final maxWidth = breakpoint.contentMaxWidth;

    Future<void> refresh() =>
        ref.read(homeControllerProvider.notifier).refresh();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: maxWidth,
                child: _HomeHeader(onRefresh: refresh),
              ),
            ),
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: maxWidth,
                child: HomeEntryGrid(
                  columns: breakpoint.isCompact ? 3 : 6,
                ),
              ),
            ),
            ...async.when<List<Widget>>(
              loading: () => <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const Padding(
                      padding: EdgeInsets.only(top: 8, bottom: 10),
                      child: SectionHeader(title: '最新文章'),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const ArticleSkeleton(),
                  ),
                ),
              ],
              error: (error, stackTrace) => <Widget>[
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SectionHeader(title: '最新文章'),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: ContentWidth(
                    maxWidth: maxWidth,
                    child: AppErrorView(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(homeControllerProvider),
                    ),
                  ),
                ),
              ],
              data: (data) => _buildContent(data, breakpoint),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildContent(HomeData data, AppBreakpoint breakpoint) {
    final maxWidth = breakpoint.contentMaxWidth;
    return <Widget>[
      SliverToBoxAdapter(
        child: ContentWidth(
          maxWidth: maxWidth,
          child: _StatsStrip(stats: data.stats),
        ),
      ),
      SliverToBoxAdapter(
        child: ContentWidth(
          maxWidth: maxWidth,
          child: const Padding(
            padding: EdgeInsets.only(top: 6),
            child: SectionHeader(title: '最新文章'),
          ),
        ),
      ),
      if (data.blogs.isEmpty)
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: maxWidth,
            child: const AppEmptyView(message: '还没有文章'),
          ),
        )
      else
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => ContentWidth(
              maxWidth: maxWidth,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: ArticleCard(blog: data.blogs[index]),
            ),
            childCount: data.blogs.length,
          ),
        ),
    ];
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      AppConfig.appName,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '记录技术与生活',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => unawaited(onRefresh()),
                tooltip: '刷新',
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SearchEntry(onTap: () => context.push('/search')),
        ],
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.search_rounded,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                '搜索文章、随笔、文库',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({required this.stats});

  final SiteStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = <String, int>{
      '博客': stats.blogCount,
      '随笔': stats.essayCount,
      '项目': stats.projectCount,
      '文档': stats.docCount,
      '留言': stats.messageCount,
    };
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          for (final entry in items.entries)
            Expanded(
              child: Column(
                children: <Widget>[
                  Text(
                    '${entry.value}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.key,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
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
