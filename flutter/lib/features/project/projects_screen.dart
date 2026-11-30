import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import '../../data/model/project.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/user_widgets.dart';

final FutureProvider<List<Project>> projectsProvider =
    FutureProvider.autoDispose<List<Project>>(
  (ref) => ref.watch(projectRepositoryProvider).all(),
);

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  static const List<(int, String)> _filters = <(int, String)>[
    (0, '全部'),
    (1, '完整项目'),
    (2, '工具箱'),
    (3, '小游戏'),
    (4, '小练习'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(projectsProvider);
    final selected = ref.watch(projectFilterProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('项目')),
      body: async.when(
        loading: () => const ContentWidth(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: <Widget>[
                SkeletonBox(height: 120, radius: 12),
                SizedBox(height: 12),
                SkeletonBox(height: 120, radius: 12),
              ],
            ),
          ),
        ),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(projectsProvider),
        ),
        data: (projects) {
          final filtered = selected == 0
              ? projects
              : projects.where((project) => project.type == selected).toList();
          final full = filtered.where((p) => p.type == 1).toList();
          final others = filtered.where((p) => p.type != 1).toList();

          return CustomScrollView(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: ContentWidth(
                  maxWidth: 980,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Row(
                      children: <Widget>[
                        for (final filter in _filters)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(filter.$2),
                              selected: selected == filter.$1,
                              onSelected: (_) => ref
                                  .read(projectFilterProvider.notifier)
                                  .select(filter.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: ContentWidth(
                  maxWidth: 980,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (filtered.isEmpty)
                        const AppEmptyView(message: '没有符合筛选的项目')
                      else ...<Widget>[
                        if (full.isNotEmpty) ...<Widget>[
                          const SectionHeader(title: '完整项目'),
                          for (final project in full)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _FullProjectCard(project: project),
                            ),
                        ],
                        if (others.isNotEmpty) ...<Widget>[
                          const SectionHeader(title: '更多作品'),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columns =
                                  constraints.maxWidth >= 900 ? 3 : 2;
                              const spacing = 10.0;
                              final width = (constraints.maxWidth -
                                      spacing * (columns - 1)) /
                                  columns;
                              return Wrap(
                                spacing: spacing,
                                runSpacing: spacing,
                                children: <Widget>[
                                  for (final project in others)
                                    SizedBox(
                                      width: width,
                                      child: _ProjectCard(project: project),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

final NotifierProvider<ProjectFilterController, int> projectFilterProvider =
    NotifierProvider<ProjectFilterController, int>(
  ProjectFilterController.new,
);

class ProjectFilterController extends Notifier<int> {
  @override
  int build() => 0;

  void select(int value) => state = value;
}

void _openProject(BuildContext context, WidgetRef ref, Project project) {
  final url = project.url;
  if (url == null || url.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('该项目暂未提供链接')),
    );
    return;
  }
  ref.read(linkOpenerProvider).open(Uri.parse(url));
}

class _FullProjectCard extends ConsumerWidget {
  const _FullProjectCard({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: () => _openProject(context, ref, project),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if ((project.picUrl ?? '').isNotEmpty)
                RemoteImage(
                  url: project.picUrl!,
                  width: 148,
                  height: 96,
                  borderRadius: 8,
                ),
              if ((project.picUrl ?? '').isNotEmpty)
                const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            project.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (project.recommend) const RecommendStar(),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      project.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.55,
                      ),
                    ),
                    if (project.techList.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final tech in project.techList.take(5))
                            TypeBadge(label: tech),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: () => _openProject(context, ref, project),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if ((project.picUrl ?? '').isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: RemoteImage(
                  url: project.picUrl!,
                  width: double.infinity,
                  height: double.infinity,
                  borderRadius: 0,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          project.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (project.recommend) const RecommendStar(size: 14),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    project.content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      TypeBadge(label: project.typeLabel),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          project.techList.take(2).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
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
